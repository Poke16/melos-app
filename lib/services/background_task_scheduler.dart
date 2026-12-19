/// 后台 WebView 任务调度器（第 9 轮，按 Gemini 整合设计落地，
/// 替代本轮早先的最小闸门 BackgroundSessionGate）。
///
/// 背景：后台会话（静默登录续期、课表/通知抓取）与结构导出
/// （可见页）共用同一个 WebViewEnvironment（同一浏览器进程、
/// 同一份会话 cookie）与同一个门户服务端会话。第 8 轮只有
/// 按目标各自的防重复，跨目标仍可并行；第 9 轮初版闸门只做到
/// FIFO 互斥。本调度器补齐整合设计的三件套：
///
/// * 单执行槽位 + 优先级队列：同一时刻只跑一个任务，其余按
///   优先级（高者先行、同级 FIFO）排队。优先级约定：
///   [BackgroundTaskPriority.silentLogin]（100，不可抢占）/
///   [BackgroundTaskPriority.manualExport]（80，不可抢占）/
///   [BackgroundTaskPriority.backgroundFetch]（10，可被抢占）。
/// * 协作式取消：高优先级任务到达时，若在跑任务可抢占且
///   优先级更低，取消它的 [WebViewCancellationToken]（token 的
///   onCancel 回调由任务自己注册，抓取页在回调里调
///   controller.stopLoading() 做硬件中断、触发可中止等待脚本
///   的 abort 钩子）。被取消的任务以
///   [WebViewTaskCancelledException] 结束，UI 层单独捕获、
///   不记失败（见 main 侧 _runFetchTask）。
/// * 同 dedupeKey 合并：在跑或排队中已有同 key 任务时，
///   schedule 直接返回同一 Future，不重复执行。
///
/// 防死锁红线（整合设计①）：action 内部严禁重入 schedule——
/// 会话过期时 action 只抛 [SessionExpiredException] 退出、释放
/// 槽位，续期与重试由 [scheduleWithSessionRetry] 在 action
/// 之外完成（先 ensureSession —— 它自己是一次独立的
/// schedule —— 再重试一次）。重试仍过期则异常上抛，由调用方
/// 落 pageNotCaptured / session_still_expired，不循环。
///
/// 渲染进程退出快速失败：WebView 层 onRenderProcessGone 时
/// 调 [notifyRenderProcessGone]，在跑任务的 token 以
/// [CancelReason.renderProcessGone] 取消，任务立刻收尾，
/// 不等满各自的脚本超时。
///
/// 纯 Dart（仅 dart:async），语义由 background_task_scheduler_
/// test.dart 钉死。
library;

import 'dart:async';

/// 任务优先级约定（数值越大越优先）。
abstract final class BackgroundTaskPriority {
  /// 静默登录续期：最高，不可抢占。
  static const int silentLogin = 100;

  /// 手动结构导出：次高，不可抢占。
  static const int manualExport = 80;

  /// 后台抓取：最低，可被高优先级任务抢占。
  static const int backgroundFetch = 10;
}

/// token 被取消的原因。
enum CancelReason {
  /// 被更高优先级任务抢占。
  preempted,

  /// WebView 渲染进程退出（快速失败）。
  renderProcessGone,

  /// 调用方主动取消（调度器复位等）。
  manual,
}

/// 协作式取消令牌。调度器在抢占/渲染进程退出时调 [cancel]；
/// 任务侧监听 [onCancelled] 或轮询 [isCancelled] 提前退出，
/// 并可注册 [registerCancelCallback] 做即时清理（抓取页注册
/// 的是 stopLoading + abort 钩子 + 结束会话）。
class WebViewCancellationToken {
  final Completer<void> _cancelled = Completer<void>();
  final List<void Function()> _callbacks = [];
  bool _isCancelled = false;
  CancelReason? _cancelReason;

  bool get isCancelled => _isCancelled;
  CancelReason? get cancelReason => _cancelReason;

  /// 取消时完成的 Future（正常完成，不带错误）。
  Future<void> get onCancelled => _cancelled.future;

  /// 注册取消回调（取消时按注册顺序同步调用）。已取消后
  /// 再注册会立即调用。
  void registerCancelCallback(void Function() callback) {
    if (_isCancelled) {
      callback();
      return;
    }
    _callbacks.add(callback);
  }

  /// 取消令牌（幂等）。先置位并完成 [onCancelled]，再依次
  /// 调用已注册回调；回调抛错不影响其余回调与取消本身。
  void cancel({CancelReason reason = CancelReason.manual}) {
    if (_isCancelled) return;
    _isCancelled = true;
    _cancelReason = reason;
    if (!_cancelled.isCompleted) _cancelled.complete();
    final callbacks = List<void Function()>.of(_callbacks);
    _callbacks.clear();
    for (final callback in callbacks) {
      try {
        callback();
      } on Exception {
        // 单个回调失败不阻塞取消流程（stopLoading 等清理
        // 动作尽力而为，任务收尾靠 onCancelled 兜底）。
      }
    }
  }
}

/// 任务被取消时 action 应抛出的异常。UI 层单独捕获：
/// 被抢占的抓取保持现数据、不记失败（整合设计②）。
class WebViewTaskCancelledException implements Exception {
  const WebViewTaskCancelledException(this.reason);

  final CancelReason reason;

  @override
  String toString() => 'WebViewTaskCancelledException($reason)';
}

/// action 检出会话已过期时抛出。红线：不在 action 内续期
/// （重入 schedule 会死锁），只抛异常退出、释放槽位，续期
/// 与重试由 [BackgroundTaskScheduler.scheduleWithSessionRetry]
/// 在外层完成。
class SessionExpiredException implements Exception {
  const SessionExpiredException();

  @override
  String toString() => 'SessionExpiredException';
}

class _ScheduledTask {
  _ScheduledTask({
    required this.priority,
    required this.preemptible,
    required this.dedupeKey,
    required this.token,
    required this.run,
    required this.completer,
    required this.sequence,
  });

  final int priority;
  final bool preemptible;
  final String? dedupeKey;
  final WebViewCancellationToken token;

  /// 启动 action 并把结果接回 [completer]；返回 action 的
  /// Future（调度器靠它感知任务收尾以释放槽位）。
  final Future<void> Function() run;
  final Completer<dynamic> completer;
  final int sequence;
}

/// 单槽位优先级调度器。见文件头说明。
class BackgroundTaskScheduler {
  _ScheduledTask? _running;
  final List<_ScheduledTask> _queue = [];
  final Map<String, _ScheduledTask> _byDedupeKey = {};
  int _sequence = 0;

  /// 是否有任务在跑。
  bool get isBusy => _running != null;

  /// 排队中的任务数。
  int get queuedCount => _queue.length;

  /// 在跑任务的 dedupeKey（无任务或未带 key 时为 null）。
  String? get runningDedupeKey => _running?.dedupeKey;

  /// 调度一个任务。
  ///
  /// * 同 [dedupeKey] 的任务在跑或排队时，返回同一 Future
  ///   （合并复用，action 不重复执行）。
  /// * 槽位空闲时立即启动；在跑任务可抢占且优先级低于新
  ///   任务时，取消在跑任务（[CancelReason.preempted]），
  ///   新任务在它收尾后启动；其余情况排队（优先级高者先行、
  ///   同级 FIFO）。
  /// * action 抛出的异常原样传给返回的 Future；action 应在
  ///   token 取消时抛 [WebViewTaskCancelledException] 收尾。
  Future<T> schedule<T>({
    required int priority,
    bool preemptible = true,
    String? dedupeKey,
    required Future<T> Function(WebViewCancellationToken token) action,
  }) {
    if (dedupeKey != null) {
      final existing = _byDedupeKey[dedupeKey];
      if (existing != null) {
        return existing.completer.future as Future<T>;
      }
    }
    final completer = Completer<T>();
    late final _ScheduledTask task;
    task = _ScheduledTask(
      priority: priority,
      preemptible: preemptible,
      dedupeKey: dedupeKey,
      token: WebViewCancellationToken(),
      sequence: _sequence++,
      completer: completer,
      run: () async {
        try {
          final result = await action(task.token);
          if (!completer.isCompleted) completer.complete(result);
        } on Object catch (error, stackTrace) {
          if (!completer.isCompleted) {
            completer.completeError(error, stackTrace);
          }
        }
      },
    );
    if (dedupeKey != null) _byDedupeKey[dedupeKey] = task;

    final running = _running;
    if (running == null) {
      _start(task);
    } else if (running.preemptible && priority > running.priority) {
      // 抢占：先把新任务入队（取消在跑任务后由 _pump 按
      // 优先级挑下一个，保证新任务优先于既有排队者），
      // 再取消在跑任务的 token —— 它的 action 应随之以
      // WebViewTaskCancelledException 收尾、释放槽位。
      _enqueue(task);
      running.token.cancel(reason: CancelReason.preempted);
    } else {
      _enqueue(task);
    }
    return completer.future;
  }

  /// 带会话过期续期的调度（整合设计①②的衔接点）：
  /// action 抛 [SessionExpiredException] 时，先在 action
  /// 之外调 [ensureSession]（它通常是一次 silentLogin 优先级
  /// 的独立 schedule，槽位此时已释放、不会死锁），再以
  /// dedupeKey 加 `_retry` 后缀重试一次；重试仍过期则异常
  /// 上抛（调用方落 session_still_expired），不循环。
  /// [WebViewTaskCancelledException] 不触发续期，原样上抛。
  Future<T> scheduleWithSessionRetry<T>({
    required int priority,
    bool preemptible = true,
    String? dedupeKey,
    required Future<T> Function(WebViewCancellationToken token) action,
    required Future<void> Function() ensureSession,
  }) async {
    try {
      return await schedule(
        priority: priority,
        preemptible: preemptible,
        dedupeKey: dedupeKey,
        action: action,
      );
    } on SessionExpiredException {
      await ensureSession();
      return await schedule(
        priority: priority,
        preemptible: preemptible,
        dedupeKey: dedupeKey == null ? null : '${dedupeKey}_retry',
        action: action,
      );
    }
  }

  /// 渲染进程退出：在跑任务以 [CancelReason.renderProcessGone]
  /// 取消，快速失败不等超时。排队任务不受影响（第 10 轮起
  /// 唯一实例由宿主页在进程退出后串行重建）。
  void notifyRenderProcessGone() {
    _running?.token.cancel(reason: CancelReason.renderProcessGone);
  }

  /// 前台独占抢占（第 10 轮）：用户打开可见门户页时，若在跑
  /// 的是可抢占的后台抓取（backgroundFetch），取消它的令牌
  /// 让它以 WebViewTaskCancelledException 收尾（不记失败、
  /// 保持数据，关页后由 main 补发），可见页随即独占唯一
  /// WebView 实例。在跑的不是抓取时不动，返回是否抢占成功。
  bool cancelRunningBackgroundFetch() {
    final running = _running;
    if (running == null ||
        !running.preemptible ||
        running.priority != BackgroundTaskPriority.backgroundFetch) {
      return false;
    }
    running.token.cancel(reason: CancelReason.preempted);
    return true;
  }

  void _enqueue(_ScheduledTask task) {
    _queue.add(task);
    _queue.sort((a, b) {
      final byPriority = b.priority.compareTo(a.priority);
      return byPriority != 0 ? byPriority : a.sequence.compareTo(b.sequence);
    });
  }

  void _start(_ScheduledTask task) {
    _running = task;
    final future = task.run();
    unawaited(
      future.whenComplete(() {
        if (identical(_running, task)) {
          _running = null;
        }
        if (task.dedupeKey != null &&
            identical(_byDedupeKey[task.dedupeKey], task)) {
          _byDedupeKey.remove(task.dedupeKey);
        }
        _pump();
      }),
    );
  }

  void _pump() {
    if (_running != null || _queue.isEmpty) return;
    _start(_queue.removeAt(0));
  }
}
