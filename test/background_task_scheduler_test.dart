import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/services/background_task_scheduler.dart';

/// 第 9 轮（整合设计）：后台任务调度器语义钉死。
///
/// 覆盖整合设计点名的四条：优先级抢占（token 取消 + onCancel
/// 回调即 stopLoading 挂点）、dedupe 合并复用、渲染进程退出
/// 快速失败、会话过期「抛异常退出槽位 → 外层续期 → 重试
/// 一次」的无重入路径；另加不可抢占与队列优先级顺序。
void main() {
  group('BackgroundTaskScheduler', () {
    test('空闲时立即启动，完成后槽位释放、后续任务可跑', () async {
      final scheduler = BackgroundTaskScheduler();
      final first = await scheduler.schedule<int>(
        priority: BackgroundTaskPriority.backgroundFetch,
        action: (_) async => 1,
      );
      expect(first, 1);
      expect(scheduler.isBusy, isFalse);
      final second = await scheduler.schedule<int>(
        priority: BackgroundTaskPriority.backgroundFetch,
        action: (_) async => 2,
      );
      expect(second, 2);
    });

    test('优先级抢占：高优先级到达取消在跑的可抢占任务并触发 onCancel', () async {
      final scheduler = BackgroundTaskScheduler();
      var stopLoadingCalls = 0;
      final fetchStarted = Completer<void>();
      final fetch = scheduler.schedule<String>(
        priority: BackgroundTaskPriority.backgroundFetch,
        preemptible: true,
        dedupeKey: 'fetch_schedule',
        action: (token) async {
          // 抓取页的等价物：注册 stopLoading 清理回调，然后
          // 挂在 token 上等（模拟长抓取）。
          token.registerCancelCallback(() => stopLoadingCalls++);
          fetchStarted.complete();
          await token.onCancelled;
          throw WebViewTaskCancelledException(token.cancelReason!);
        },
      );
      await fetchStarted.future;

      final export = scheduler.schedule<String>(
        priority: BackgroundTaskPriority.manualExport,
        preemptible: false,
        dedupeKey: 'manualExport',
        action: (_) async => 'exported',
      );

      await expectLater(
        fetch,
        throwsA(
          isA<WebViewTaskCancelledException>().having(
            (e) => e.reason,
            'reason',
            CancelReason.preempted,
          ),
        ),
      );
      expect(stopLoadingCalls, 1);
      expect(await export, 'exported');
      expect(scheduler.isBusy, isFalse);
    });

    test('前台独占抢占（第 10 轮）：cancelRunningBackgroundFetch 只取消在跑的抓取', () async {
      final scheduler = BackgroundTaskScheduler();
      // 空闲时无动作。
      expect(scheduler.cancelRunningBackgroundFetch(), isFalse);

      final fetchStarted = Completer<void>();
      final fetch = scheduler.schedule<String>(
        priority: BackgroundTaskPriority.backgroundFetch,
        preemptible: true,
        dedupeKey: 'fetch_schedule',
        action: (token) async {
          fetchStarted.complete();
          await token.onCancelled;
          throw WebViewTaskCancelledException(token.cancelReason!);
        },
      );
      await fetchStarted.future;
      expect(scheduler.cancelRunningBackgroundFetch(), isTrue);
      await expectLater(
        fetch,
        throwsA(
          isA<WebViewTaskCancelledException>().having(
            (e) => e.reason,
            'reason',
            CancelReason.preempted,
          ),
        ),
      );
      expect(scheduler.isBusy, isFalse);
    });

    test('前台独占抢占不误伤不可抢占的续期/导出任务', () async {
      final scheduler = BackgroundTaskScheduler();
      final loginStarted = Completer<void>();
      final releaseLogin = Completer<void>();
      final login = scheduler.schedule<String>(
        priority: BackgroundTaskPriority.silentLogin,
        preemptible: false,
        dedupeKey: 'silentLogin',
        action: (_) async {
          loginStarted.complete();
          await releaseLogin.future;
          return 'logged-in';
        },
      );
      await loginStarted.future;
      expect(scheduler.cancelRunningBackgroundFetch(), isFalse);
      releaseLogin.complete();
      expect(await login, 'logged-in');
    });

    test('不可抢占任务在跑时，高优先级也只能排队', () async {
      final scheduler = BackgroundTaskScheduler();
      final gate = Completer<void>();
      final login = scheduler.schedule<String>(
        priority: BackgroundTaskPriority.silentLogin,
        preemptible: false,
        dedupeKey: 'silentLogin',
        action: (_) async {
          await gate.future;
          return 'logged-in';
        },
      );
      var exportRan = false;
      final export = scheduler.schedule<String>(
        priority: BackgroundTaskPriority.manualExport,
        preemptible: false,
        action: (_) async {
          exportRan = true;
          return 'exported';
        },
      );
      // 让出事件循环：导出不应在登录完成前启动。
      await Future<void>.delayed(Duration.zero);
      expect(exportRan, isFalse);
      gate.complete();
      expect(await login, 'logged-in');
      expect(await export, 'exported');
      expect(exportRan, isTrue);
    });

    test('队列按优先级排序：同槽位等待时高优先级先行', () async {
      final scheduler = BackgroundTaskScheduler();
      final gate = Completer<void>();
      final order = <String>[];
      final runner = scheduler.schedule<void>(
        priority: BackgroundTaskPriority.manualExport,
        preemptible: false,
        action: (_) => gate.future,
      );
      final fetch = scheduler.schedule<void>(
        priority: BackgroundTaskPriority.backgroundFetch,
        action: (_) async => order.add('fetch'),
      );
      final login = scheduler.schedule<void>(
        priority: BackgroundTaskPriority.silentLogin,
        preemptible: false,
        action: (_) async => order.add('login'),
      );
      gate.complete();
      await runner;
      await login;
      await fetch;
      expect(order, ['login', 'fetch']);
    });

    test('dedupe 合并：同 key 在跑/排队时返回同一 Future，action 只跑一次', () async {
      final scheduler = BackgroundTaskScheduler();
      final gate = Completer<void>();
      var runs = 0;
      Future<int> action(WebViewCancellationToken _) async {
        runs++;
        await gate.future;
        return 42;
      }

      final first = scheduler.schedule<int>(
        priority: BackgroundTaskPriority.backgroundFetch,
        dedupeKey: 'fetch_notices',
        action: action,
      );
      final second = scheduler.schedule<int>(
        priority: BackgroundTaskPriority.backgroundFetch,
        dedupeKey: 'fetch_notices',
        action: action,
      );
      expect(identical(first, second), isTrue);
      gate.complete();
      expect(await first, 42);
      expect(await second, 42);
      expect(runs, 1);

      // 任务结束后同 key 可重新调度（合并只覆盖在跑/排队期）。
      final third = scheduler.schedule<int>(
        priority: BackgroundTaskPriority.backgroundFetch,
        dedupeKey: 'fetch_notices',
        action: action,
      );
      expect(await third, 42);
      expect(runs, 2);
    });

    test('渲染进程退出：notifyRenderProcessGone 让在跑任务快速失败', () async {
      final scheduler = BackgroundTaskScheduler();
      final started = Completer<void>();
      final fetch = scheduler.schedule<String>(
        priority: BackgroundTaskPriority.backgroundFetch,
        dedupeKey: 'fetch_schedule',
        action: (token) async {
          started.complete();
          await token.onCancelled;
          throw WebViewTaskCancelledException(token.cancelReason!);
        },
      );
      await started.future;
      scheduler.notifyRenderProcessGone();
      await expectLater(
        fetch.timeout(const Duration(seconds: 2)),
        throwsA(
          isA<WebViewTaskCancelledException>().having(
            (e) => e.reason,
            'reason',
            CancelReason.renderProcessGone,
          ),
        ),
      );
      // 槽位已释放：新任务立即能跑（新 WebView 是另建的）。
      final next = await scheduler.schedule<String>(
        priority: BackgroundTaskPriority.backgroundFetch,
        action: (_) async => 'recovered',
      );
      expect(next, 'recovered');
    });

    test('会话过期重试：action 抛 SessionExpired → 外层续期（可再 schedule）→ 重试成功', () async {
      final scheduler = BackgroundTaskScheduler();
      var attempts = 0;
      var ensureRuns = 0;
      final result = await scheduler.scheduleWithSessionRetry<String>(
        priority: BackgroundTaskPriority.backgroundFetch,
        dedupeKey: 'fetch_schedule',
        ensureSession: () async {
          ensureRuns++;
          // 续期本身是一次独立 schedule：若槽位未释放（在
          // action 内重入），这里会死等 —— 能跑通即证明
          // 「先退出、再续期」的无重入路径成立。
          final renewed = await scheduler.schedule<bool>(
            priority: BackgroundTaskPriority.silentLogin,
            preemptible: false,
            dedupeKey: 'silentLogin',
            action: (_) async => true,
          );
          expect(renewed, isTrue);
        },
        action: (_) async {
          attempts++;
          if (attempts == 1) throw const SessionExpiredException();
          return 'data';
        },
      );
      expect(result, 'data');
      expect(attempts, 2);
      expect(ensureRuns, 1);
    });

    test('会话过期重试只试一次：两次过期异常上抛，续期只跑一次', () async {
      final scheduler = BackgroundTaskScheduler();
      var attempts = 0;
      var ensureRuns = 0;
      await expectLater(
        scheduler.scheduleWithSessionRetry<String>(
          priority: BackgroundTaskPriority.backgroundFetch,
          dedupeKey: 'fetch_notices',
          ensureSession: () async => ensureRuns++,
          action: (_) async {
            attempts++;
            throw const SessionExpiredException();
          },
        ),
        throwsA(isA<SessionExpiredException>()),
      );
      expect(attempts, 2);
      expect(ensureRuns, 1);
      expect(scheduler.isBusy, isFalse);
    });

    test('被取消不触发续期：WebViewTaskCancelledException 原样上抛', () async {
      final scheduler = BackgroundTaskScheduler();
      var ensureRuns = 0;
      await expectLater(
        scheduler.scheduleWithSessionRetry<String>(
          priority: BackgroundTaskPriority.backgroundFetch,
          ensureSession: () async => ensureRuns++,
          action: (_) async =>
              throw const WebViewTaskCancelledException(CancelReason.preempted),
        ),
        throwsA(isA<WebViewTaskCancelledException>()),
      );
      expect(ensureRuns, 0);
    });
  });
}
