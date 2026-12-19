import 'dart:async';
import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../models/capture_diagnostics.dart';
import '../models/dom_snapshot.dart';
import '../models/portal_nav.dart';
import '../models/week_grid.dart';
import '../services/background_task_scheduler.dart';
import '../services/dom_snapshot_exporter.dart';
import '../services/portal_auth.dart';
import '../services/portal_navigation.dart';
import '../services/portal_scripts.dart';
import '../services/portal_web_view_environment.dart';

/// 「ページ構造を書き出す」一次导出的单个目标结果（第 10 轮）。
///
/// 导出不再在门户页内弹窗：宿主页把结果交回 main，由 main 在
/// 原生页面上展示保存路径（一步直达，见修复清单第 7 项）。
class PortalStructureExportResult {
  const PortalStructureExportResult({
    required this.label,
    required this.filePath,
    required this.frameCount,
    required this.json,
  });

  /// 目标功能名（当前页导出时为空）。
  final String label;
  final String filePath;
  final int frameCount;
  final String json;
}

/// 一次门户会话请求（第 10 轮单实例化）。
///
/// 全 app 只有一个常驻 [PortalWebViewPage]（宿主页）；过去每
/// 打开一个功能页、每跑一次后台抓取就新建一个页面 + WebView
/// 的做法改为：调用方构造一个请求交给 [PortalSessionController]
/// 串行执行，宿主页在唯一实例上完成它。[finished] 在请求收尾
/// （产物已交付、或失败已报告、或用户关页停靠）时完成。
class PortalSessionRequest {
  PortalSessionRequest({
    this.title = '',
    this.function,
    this.initialCredentials,
    this.closeOnAuthentication = false,
    this.background = false,
    this.structureExport = false,
    this.exportTargets = const [],
    this.taskToken,
    this.onScheduleHtml,
    this.onFunctionHtml,
    this.onCaptureFailed,
    this.onExported,
  });

  /// 可见时 AppBar 显示的标题。
  final String title;

  /// 非空时认证完成后自动打开此功能。功能是课表页且
  /// [onScheduleHtml] 非空时走抓取（产物脱敏后交回）；其他
  /// 只读功能且 [onFunctionHtml] 非空时提取正文 HTML 交回
  /// 上层原生渲染。为空则只是把实例移入可见区展示门户页。
  final PortalFunction? function;

  /// 非空时页面加载后尝试用这组凭据自动登录（原生登录表单
  /// 提交时传入）。
  final PortalCredentials? initialCredentials;

  /// 认证完成后立即结束请求（原生登录表单提交流程用）。
  final bool closeOnAuthentication;

  /// true=后台请求：实例停在停靠位运行（抓取/静默登录/
  /// 导出）；false=可见请求：实例移入可见区供用户浏览，
  /// 前台独占（抢占在跑的后台请求）。
  final bool background;

  /// true 时认证后对 [exportTargets] 逐个深链并把各页 DOM
  /// 结构写入 JSON 文件，结果经 [onExported] 交回（第 10
  /// 轮改为一步直达：原生页点一次即跑，不再先 push 门户页）。
  final bool structureExport;

  /// 结构导出的目标功能页清单（为空时只导当前页）。
  final List<PortalFunction> exportTargets;

  /// 后台任务令牌（第 9 轮）：由调度器签发，取消即协作式
  /// 收尾（等待原语检查它、宿主页按取消语义结束请求，不记
  /// 失败）。为空时本次请求不受调度器管理。
  final WebViewCancellationToken? taskToken;

  /// 课表抓取成功时的回调，参数为脱敏后的结构化产物
  /// （见 [CaptureExtraction]）与学期。
  final void Function(CaptureExtraction extraction, AcademicTerm term)?
  onScheduleHtml;

  /// 只读功能页正文提取成功时的回调，参数为脱敏后的 HTML。
  final Future<void> Function(String html)? onFunctionHtml;

  /// 抓取流程走完但产物不可用时报告内部失败原因码
  /// （target 为 schedule/function）。上层据此把抓取状态
  /// 落成带原因的失败，而不是只剩「読み取り中」。
  final void Function(String target, String reason)? onCaptureFailed;

  /// 结构导出完成时的回调（结果为空列表表示导出失败）。
  final void Function(List<PortalStructureExportResult> results)? onExported;

  final Completer<void> _finished = Completer<void>();

  /// 请求收尾时完成。
  Future<void> get finished => _finished.future;
  bool get isFinished => _finished.isCompleted;

  void complete() {
    if (!_finished.isCompleted) _finished.complete();
  }
}

/// 唯一实例的会话控制器（第 10 轮）：main 持有，宿主页在
/// initState 注册自己。串行纪律：
/// - 同时只允许一个活动请求；
/// - 可见请求抢占正在跑的后台请求（宿主页先把后台请求按
///   取消语义收尾，再接可见请求）；
/// - 后台请求在可见请求活动时排队，等用户关页后自动启动。
class PortalSessionController {
  _PortalWebViewPageState? _host;
  PortalSessionRequest? _active;
  final List<PortalSessionRequest> _waiting = [];

  /// 当前是否有可见请求占用实例（前台独占判定）。
  bool get hasActiveVisible => _active != null && !_active!.background;

  void _attach(_PortalWebViewPageState host) {
    _host = host;
    if (_active == null && _waiting.isNotEmpty) {
      _activate(_waiting.removeAt(0));
    }
  }

  void _detach(_PortalWebViewPageState host) {
    if (identical(_host, host)) _host = null;
  }

  /// 启动一个请求，返回其完成 Future。
  Future<void> start(PortalSessionRequest request) {
    final active = _active;
    if (active == null) {
      _activate(request);
    } else if (!request.background && active.background) {
      // 前台独占：可见请求插到队首，并请宿主页收尾在跑的
      // 后台请求；收尾完成时 _requestFinished 会激活队首。
      _waiting.insert(0, request);
      _host?._abortActiveRequest();
    } else {
      _waiting.add(request);
    }
    return request.finished;
  }

  void _activate(PortalSessionRequest request) {
    _active = request;
    _host?._startRequest(request);
  }

  void _requestFinished(PortalSessionRequest request) {
    if (identical(_active, request)) _active = null;
    if (_active == null && _waiting.isNotEmpty) {
      _activate(_waiting.removeAt(0));
    }
  }

  /// 凭据被清除后调用：宿主页作废已认证标记并回到门户入口，
  /// 下一个请求重新走登录判定。
  void invalidateSession() {
    _host?._invalidateSession();
  }
}

/// 全 app 唯一的常驻门户页（第 10 轮）。
///
/// 挂在 app 根部的 OverlayEntry 里，整个进程期不销毁。停靠
/// 方式：1280×800、移出屏幕外（left:-10000）+ IgnorePointer
/// ——不用 0×0（Chromium 会节流定时器），不用 Offstage 包
/// WebView 本体（会冻结其布局/定时器）。可见请求到来时把
/// 实例移入可见区，关页时移回停靠位，实例与会话都保留。
/// 原 headless keeper 的职责（保活/静默登录）并入本实例：
/// Windows 上 headless 不能转可见（第 10 轮三家外援共识），
/// headless 路线整体删除。
class PortalWebViewPage extends StatefulWidget {
  const PortalWebViewPage({
    required this.credentials,
    required this.externalSiteLabel,
    required this.navigationFallbackMessage,
    required this.loadFailedMessage,
    required this.loginFailedMessage,
    required this.silentLoginFailedMessage,
    required this.readScheduleLabel,
    required this.sessionController,
    this.rememberPassword = true,
    this.onCredentialsAuthenticated,
    this.onSessionExpired,
    this.onAuthenticated,
    super.key,
  });

  /// 凭据存储（静默登录守卫与登录成功落盘都经它）。
  final CredentialStore credentials;
  final String externalSiteLabel;
  final String navigationFallbackMessage;
  final String loadFailedMessage;
  final String loginFailedMessage;
  final String silentLoginFailedMessage;
  final String readScheduleLabel;

  /// 唯一实例的会话控制器：请求经它串行进入本页。
  final PortalSessionController sessionController;

  /// Whether credentials may be stored on disk and reused for silent
  /// login. When false, passwords stay in memory only.
  final bool rememberPassword;

  /// Called with the credentials that just authenticated, before they are
  /// persisted (or discarded when [rememberPassword] is false).
  final void Function(PortalCredentials credentials)?
  onCredentialsAuthenticated;

  /// Called when the portal shows its login page and no silent login may
  /// be attempted, so the app can return to its own login page instead of
  /// showing a silent-login failure banner.
  final VoidCallback? onSessionExpired;

  /// 认证状态确认后（凭据验证或会话仍有效）通知上层更新。
  final Future<void> Function()? onAuthenticated;

  @override
  State<PortalWebViewPage> createState() => _PortalWebViewPageState();
}

class _PortalWebViewPageState extends State<PortalWebViewPage>
    implements PortalNavigationController {
  static final _random = Random.secure();

  final _bridgeToken = List<String>.generate(
    32,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  late final SilentLoginGuard _loginGuard = SilentLoginGuard(
    widget.credentials,
  );
  InAppWebViewController? _controller;

  /// The shared WebView environment (Windows only; null elsewhere).
  /// Resolved before the WebView is created: the environment must
  /// exist first so the single instance runs in the app-wide browser
  /// profile and the portal session survives across requests.
  WebViewEnvironment? _webViewEnvironment;
  bool _environmentReady = false;

  /// 当前活动请求（第 10 轮）。为空时宿主页只是停靠待命：
  /// 页面状态变化不触发任何导航/登录动作（静默登录仅在
  /// rememberPassword 时由登录分支按既有口径处理）。
  PortalSessionRequest? _request;

  /// 实例当前是否移入可见区（第 11 轮起改为派生，不再单独
  /// 存状态）：可见性是活动请求的纯函数——有活动请求且非
  /// 后台，即在可见区。旧实现是与 _request 并行维护的独立
  /// bool（写点在 _startRequest/_completeRequest 两处），
  /// 一旦漏同步就会出现「页面在屏上、IgnorePointer 却还
  /// 关着输入」一类失同步；派生后 UI 状态（Positioned 位置
  /// 与 IgnorePointer）只由 _request 一个状态源决定，失
  /// 同步在结构上不可能（外援 C 项 UI 状态集中化的落地：
  /// 不另造枚举类，单一状态源 + 派生即达到同一目的）。
  bool get _portalVisible => _request != null && !_request!.background;

  /// WebView 控件代数：渲染进程退出后 +1 换代重建（串行：
  /// 先置空旧 controller、收尾旧请求，才建新控件），永不
  /// 双实例并存。
  int _webViewGeneration = 0;

  /// 本请求是否正在收尾（防 _finishBackgroundSession 重入）。
  bool _requestFinishing = false;

  PortalCredentials? _pendingCredentials;
  bool _awaitingManualLogin = false;

  /// 手動送信を捕捉したが、ログインロックは別インスタンスが保持して
  /// いた場合に立つ。資格情報の保存（認証成功時）は行うが、ロックの
  /// 取得・解放には一切関与しない。
  bool _manualSubmitUntracked = false;
  bool _submitPendingCredentials = false;
  bool _silentLoginInProgress = false;
  String? _lastLoginFailureReason;

  /// 最近一次抓取在 WebView 侧失败的原因代码（页面未就绪/提取
  /// 脚本失败/提取为空等），由 _runExtraction 写入、
  /// _captureSchedule 等读取后经 onCaptureFailed 上报。
  String? _lastCaptureFailureReason;

  /// 正在进行中的抓取目标（'schedule' / 'function'，第 8 轮）。
  /// 抓取开始时置位、产物交付或失败上报后清零；请求若在抓取
  /// 进行中被结束（预认证超时、主帧加载错误等异常路径），
  /// _finishBackgroundSession 据此补报 capture_session_ended，
  /// 保证原生侧状态必有终态，不再永远停在「读取中」。
  String? _capturePendingTarget;

  /// 本请求的抓取是否已落终态（产物交付或失败上报，第 9 轮）。
  bool _captureSettled = false;

  /// 最近一次 main-frame 就绪等待的结论（第 8 轮），抓取产物
  /// 上交前并入诊断（CaptureDiagnostics.mainFrameReady/Url）。
  MainFrameReadiness? _lastMainFrameReadiness;

  /// 正在执行的 main-frame 等待脚本的 waitId 集合（第 9 轮）。
  /// 任务取消时逐个经 evaluateJavascript 触发页内的
  /// __melosAbortHooks[waitId]，JS 侧立刻断开观察器与定时器
  /// 并 resolve，Dart 侧同时已用 Future.any 脱身（见
  /// _waitForMainFrameContent）。
  final Set<String> _activeWaitIds = <String>{};
  int _waitSequence = 0;
  int _baselineSequence = 0;
  bool _holdsLoginLock = false;
  bool _authenticated = false;

  /// 最近一次确认已认证的时刻（第 10 轮）：后台抓取距上次
  /// 认证超过 25 分钟时先回门户入口复检会话（门户会话约
  /// 30 分钟），而不是直接深链撞过期页。
  DateTime? _lastAuthenticatedAt;
  bool _navigationStarted = false;
  bool _exportStarted = false;
  bool _externalSite = false;
  String? _lastPageState;
  Uri? _currentUrl;
  Completer<void>? _sectionLoadCompleter;

  /// 栏目加载等待的导航代次与期望栏目（第 11 轮，外援 B
  /// 项）：_onLoadStart 每来一次主帧导航 epoch +1；
  /// loadSection 登记等待开始时的 epoch 与目标 tabId，
  /// _onLoadStop 只在「等待之后发生过新导航、且停靠 URL
  /// 的 tabId 与目标一致」时才完成等待。此前任何一次门户
  /// URL 的 loadStop 都能完成它——用户点击等无关加载会误
  /// 完成抓取的等待，让深链在错页上继续点子目标/抓错页。
  int _navigationEpoch = 0;
  int _sectionLoadEpoch = -1;
  String? _sectionLoadExpectedTabId;
  Timer? _backgroundSessionTimeout;
  final _urlChanges = StreamController<Uri?>.broadcast();

  static const _pageObserver = r'''
    (() => {
      if (window.__melosPortalObserver) return;
      window.__melosPortalObserver = true;
      let previous = '';
      const report = () => {
        const rawText = document.body?.innerText ?? '';
        const text = rawText.replace(/\s+/g, '').replace(/　/g, '');
        const hasLoginForm = Array.from(document.forms).some((form) =>
          form.querySelector('input[name="userName"]') &&
          form.querySelector('input[name="password"]'));
        const indicators = {
          login: hasLoginForm,
          authenticating: text.includes('now login...'),
          activeSession: /残り約\d+分/.test(text) || text.includes('ログアウト')
        };
        const state = JSON.stringify(indicators);
        if (indicators.activeSession) window.__melosSilentLogin = false;
        if (state !== previous) {
          previous = state;
          window.flutter_inappwebview.callHandler(
            'portalPageState', '__BRIDGE_TOKEN__', indicators
          );
        }
      };
      new MutationObserver(report).observe(document.documentElement, {
        childList: true,
        subtree: true,
        characterData: true
      });
      report();
    })();
  ''';

  static const _credentialListener = r'''
    (() => {
      if (window.__melosCredentialListener) return;
      window.__melosCredentialListener = true;
      document.addEventListener('submit', (event) => {
        const form = event.target;
        if (!(form instanceof HTMLFormElement)) return;
        const username = form.querySelector('input[name="userName"]')?.value;
        const password = form.querySelector('input[name="password"]')?.value;
        if (username && password && !window.__melosSilentLogin) {
          window.flutter_inappwebview.callHandler(
            'portalCredentialsSubmitted', '__BRIDGE_TOKEN__', username, password
          );
        }
      }, true);
    })();
  ''';

  PortalFunction? get _initialFunction => _request?.function;
  bool get _backgroundSession => _request?.background ?? false;
  bool get _isScheduleFunction => _initialFunction?.name == '履修登録状況照会';

  /// 当前平台是否有 WebView 实现：以插件平台实例是否注册
  /// 为准（真机启动时由插件注册；widget 测试宿主不注册，
  /// defaultTargetPlatform 在测试里报 android、不可靠）。
  /// 无实现时不建控件：后台请求按会话不可用立即收尾（与旧
  /// headless 构造抛错的收尾口径一致），可见请求只显示空壳。
  bool get _webViewSupported => InAppWebViewPlatform.instance != null;

  @override
  void initState() {
    super.initState();
    widget.sessionController._attach(this);
    unawaited(_resolveEnvironment());
  }

  // ------------------------------------------------------------------
  // 请求生命周期（第 10 轮）
  // ------------------------------------------------------------------

  /// 控制器激活一个新请求时调用：重置每请求状态、登记取消
  /// 回调、（后台请求）启动 30 秒预认证兜底，然后驱动流程。
  void _startRequest(PortalSessionRequest request) {
    _request = request;
    _requestFinishing = false;
    _captureSettled = false;
    _capturePendingTarget = null;
    _lastCaptureFailureReason = null;
    _navigationStarted = false;
    _exportStarted = false;
    _pendingCredentials = request.initialCredentials;
    _awaitingManualLogin = request.initialCredentials != null;
    _submitPendingCredentials = request.initialCredentials != null;
    _manualSubmitUntracked = false;
    // 调度器取消（抢占/渲染进程退出）→ 本请求即时收尾（第 9
    // 轮整合设计）：触发在途等待的 abort 钩子并结束请求。
    // 回调在取消时同步触发，内部动作全部 unawaited/尽力而
    // 为，不阻塞调度器。
    request.taskToken?.registerCancelCallback(_onTaskCancelled);
    if (request.background) {
      _backgroundSessionTimeout?.cancel();
      _backgroundSessionTimeout = Timer(const Duration(seconds: 30), () {
        if (!_authenticated && identical(_request, request)) {
          unawaited(_finishBackgroundSession());
        }
      });
    }
    if (!request.background && mounted) {
      // 可见性由 _request 派生（第 11 轮）：此处只需触发重建，
      // build 会按新请求算出 Positioned/IgnorePointer。
      setState(() {});
    }
    if (!_webViewSupported) {
      if (request.background) {
        // 无 WebView 实现的平台：请求按会话不可用收尾，但
        // 不在 controller.start 的同步调用栈里立刻完成
        // （避免重入调度器、也让「読み取り中」状态有机会
        // 渲染一帧，与旧实现等环境解析后才收尾的时序一致），
        // 推迟到本帧结束。
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (identical(_request, request)) {
            unawaited(_finishBackgroundSession());
          }
        });
      }
      return;
    }
    unawaited(_driveRequest());
  }

  /// 请求开始后的流程驱动：实例已认证（且后台抓取的会话未
  /// 超过 25 分钟复检阈值）时直接派发；未认证时把实例导航
  /// 回门户入口，由页面状态机（观察器回报 → 登录 → 已认证
  /// 分支）接手派发。静默登录进行中则不重复导航，等它完成
  /// 后的已认证回报来派发。
  Future<void> _driveRequest() async {
    final request = _request;
    if (request == null) return;
    if (_authenticated && !_sessionStaleFor(request)) {
      _dispatchAuthenticated();
      return;
    }
    if (_silentLoginInProgress) return;
    await _loadPortalHome();
  }

  /// 后台请求的会话复检阈值（第 10 轮）：距上次确认已认证
  /// 超过 25 分钟（门户会话约 30 分钟）先回入口复检，避免
  /// 深链直接撞上过期页把失败记错断点。
  bool _sessionStaleFor(PortalSessionRequest request) {
    if (!request.background) return false;
    final last = _lastAuthenticatedAt;
    if (last == null) return true;
    return DateTime.now().difference(last) > const Duration(minutes: 25);
  }

  /// 已认证后的统一派发（状态机的已认证分支与 _driveRequest
  /// 的快速路径共用）：按请求类型收尾/导出/打开功能。
  void _dispatchAuthenticated() {
    final request = _request;
    if (request == null) return;
    if (request.closeOnAuthentication) {
      if (request.background) {
        unawaited(_finishBackgroundSession());
      } else {
        _completeRequest();
      }
      return;
    }
    if (request.structureExport) {
      if (!_exportStarted) {
        _exportStarted = true;
        unawaited(_runStructureExport());
      }
      return;
    }
    if (request.function != null && !_navigationStarted) {
      _navigationStarted = true;
      unawaited(_openInitialFunction());
    }
  }

  /// 把实例导航回门户入口，强制状态机重新回报页面状态。
  Future<void> _loadPortalHome() async {
    final controller = _controller;
    if (controller == null) {
      // 控件还没建：建成后的首次加载会驱动状态机，请求届时
      // 由已认证/登录分支派发，不在这里补动作。
      return;
    }
    _lastPageState = null;
    try {
      await controller.loadUrl(
        urlRequest: URLRequest(url: WebUri(portalBaseUrl)),
      );
    } on Exception {
      _logDiagnostic('portal home reload failed', url: _currentUrl);
    }
  }

  /// 控制器在可见请求抢占后台请求时调用：按取消语义收尾
  /// 当前请求（在途等待触发 abort 钩子；抓取终态由 main 侧
  /// 令牌语义裁决——调度器先行取消令牌时 _onTaskCancelled
  /// 已走同一路，两路幂等）。
  void _abortActiveRequest() {
    for (final waitId in _activeWaitIds.toList()) {
      _fireWaitAbort(waitId);
    }
    if (_backgroundSession) {
      unawaited(_finishBackgroundSession());
    }
  }

  /// 凭据被清除后作废会话标记并回入口（控制器转达）。
  void _invalidateSession() {
    _authenticated = false;
    _lastAuthenticatedAt = null;
    unawaited(_loadPortalHome());
  }

  /// 结束当前请求：停靠实例、完成请求的 Future、通知控制
  /// 器激活下一个排队请求。
  void _completeRequest() {
    final request = _request;
    if (request == null) return;
    _backgroundSessionTimeout?.cancel();
    _request = null;
    // 可见性随 _request 派生（第 11 轮）：清掉请求即停靠，
    // 下面的 setState 触发重建、输入状态强制复位。
    if (mounted) setState(() {});
    request.complete();
    widget.sessionController._requestFinished(request);
  }

  /// 用户在可见区点返回：结束可见请求并停靠实例（实例与
  /// 会话都保留，下次打开功能页直接复用）。
  void _dismissVisibleRequest() {
    final request = _request;
    if (request == null || request.background) return;
    _completeRequest();
  }

  /// 任务令牌被取消时的收尾（第 9 轮，协作式）。第 10 轮起
  /// 去掉硬 stopLoading：它会销毁页内脚本上下文，未完成的
  /// JS 调用会撞上已释放的执行环境；协作式取消只触发等待
  /// 脚本的 abort 钩子（JS 侧观察器/定时器清理），Dart 侧
  /// 等待已用 Future.any 与令牌竞速脱身，足够了。
  void _onTaskCancelled() {
    for (final waitId in _activeWaitIds.toList()) {
      _fireWaitAbort(waitId);
    }
    if (_backgroundSession) {
      unawaited(_finishBackgroundSession());
    }
  }

  /// 经 evaluateJavascript 触发等待脚本的双向中止钩子。
  /// 尽力而为：页面正在导航/进程已死时调用失败直接吞掉。
  void _fireWaitAbort(String waitId) {
    final controller = _controller;
    if (controller == null) return;
    unawaited(
      controller
          .evaluateJavascript(
            source:
                'window.__melosAbortHooks && '
                'window.__melosAbortHooks["$waitId"] && '
                'window.__melosAbortHooks["$waitId"]();',
          )
          .catchError((_) => null),
    );
  }

  Future<void> _resolveEnvironment() async {
    final environment = await sharedPortalWebViewEnvironment();
    if (!mounted) return;
    setState(() {
      _webViewEnvironment = environment;
      _environmentReady = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final request = _request;
    final visible = _portalVisible;
    final mediaSize = MediaQuery.of(context).size;
    return Positioned(
      left: visible ? 0 : -10000,
      top: 0,
      width: visible ? mediaSize.width : 1280,
      height: visible ? mediaSize.height : 800,
      child: IgnorePointer(
        ignoring: !visible,
        child: Scaffold(
          appBar: AppBar(
            leading: visible
                ? IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: _dismissVisibleRequest,
                  )
                : null,
            title: Text(request?.title ?? ''),
            actions: [
              if (visible &&
                  _isScheduleFunction &&
                  request?.onScheduleHtml != null)
                IconButton(
                  tooltip: widget.readScheduleLabel,
                  onPressed: _captureScheduleManually,
                  icon: const Icon(Icons.download_outlined),
                ),
              if (_lastLoginFailureReason != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Text(
                    '最近一次登录失败：$_lastLoginFailureReason',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
          body: Column(
            children: [
              if (_externalSite)
                Card(
                  margin: const EdgeInsets.all(8),
                  child: ListTile(
                    leading: const Icon(Icons.open_in_new),
                    title: Text(widget.externalSiteLabel),
                  ),
                ),
              Expanded(
                child: !_environmentReady
                    ? const Center(child: CircularProgressIndicator())
                    : !_webViewSupported
                    ? const SizedBox.shrink()
                    : InAppWebView(
                        key: ValueKey<int>(_webViewGeneration),
                        initialUrlRequest: URLRequest(
                          url: WebUri(portalBaseUrl),
                        ),
                        webViewEnvironment: _webViewEnvironment,
                        initialSettings: _webViewSettings,
                        onWebViewCreated: _onWebViewCreated,
                        shouldOverrideUrlLoading: _shouldOverrideUrlLoading,
                        onCreateWindow: _onCreateWindow,
                        onLoadStart: _onLoadStart,
                        onLoadStop: _onLoadStop,
                        onJsAlert: _onJsAlert,
                        onJsConfirm: _onJsConfirm,
                        onJsPrompt: _onJsPrompt,
                        onReceivedError: _onReceivedError,
                        onRenderProcessGone: _onRenderProcessGone,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InAppWebViewSettings get _webViewSettings => InAppWebViewSettings(
    javaScriptEnabled: true,
    useShouldOverrideUrlLoading: true,
    supportMultipleWindows: true,
  );

  /// WebView2 渲染进程退出（第 9 轮机制 + 第 10 轮串行重建）。
  ///
  /// 首行先置空 controller 引用：进程已死，任何迟到的在途
  /// 调用都不许再碰旧 controller。随后按进程退出取消令牌
  /// （在跑任务快速失败、不等脚本超时）、收尾后台请求，最
  /// 后才换代重建控件——置空 → 收尾 → 再建，永不双实例。
  Future<void> _onRenderProcessGone(
    InAppWebViewController controller,
    RenderProcessGoneDetail detail,
  ) async {
    _controller = null;
    _logDiagnostic(
      'render process gone didCrash=${detail.didCrash}',
      url: _currentUrl,
    );
    _authenticated = false;
    _lastAuthenticatedAt = null;
    _request?.taskToken?.cancel(reason: CancelReason.renderProcessGone);
    if (_backgroundSession) {
      await _finishBackgroundSession();
    }
    if (mounted) {
      setState(() => _webViewGeneration++);
    }
  }

  /// 后台请求收尾（第 10 轮）：抓取进行中请求被异常结束时
  /// 补报失败，让原生侧状态落到终态；正常完成路径在交付
  /// 产物/上报失败时已清零 _capturePendingTarget，不会走到
  /// 这里重复上报。最后经 _completeRequest 停靠并交棒。
  Future<void> _finishBackgroundSession() async {
    final request = _request;
    if (request == null || !request.background) return;
    if (_requestFinishing || request.isFinished) return;
    _requestFinishing = true;
    _backgroundSessionTimeout?.cancel();
    var pendingTarget = _capturePendingTarget;
    if (pendingTarget == null && !_captureSettled) {
      // 抓取还没开始请求就结束了（第 9 轮补的缺口）：认证
      // 没过（静默登录失败、预认证超时、渲染进程退出、平台
      // 无 WebView）时 _openInitialFunction 根本没跑到，
      // _capturePendingTarget 一直是 null——原生侧状态会永远
      // 停在「读取中」。本请求若是课表抓取型（回调在位），
      // 按其目标补报。
      if (_isScheduleFunction && request.onScheduleHtml != null) {
        pendingTarget = 'schedule';
      }
    }
    if (pendingTarget != null) {
      _capturePendingTarget = null;
      _logDiagnostic(
        'background request ended mid-capture target=$pendingTarget',
      );
      request.onCaptureFailed?.call(pendingTarget, 'capture_session_ended');
    }
    _completeRequest();
  }

  void _onWebViewCreated(InAppWebViewController controller) {
    _controller = controller;
    controller.addJavaScriptHandler(
      handlerName: 'portalCredentialsSubmitted',
      callback: _captureCredentials,
    );
    controller.addJavaScriptHandler(
      handlerName: 'portalPageState',
      callback: _onPageState,
    );
  }

  Future<NavigationActionPolicy> _shouldOverrideUrlLoading(
    InAppWebViewController controller,
    NavigationAction action,
  ) async {
    final uri = action.request.url;
    if (uri == null || isPortalUrl(uri)) {
      _logDiagnostic('navigation allowed', url: uri);
      return NavigationActionPolicy.ALLOW;
    }
    if (uri.scheme == 'about') {
      // about:blank 是门户 iframe 的初始/过渡页（真实快照里
      // #main-frame 的 iframe 初始即空白帧），拦掉会让帧
      // 导航静默失效；放行（第 11 轮外援复核补充）。本回调
      // 只看 URL 本身做决定，绝不引用任何忙碌/抓取锁状态。
      _logDiagnostic('navigation allowed', url: uri);
      return NavigationActionPolicy.ALLOW;
    }
    if (uri.scheme == 'https' || uri.scheme == 'http') {
      _logDiagnostic('navigation allowed', url: uri);
      return NavigationActionPolicy.ALLOW;
    }
    if (uri.scheme == 'javascript') {
      // 门户页内控件的 javascript: 动作是页面自身的功能
      // （portlet 内的翻页/展开等），拦掉只会让页内操作
      // 失效；本 WebView 只承载门户自身页面，放行（第 11
      // 轮）。页面脚本本来就能自由执行，这不扩大任何权限。
      _logDiagnostic('navigation allowed', url: uri);
      return NavigationActionPolicy.ALLOW;
    }
    _logDiagnostic('navigation cancelled', url: uri);
    return NavigationActionPolicy.CANCEL;
  }

  Future<bool> _onCreateWindow(
    InAppWebViewController controller,
    CreateWindowAction action,
  ) async {
    final url = action.request.url;
    if (url == null || (url.scheme != 'https' && url.scheme != 'http')) {
      return false;
    }
    await controller.loadUrl(urlRequest: action.request);
    return true;
  }

  void _onLoadStart(InAppWebViewController controller, WebUri? url) {
    _navigationEpoch++;
    _currentUrl = url;
    _urlChanges.add(url);
    _logDiagnostic('load started', url: url);
    if (url != null) {
      final external = !isPortalUrl(url);
      if (external != _externalSite && mounted) {
        setState(() => _externalSite = external);
      }
    }
  }

  Future<void> _onLoadStop(
    InAppWebViewController controller,
    WebUri? url,
  ) async {
    _logDiagnostic('load completed', url: url);
    if (url == null || !isPortalUrl(url)) return;
    // 栏目等待只认「等待开始后发生、且落点 tabId 与目标
    // 一致」的这次停靠（第 11 轮）：无关加载不许误完成。
    final sectionCompleter = _sectionLoadCompleter;
    if (sectionCompleter != null &&
        _navigationEpoch > _sectionLoadEpoch &&
        url.queryParameters['tabId'] == _sectionLoadExpectedTabId) {
      _sectionLoadCompleter = null;
      sectionCompleter.complete();
    }
    _lastPageState = null;
    await controller.evaluateJavascript(
      source: _pageObserver.replaceFirst('__BRIDGE_TOKEN__', _bridgeToken),
    );
    await controller.evaluateJavascript(
      source: _credentialListener.replaceFirst(
        '__BRIDGE_TOKEN__',
        _bridgeToken,
      ),
    );
  }

  /// JS 对话框只记日志、不接管（第 11 轮，H6 保险）：门户页
  /// 的 alert/confirm/prompt 一律交回平台默认对话框
  /// （handledByClient: false）。此前未挂任何处理器，Windows
  /// 插件的默认行为无日志可查；挂上后留痕且保证不吞——若某
  /// 个菜单动作依赖 confirm 返回值，默认对话框能正常回话。
  Future<JsAlertResponse?> _onJsAlert(
    InAppWebViewController controller,
    JsAlertRequest request,
  ) async {
    _logDiagnostic('js alert passthrough', url: _currentUrl);
    return JsAlertResponse(handledByClient: false);
  }

  Future<JsConfirmResponse?> _onJsConfirm(
    InAppWebViewController controller,
    JsConfirmRequest request,
  ) async {
    _logDiagnostic('js confirm passthrough', url: _currentUrl);
    return JsConfirmResponse(handledByClient: false);
  }

  Future<JsPromptResponse?> _onJsPrompt(
    InAppWebViewController controller,
    JsPromptRequest request,
  ) async {
    _logDiagnostic('js prompt passthrough', url: _currentUrl);
    return JsPromptResponse(handledByClient: false);
  }

  void _onReceivedError(
    InAppWebViewController controller,
    WebResourceRequest request,
    WebResourceError error,
  ) {
    _logDiagnostic('load error', url: request.url);
    if (request.isForMainFrame == true) {
      // 主帧加载被中止/失败时 onLoadStop 永不来：立刻解开
      // 栏目加载等待（第 11 轮，外援 B 项），别空等满 20
      // 秒超时；后续 clickChild 命中不到目标会自然降级，
      // 调度器槽位则由请求收尾路径释放，不会被这个等待
      // 永久占住（20 秒超时仍在，作为最后看门狗）。
      final sectionCompleter = _sectionLoadCompleter;
      if (sectionCompleter != null) {
        _sectionLoadCompleter = null;
        sectionCompleter.complete();
      }
      if (_backgroundSession) {
        unawaited(_finishBackgroundSession());
      } else {
        _showMessage(widget.loadFailedMessage);
      }
    }
  }

  Future<dynamic> _captureCredentials(List<dynamic> arguments) async {
    final url = _currentUrl;
    if (arguments.length < 3 ||
        arguments[0] != _bridgeToken ||
        url == null ||
        !isPortalUrl(url)) {
      return false;
    }
    final username = arguments[1];
    final password = arguments[2];
    if (username is! String ||
        password is! String ||
        !PortalCredentials(username: username, password: password).isUsable) {
      return false;
    }
    _pendingCredentials = PortalCredentials(
      username: username,
      password: password,
    );
    // ロックが取れた場合だけ「手動ログイン待ち」として追跡する。
    // 別インスタンスが保持中なら戻り値を握りつぶさず、保存専用の
    // 未追跡フラグに切り替える（以前は取得結果を無視していた）。
    if (_acquireLoginLock()) {
      _awaitingManualLogin = true;
    } else {
      _manualSubmitUntracked = true;
      _logDiagnostic(
        'manual submit captured while another login holds the lock',
        url: url,
      );
    }
    _submitPendingCredentials = false;
    return true;
  }

  Future<dynamic> _onPageState(List<dynamic> arguments) async {
    final url = await _controller?.getUrl();
    if (arguments.length < 2 ||
        arguments[0] != _bridgeToken ||
        arguments[1] is! Map ||
        url == null ||
        !isPortalUrl(url) ||
        !mounted) {
      return null;
    }
    final value = arguments[1] as Map;
    var state = portalPageStateFromIndicators(
      hasLoginForm: value['login'] == true,
      isAuthenticating: value['authenticating'] == true,
      hasActiveSession: value['activeSession'] == true,
      isMainPage: url.queryParameters['page'] == 'main',
    );
    if (state.name == _lastPageState) return null;
    _logDiagnostic(
      'page state ${_lastPageState ?? 'unknown'} -> ${state.name}',
      url: url,
    );
    _lastPageState = state.name;
    switch (state) {
      case PortalPageState.authenticated:
        _authenticated = true;
        _lastAuthenticatedAt = DateTime.now();
        _backgroundSessionTimeout?.cancel();
        _loginGuard.authenticated();
        _releaseLoginLock();
        _lastLoginFailureReason = null;
        _silentLoginInProgress = false;
        final pending = _pendingCredentials;
        _pendingCredentials = null;
        _awaitingManualLogin = false;
        _manualSubmitUntracked = false;
        _submitPendingCredentials = false;
        if (pending != null) {
          widget.onCredentialsAuthenticated?.call(pending);
          try {
            await persistCredentialsForLogin(
              store: widget.credentials,
              credentials: pending,
              rememberPassword: widget.rememberPassword,
            );
          } on Exception {
            _logDiagnostic('credential persistence failed', url: url);
          }
        }
        await widget.onAuthenticated?.call();
        // 统一派发（第 10 轮）：收尾型请求在此结束、导出与
        // 功能导航在此启动。无活动请求时（常驻待命）什么都
        // 不做——会话标记已更新，下一个请求走快速路径。
        _dispatchAuthenticated();
      case PortalPageState.authenticating:
        return null;
      case PortalPageState.login:
        // 会话中途过期回到登录页：正在跑的导航作废，重登
        // 成功后由已认证分支重新派发打开目标功能。
        _navigationStarted = false;
        if (_pendingCredentials != null && _submitPendingCredentials) {
          _submitPendingCredentials = false;
          await _submitCredentials(_pendingCredentials!);
          return null;
        }
        if (_awaitingManualLogin || _manualSubmitUntracked) {
          _awaitingManualLogin = false;
          _manualSubmitUntracked = false;
          _pendingCredentials = null;
          _submitPendingCredentials = false;
          await _resetSilentLoginFlag();
          _releaseLoginLock();
          _recordLoginFailure('login_failed');
          _showMessage(widget.loginFailedMessage);
          return null;
        }
        if (_silentLoginInProgress) {
          _silentLoginInProgress = false;
          _loginGuard.rejected();
          await _resetSilentLoginFlag();
          _releaseLoginLock();
          _recordLoginFailure('silent_login_failed');
          _showMessage(widget.silentLoginFailedMessage);
          return null;
        }
        if (!widget.rememberPassword) {
          // No stored credentials may be used and no silent-login failure
          // banner should be shown: hand the user back to the app login page
          // instead of showing a silent-login failure banner.
          if (_request != null && !_backgroundSession) {
            widget.onSessionExpired?.call();
            _completeRequest();
          }
          return null;
        }

        // 可见浏览中禁止状态机抢方向盘（第 11 轮）：用户正在
        // 门户页里点菜单切换页面时，壳页重载的瞬时 login
        // 报告（表单先到、会话指标未到）不许触发凭据提交——
        // 门户登录流程会把壳页重载回落地页，用户刚点开的
        // 页面被扔掉，真机表现为「登录后没法切换页面」。
        // 会话标记在此作废，留给后续后台请求重新判定；真
        // 过期时门户自己的登录表单就在页内，用户手动登录
        // 由既有凭据监听器捕获落盘。判定函数与理由见
        // portal_auth.dart 的 silentLoginSuppressedForVisibleBrowsing。
        final activeRequest = _request;
        if (silentLoginSuppressedForVisibleBrowsing(
          hasActiveRequest: activeRequest != null,
          requestIsBackground: activeRequest?.background ?? true,
          requestHasInitialCredentials:
              activeRequest?.initialCredentials != null,
          requestCloseOnAuthentication:
              activeRequest?.closeOnAuthentication ?? false,
        )) {
          _authenticated = false;
          _lastAuthenticatedAt = null;
          _logDiagnostic(
            'login state ignored during visible browsing',
            url: url,
          );
          return null;
        }

        // 瞬时误报防抖（第 11 轮）：后台/待命路径同样可能撞上
        // 同一瞬时 login 报告。等 800ms，期间已认证报告到达
        // （状态翻转）、或请求已被替换/结束时，本次报告按
        // 瞬时误报丢弃，不提交凭据；800ms 后仍是 login 且
        // 仍未认证，才是真登录页，照旧静默登录。
        final requestAtReport = _request;
        await Future<void>.delayed(const Duration(milliseconds: 800));
        if (!mounted ||
            _authenticated ||
            _silentLoginInProgress ||
            _lastPageState != PortalPageState.login.name ||
            !identical(_request, requestAtReport)) {
          return null;
        }

        await _trySilentLogin();
      case PortalPageState.unknown:
        return null;
    }
    return null;
  }

  bool _acquireLoginLock() {
    if (_holdsLoginLock) return true;
    if (!PortalLoginMutex.tryAcquire()) return false;
    _holdsLoginLock = true;
    return true;
  }

  void _releaseLoginLock() {
    if (!_holdsLoginLock) return;
    _holdsLoginLock = false;
    PortalLoginMutex.release();
  }

  void _recordLoginFailure(String reason) {
    _logDiagnostic('login failed: $reason', url: _currentUrl);
    if (mounted) {
      setState(() {
        _lastLoginFailureReason = reason;
      });
    } else {
      _lastLoginFailureReason = reason;
    }
  }

  Future<void> _trySilentLogin() async {
    if (!widget.rememberPassword) {
      return;
    }
    if (_silentLoginInProgress) return;
    if (!_acquireLoginLock()) {
      _logDiagnostic(
        'silent login skipped: another login is in progress',
        url: _currentUrl,
      );
      return;
    }
    PortalCredentials? credentials;
    try {
      credentials = await _loginGuard.beginAttempt();
    } on FormatException {
      _logDiagnostic('stored credentials rejected', url: _currentUrl);
      _releaseLoginLock();
      _recordLoginFailure('stored_credentials_rejected');
      _showMessage(widget.silentLoginFailedMessage);
      return;
    }
    if (credentials == null) {
      _releaseLoginLock();
      return;
    }
    _silentLoginInProgress = true;
    await _submitCredentials(credentials, silent: true);
  }

  Future<void> _submitCredentials(
    PortalCredentials credentials, {
    bool silent = false,
  }) async {
    if (!credentials.isUsable) {
      await _handleSubmissionFailure(silent, 'credentials_missing');
      return;
    }
    final controller = _controller;
    if (!_acquireLoginLock()) {
      await _handleSubmissionFailure(silent, 'login_in_progress');
      return;
    }
    if (controller == null) {
      await _handleSubmissionFailure(silent, 'webview_not_ready');
      return;
    }
    _silentLoginInProgress = silent;
    try {
      final result = await controller.callAsyncJavaScript(
        functionBody: portalLoginSubmitFunctionBody,
        arguments: {
          'username': credentials.username,
          'password': credentials.password,
        },
      );
      final resultValue = result?.value;
      final scriptFailure = resultValue is Map ? resultValue['error'] : null;
      if (result?.error != null ||
          resultValue is! Map ||
          resultValue['ok'] != true) {
        await _handleSubmissionFailure(
          silent,
          result?.error != null
              ? 'script_error'
              : scriptFailure is String
              ? scriptFailure
              : 'script_execution_failed',
        );
      }
    } on Exception {
      await _handleSubmissionFailure(silent, 'script_exception');
    }
  }

  Future<void> _handleSubmissionFailure(bool silent, String reason) async {
    _releaseLoginLock();
    _recordLoginFailure(reason);
    _silentLoginInProgress = false;
    _submitPendingCredentials = false;
    _logDiagnostic('credential submission failed: $reason', url: _currentUrl);
    await _resetSilentLoginFlag();
    if (silent && _loginGuard.canRetry && mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (mounted && !_authenticated) await _trySilentLogin();
      return;
    }
    _pendingCredentials = null;
    _awaitingManualLogin = false;
    _manualSubmitUntracked = false;
    _submitPendingCredentials = false;
    if (mounted) {
      _showMessage(
        silent ? widget.silentLoginFailedMessage : widget.loginFailedMessage,
      );
    }
  }

  Future<void> _resetSilentLoginFlag() async {
    try {
      await _controller?.evaluateJavascript(
        source: 'window.__melosSilentLogin = false;',
      );
    } on Exception {
      _logDiagnostic('silent-login flag reset failed', url: _currentUrl);
    }
  }

  /// 请求是否已被取代或取消（第 11 轮，H3 竞态守卫）：
  /// 深链/抓取/导出是多步异步流水线，每一步之间都要查。
  /// 请求被前台抢占或令牌取消后，迟到的续段不许再往页里
  /// 注入脚本或点击元素（点栏目菜单、切学期标签）——控制
  /// 权已经交到用户手里，再动页面就是跟用户打架。此前只有
  /// 产物投递前的 identical 守卫，拦得住投递、拦不住这些
  /// 页内副作用（本轮核实坐实：第 10 轮的取消路径本身不做
  /// 收尾导航，但被取消流水线的续段仍会把学期标签点掉）。
  bool _requestSuperseded(PortalSessionRequest? request) =>
      !identical(_request, request) ||
      (request?.taskToken?.isCancelled ?? false);

  Future<void> _openInitialFunction() async {
    final request = _request;
    final function = request?.function;
    if (request == null || function == null) return;
    PortalNavigationOutcome? outcome;
    var navigationTimedOut = false;
    try {
      outcome = await PortalDeepLinker().open(function, this);
      _logDiagnostic('deep-link result ${outcome.name}', url: _currentUrl);
    } on TimeoutException {
      navigationTimedOut = true;
      _logDiagnostic('deep-link timeout', url: _currentUrl);
    }
    // 深链期间请求被抢占/取消：不再进入抓取（第 11 轮）。
    if (_requestSuperseded(request)) return;
    // 课表抓取不再以深链「到达」为前置条件（第 6 轮）：
    // 标题校验是精确字符串匹配，真实页面标题多一个后缀就会误判
    // 未到达，而数据可能已经在屏。课表解析器对页面结构有
    // 严格校验，抓错页只会响亮地解析失败、不会填错数据，故先试
    // 抓取、以解析结果为准；导航没到达又抓失败时，把导航结果
    // 拼进失败原因（navigation_not_arrived / navigation_timeout），
    // 下一轮真机看原生页小字即可分辨断点。
    // 只读功能内容不同：通用解析器对栏目页也能「解析成功」，
    // 抓错页会填错内容，故维持到达后才抓。
    final isScheduleCapture =
        _isScheduleFunction && request.onScheduleHtml != null;
    if (isScheduleCapture) {
      _lastCaptureFailureReason = null;
      _capturePendingTarget = 'schedule';
      final captured = await _captureSchedule();
      if (!identical(_request, request)) return;
      if (!captured) {
        var reason = _lastCaptureFailureReason ?? 'capture_failed';
        if (navigationTimedOut) {
          reason = 'navigation_timeout+$reason';
        } else if (outcome != PortalNavigationOutcome.arrived) {
          reason = 'navigation_not_arrived+$reason';
        }
        _reportCaptureFailure('schedule', reason);
        if (mounted) {
          _showMessage(
            widget.navigationFallbackMessage.replaceFirst(
              '{function}',
              function.childTarget,
            ),
          );
        }
        // 后台抓取失败即结束请求（第 8 轮）：失败已上报、状态
        // 已落终态。可见页维持第 6 轮行为（留在页内让用户看
        // 消息/手动重试）。
        if (request.background) {
          await _finishBackgroundSession();
        }
      }
      return;
    }
    if (outcome == PortalNavigationOutcome.arrived &&
        function.isReadOnly &&
        request.onFunctionHtml != null) {
      _lastCaptureFailureReason = null;
      _capturePendingTarget = 'function';
      final captured = await _captureFunctionContent();
      if (!identical(_request, request)) return;
      if (!captured) {
        _reportCaptureFailure(
          'function',
          _lastCaptureFailureReason ?? 'capture_failed',
        );
        if (request.background) {
          await _finishBackgroundSession();
        }
      }
      return;
    }
    if ((navigationTimedOut ||
            outcome == PortalNavigationOutcome.sectionFallback) &&
        mounted) {
      _showMessage(
        widget.navigationFallbackMessage.replaceFirst(
          '{function}',
          function.childTarget,
        ),
      );
    }
  }

  void _reportCaptureFailure(String target, String reason) {
    // 失败已上报 = 抓取落终态，清掉进行中标记，避免请求
    // 结束时重复补报（第 8 轮）。
    _captureSettled = true;
    if (_capturePendingTarget == target) _capturePendingTarget = null;
    _logDiagnostic(
      'capture failed target=$target reason=$reason',
      url: _currentUrl,
    );
    _request?.onCaptureFailed?.call(target, reason);
  }

  /// AppBar 手动抓取按钮：失败同样经 onCaptureFailed 留痕，
  /// 不再只有 snackbar。
  Future<void> _captureScheduleManually() async {
    _lastCaptureFailureReason = null;
    final captured = await _captureSchedule();
    if (!captured) {
      _reportCaptureFailure(
        'schedule',
        _lastCaptureFailureReason ?? 'capture_failed',
      );
    }
  }

  /// 抓取完成后的收尾（第 8 轮改，第 10 轮适配单实例）：
  /// 后台抓取结束后台请求；可见只读抓取产物交付后结束可见
  /// 请求、实例停靠回原生页（不再 pop 路由——宿主页没有
  /// 路由可 pop）。抓取自第 8 轮起与可见浏览隔离：读取按钮
  /// 走后台请求，用户切换原生页碰不到抓取。
  Future<void> _closeCapturePage() async {
    if (_backgroundSession) {
      await _finishBackgroundSession();
    } else {
      _completeRequest();
    }
  }

  /// 等待 main-frame 的 iframe 加载出目标内容（第 8 轮）。
  ///
  /// 真实快照的决定性事实：功能页不在顶层文档里，而是门户 JS
  /// 把内容异步加载进 `#main-frame` portlet 内的 iframe；深链
  /// 点击只是触发加载，点完不等于内容已到。本方法用等待脚本
  /// 确认双条件（iframe 文档已变且目标形状已在该文档内出现；
  /// reload 模式为学期切换后的重载完成判定）。就绪与否不作
  /// 门闸：超时/脚本失败返回 null 或 ready=false 后抓取照常
  /// 继续提取，断点由四态判定与诊断里的 mainFrameReady 字段
  /// 裁决（第 6、7 轮拆门闸的口径不变）。
  Future<MainFrameReadiness?> _waitForMainFrameContent({
    required String target,
    required String mode,
    bool skipBaselineMark = false,
    String? baselineId,
  }) async {
    final controller = _controller;
    if (controller == null) return null;
    final token = _request?.taskToken;
    final waitId =
        'wait-${++_waitSequence}-${DateTime.now().microsecondsSinceEpoch}';
    _activeWaitIds.add(waitId);
    try {
      final scriptFuture = controller
          .callAsyncJavaScript(
            functionBody: portalMainFrameWaitFunctionBody,
            arguments: {
              'target': target,
              'timeoutMs': 12000,
              'quietMs': 150,
              'mode': mode,
              'waitId': waitId,
              'skipBaselineMark': skipBaselineMark,
              if (baselineId != null) 'baselineId': baselineId,
            },
          )
          .timeout(const Duration(seconds: 17));
      CallAsyncJavaScriptResult? result;
      if (token == null) {
        result = await scriptFuture;
      } else {
        // 与取消竞速（第 9 轮补充②①）：令牌一取消就脱身，
        // 不死等脚本 IPC；JS 侧由 _onTaskCancelled 触发的
        // abort 钩子收尾（观察器/定时器清理）。脚本 Future
        // 之后即使迟到完成/报错也无人再读，吞掉防未处理异常。
        unawaited(scriptFuture.then((_) {}, onError: (_) {}));
        result = await Future.any<CallAsyncJavaScriptResult?>([
          scriptFuture,
          token.onCancelled.then<CallAsyncJavaScriptResult?>((_) => null),
        ]);
        if (token.isCancelled) {
          _logDiagnostic(
            'main-frame wait aborted target=$target mode=$mode '
            'reason=${token.cancelReason}',
            url: _currentUrl,
          );
          return const MainFrameReadiness(
            ready: false,
            finishReason: 'aborted',
            elapsedMs: 0,
            framePath: null,
            frameUrl: null,
            frames: [],
          );
        }
      }
      final value = result?.value;
      if (result?.error != null || value is! Map) {
        _logDiagnostic(
          'main-frame wait failed target=$target mode=$mode',
          url: _currentUrl,
        );
        return null;
      }
      final readiness = MainFrameReadiness.fromScriptResult(value);
      _logDiagnostic(
        'main-frame wait target=$target mode=$mode '
        'ready=${readiness.ready} reason=${readiness.finishReason} '
        'elapsed=${readiness.elapsedMs}ms '
        'frame=${readiness.framePath ?? '-'} '
        'term=${readiness.termAtStart ?? '-'}->${readiness.pageTerm ?? '-'}',
        url: _currentUrl,
      );
      return readiness;
    } on Exception {
      _logDiagnostic(
        'main-frame wait exception target=$target mode=$mode',
        url: _currentUrl,
      );
      return null;
    } finally {
      _activeWaitIds.remove(waitId);
    }
  }

  /// 给当前全部文档打 reload 基线标记（第 9 轮整合衔接点①）。
  ///
  /// 顺序红线：必须在触发动作（点深链/切换学期）之前调用。
  /// 标记打完之后发生的导航产生的新文档不带标记、原文档的
  /// 变更靠 MutationObserver 判定——之后的 reload 等待以
  /// skipBaselineMark + 本次返回的 baselineId 启动，只认不打，
  /// 杜绝「等待启动时新文档已被误标为基线」的竞态。注入失败
  /// （页面未就绪等）返回 null，等待退回自打基线模式。
  Future<String?> _prepareReloadBaseline() async {
    final controller = _controller;
    if (controller == null) return null;
    final baselineId =
        'base-${++_baselineSequence}-${DateTime.now().microsecondsSinceEpoch}';
    try {
      final result = await controller
          .callAsyncJavaScript(
            functionBody: portalBaselineMarkFunctionBody,
            arguments: {'baselineId': baselineId},
          )
          .timeout(const Duration(seconds: 5));
      if (result?.error != null) return null;
      return baselineId;
    } on Exception {
      return null;
    }
  }

  /// 把最近一次就绪等待的结论并入提取诊断后上交。
  CaptureExtraction _withMainFrameReadiness(CaptureExtraction extraction) {
    final readiness = _lastMainFrameReadiness;
    if (readiness == null) return extraction;
    return CaptureExtraction(
      html: extraction.html,
      diagnostics: extraction.diagnostics.copyWith(
        mainFrameReady: readiness.ready,
        mainFrameUrl: readiness.frameUrl,
      ),
    );
  }

  /// 抓到提取产物并交给请求回调返回 true；失败返回 false 且
  /// _lastCaptureFailureReason 已写入原因（由调用方上报）。
  /// 注意抓到产物不等于成功：四态判定与解析成败由上层回调判定。
  /// 第 10 轮加请求同一性守卫：请求已被抢占/结束时迟到的产物
  /// 不许投递给新请求。
  Future<bool> _captureSchedule() async {
    final request = _request;
    final term = academicTermForDate(DateTime.now());
    // 先等功能页真正加载进 main-frame 的 iframe 再动学期与
    // 提取（第 8 轮）：学期控件与课表都在 iframe 文档里，
    // iframe 还是空白时先跑只会扑空。
    _lastMainFrameReadiness = await _waitForMainFrameContent(
      target: 'schedule',
      mode: 'load',
    );
    // 等待期间被抢占/取消：不再往下动页面（第 11 轮）。
    if (_requestSuperseded(request)) return false;
    // 切换学期之前先打基线（第 9 轮整合衔接点①）：顺序固定
    // 为 打基线 → 触发切换 → 轮询观察。基线注入失败时 reload
    // 等待退回自打基线（等待启动瞬间打），语义稍弱但不阻塞。
    final baselineId = await _prepareReloadBaseline();
    if (_requestSuperseded(request)) return false;
    final didSwitch = await _selectCurrentTerm(term);
    if (didSwitch == null) {
      // controller 已消失（控件换代重建）才进这里，属真失败。
      _lastCaptureFailureReason = 'page_not_ready';
      return false;
    }
    if (didSwitch) {
      // 学期切换后等 iframe 重载完成再判命中（第 8 轮 reload
      // 模式，取代第 7 轮提取脚本 waitMutationFirst 的旧口径：
      // 就绪判定统一收口到 main-frame 等待）。基线已提前注入
      // 时以 skipBaselineMark 启动（第 9 轮）。
      _lastMainFrameReadiness = await _waitForMainFrameContent(
        target: 'schedule',
        mode: 'reload',
        skipBaselineMark: baselineId != null,
        baselineId: baselineId,
      );
      if (_requestSuperseded(request)) return false;
    }
    final extraction = await _runExtraction(target: 'schedule');
    if (extraction == null) return false;
    if (!identical(_request, request)) return false;
    request?.onScheduleHtml?.call(_withMainFrameReadiness(extraction), term);
    _capturePendingTarget = null;
    _captureSettled = true;
    await _closeCapturePage();
    return true;
  }

  Future<bool> _captureFunctionContent() async {
    final request = _request;
    if (_requestSuperseded(request)) return false;
    final extraction = await _runExtraction(target: 'function');
    if (extraction == null) return false;
    if (!identical(_request, request)) return false;
    await request?.onFunctionHtml?.call(extraction.html);
    if (!identical(_request, request)) return false;
    _capturePendingTarget = null;
    _captureSettled = true;
    await _closeCapturePage();
    return true;
  }

  /// 注入提取脚本抓取目标内容（第 7 轮，替换第 6 轮的外部轮询
  /// 探针＋整页抓取）。脚本在页内遍历顶层与同源帧、按目标形状
  /// 等待并提取容器，回传 HTML＋帧级诊断；本方法只负责调用与
  /// 定型，脚本失败/页面未就绪时返回 null 并写入失败原因。
  /// 页面抓到了但内容为空（登录页、目标缺失、解析 0 条）不在
  /// 这里判死——产物照常上交，由上层做四态判定。
  Future<CaptureExtraction?> _runExtraction({
    required String target,
    bool waitMutationFirst = false,
  }) async {
    final controller = _controller;
    final url = await controller?.getUrl();
    if (controller == null || url == null || !isPortalUrl(url)) {
      _lastCaptureFailureReason = 'page_not_ready';
      return null;
    }
    try {
      final result = await controller
          .callAsyncJavaScript(
            functionBody: portalExtractionFunctionBody,
            arguments: {
              'target': target,
              'timeoutMs': 5000,
              'quietMs': 150,
              'waitMutationFirst': waitMutationFirst,
            },
          )
          // 脚本自身 5 秒封顶；Dart 侧再加 12 秒兜底（第 8 轮）：
          // 页面导航把脚本上下文销毁时 Future 可能永不完成，
          // 此前这里没有超时，抓取能无限期挂在「读取中」。
          .timeout(const Duration(seconds: 12));
      final value = result?.value;
      if (result?.error != null || value is! Map) {
        _lastCaptureFailureReason = 'capture_script_failed';
        _logDiagnostic('extraction script failed target=$target', url: url);
        return null;
      }
      final diagnostics = CaptureDiagnostics.fromScriptResult(value);
      _logDiagnostic(
        'extraction target=$target ${diagnostics.summary}',
        url: url,
      );
      final html = value['html'];
      if (html is! String || html.isEmpty) {
        _lastCaptureFailureReason = 'capture_empty';
        return null;
      }
      return CaptureExtraction(html: html, diagnostics: diagnostics);
    } on Exception {
      _lastCaptureFailureReason = 'capture_script_failed';
      _logDiagnostic('extraction script exception target=$target', url: url);
      return null;
    }
  }

  /// 对当前 WebView 执行脱敏快照脚本并定型（第 8 轮抽出）。
  Future<DomSnapshot> _snapshotCurrentPage() async {
    final controller = _controller;
    if (controller == null) {
      throw StateError('Portal WebView is not ready.');
    }
    final result = await controller.callAsyncJavaScript(
      functionBody: portalSnapshotFunctionBody,
    );
    return DomSnapshot.fromScriptResult(result?.value);
  }

  /// 功能页 → 就绪等待/提取的目标名（导出与抓取同口径）。
  /// 只有课表页有原生抓取与结构核对需求，其余返回 null
  /// （导出时只导航不等待）。原通知目标随原生通知功能删除
  /// 一并移除（第 10 轮）。
  String? _captureTargetForFunction(PortalFunction function) {
    if (function.name == '履修登録状況照会') return 'schedule';
    return null;
  }

  /// 「ページ構造を書き出す」（第 10 轮一步直达）：作为后台
  /// 请求在唯一实例上跑——逐个把目标功能页按抓取同路导航进
  /// main-frame 并等内容就绪，再逐个快照保存，结果经
  /// [PortalSessionRequest.onExported] 交回 main 在原生页上
  /// 展示。旧实现是「先 push 可见门户页、再点 AppBar 图标」
  /// 的两段式，真机上点导出只跳进门户页、文件根本没生成。
  /// 导航/就绪失败不中止导出：当时的页面状态本身就是诊断
  /// 证据，照常快照保存。
  Future<void> _runStructureExport() async {
    final request = _request;
    if (request == null) return;
    final results = <PortalStructureExportResult>[];
    try {
      const exporter = DomSnapshotExporter();
      if (request.exportTargets.isEmpty) {
        final snapshot = await _snapshotCurrentPage();
        final file = await exporter.save(snapshot);
        results.add(
          PortalStructureExportResult(
            label: '',
            filePath: file.path,
            frameCount: snapshot.frameCount,
            json: snapshot.toExportJsonString(),
          ),
        );
      } else {
        for (final function in request.exportTargets) {
          // 每个目标之间查取代/取消（第 11 轮）：导出被抢占
          // 后不再逐个深链动页面。
          if (_requestSuperseded(request)) return;
          try {
            await PortalDeepLinker().open(function, this);
          } on Exception {
            _logDiagnostic(
              'export navigation failed function=${function.name}',
              url: _currentUrl,
            );
          }
          final target = _captureTargetForFunction(function);
          if (target != null) {
            await _waitForMainFrameContent(target: target, mode: 'load');
          }
          final snapshot = await _snapshotCurrentPage();
          final file = await exporter.save(snapshot, label: target ?? 'page');
          results.add(
            PortalStructureExportResult(
              label: function.name,
              filePath: file.path,
              frameCount: snapshot.frameCount,
              json: snapshot.toExportJsonString(),
            ),
          );
          _logDiagnostic(
            'structure snapshot saved function=${function.name} '
            'frames=${snapshot.frameCount}',
            url: _currentUrl,
          );
        }
      }
    } on Exception {
      _logDiagnostic('structure snapshot failed', url: _currentUrl);
    }
    if (!identical(_request, request)) return;
    request.onExported?.call(results);
    _completeRequest();
  }

  Future<bool?> _selectCurrentTerm(AcademicTerm term) async {
    final controller = _controller;
    if (controller == null) {
      _showMessage(widget.loadFailedMessage);
      return null;
    }
    final CallAsyncJavaScriptResult? result;
    try {
      result = await controller
          .callAsyncJavaScript(
            functionBody: r'''
        const normalize = (value) =>
          String(value || '').replace(/\s+/g, '').replace(/　/g, '');
        const targetTerm = target === 'first' ? '前期' : '後期';
        const frames = Array.from(document.querySelectorAll('iframe'));
        const frameDocs = frames
          .map((frame) => frame.contentDocument)
          .filter((frameDocument) => frameDocument !== null);
        const docs = [document, ...frameDocs];
        const termFromText = (value) => {
          const text = normalize(value);
          const first = text.includes('前期');
          const second = text.includes('後期');
          if (first === second) return null;
          return first ? 'first' : 'second';
        };
        const selectedTerm = (doc) => {
          for (const element of doc.querySelectorAll(
            'input:checked,option:checked,[aria-selected="true"],' +
            '[aria-pressed="true"],.active,.selected'
          )) {
            const labels = element.labels
              ? Array.from(element.labels).map((label) => label.innerText || '')
              : [];
            const ownText = [
              element.innerText || '',
              element.value || '',
              ...labels
            ].join(' ');
            const ownTerm = termFromText(ownText);
            if (ownTerm) return ownTerm;
            if (element.parentElement) {
              const parentTerm = termFromText(
                element.parentElement.innerText || ''
              );
              if (parentTerm) return parentTerm;
            }
          }
          return null;
        };
        const currentTerm = docs.map(selectedTerm).find((value) => value) || null;
        if (currentTerm === target) return {ok: true, clicked: false};

        const selectors =
          'button,a,label,[role="button"],input[type="radio"],' +
          'input[type="submit"],select';
        const controls = docs.flatMap((doc) =>
          Array.from(doc.querySelectorAll(selectors)).filter((item) => {
            if (item.getClientRects().length === 0) return false;
            const labels = item.labels
              ? Array.from(item.labels).map((label) => label.innerText || '')
              : [];
            const text = normalize([
              item.innerText || '',
              item.textContent || '',
              item.value || '',
              ...labels,
              item.parentElement?.innerText || ''
            ].join(' '));
            return item.tagName === 'SELECT'
              ? Array.from(item.options).some((option) =>
                  normalize(option.textContent || '') === targetTerm
                )
              : text.includes(targetTerm);
          }).map((item) => {
            const labels = item.labels
              ? Array.from(item.labels).map((label) => label.innerText || '')
              : [];
            const ownText = normalize([
              item.innerText || '',
              item.textContent || '',
              item.value || '',
              ...labels
            ].join(' '));
            const exact = item.tagName === 'SELECT'
              ? Array.from(item.options).some((option) =>
                  normalize(option.textContent || '') === targetTerm
                )
              : ownText === targetTerm;
            return {item, exact};
          })
        );
        if (controls.length === 0) {
          return {ok: false, error: 'term_control_missing'};
        }

        const control = controls.find((candidate) => candidate.exact)?.item ||
          controls[0].item;
        if (control.tagName === 'SELECT') {
          const option = Array.from(control.options).find((candidate) =>
            normalize(candidate.textContent || '') === targetTerm
          );
          if (!option) return {ok: false, error: 'term_option_missing'};
          control.value = option.value;
          control.dispatchEvent(new Event('change', {
            bubbles: true
          }));
          // 「表示」类提交按钮兜底（第 9 轮）：有些门户改下拉
          // 只更新控件值，必须再点同表单的表示/再表示/検索才
          // 真正提交切换。只认同 form 内的精确文案按钮，不
          // 跨表单乱点；没有这类按钮时维持只发 change 事件。
          const form = control.form || control.closest('form');
          if (form) {
            const submit = Array.from(form.querySelectorAll(
              'button,input[type="submit"],input[type="button"],' +
              'a,[role="button"]'
            )).find((item) => {
              const label = normalize([
                item.innerText || '',
                item.value || '',
                item.textContent || ''
              ].join(' '));
              return label === '表示' || label === '再表示' ||
                label === '検索' || label === '表示する';
            });
            if (submit) submit.click();
          }
        } else {
          control.click();
        }
        return {ok: true, clicked: true};
      ''',
            arguments: {
              'target': term == AcademicTerm.first ? 'first' : 'second',
            },
            // Dart 侧 10 秒兜底（第 8 轮）：页面导航销毁脚本上下文时
            // Future 可能永不完成，按脚本失败处理（下方口径不变）。
          )
          .timeout(const Duration(seconds: 10));
    } on Exception {
      _logDiagnostic(
        'term selection script exception; capturing visible table',
        url: _currentUrl,
      );
      return false;
    }
    // 学期切换失败不再中止抓取（第 6 轮）：履修登録状況照会页默认
    // 显示当前学期，控件找不到/脚本出错时屏上多半已是目标学期，
    // 旧实现直接 return null 让整条抓取静默作废。改为记录日志后
    // 继续抓取（按未切换处理，不要求刷新），页面到底显示哪学期
    // 由探针的学期判定与解析器把关；只有 controller 已消失
    // （控件换代重建）才返回 null 中止。
    if (result?.error != null || result?.value is! Map) {
      _logDiagnostic(
        'term selection script failed; capturing visible table',
        url: _currentUrl,
      );
      return false;
    }
    final value = result!.value as Map;
    if (value['ok'] != true) {
      _logDiagnostic(
        'term selection failed (${value['error']}); capturing visible table',
        url: _currentUrl,
      );
      return false;
    }
    _logDiagnostic(
      'term selection clicked=${value['clicked'] == true}',
      url: _currentUrl,
    );
    return value['clicked'] == true;
  }

  @override
  Future<void> loadSection(String tabId) async {
    final controller = _controller;
    if (controller == null) {
      throw StateError('Portal WebView is not ready.');
    }
    final completer = Completer<void>();
    _sectionLoadCompleter = completer;
    _sectionLoadEpoch = _navigationEpoch;
    _sectionLoadExpectedTabId = tabId;
    try {
      // 先在门户外壳内点原生菜单（第 10 轮）：栏目切换优先点
      // 壳页自己的菜单元素，导航由门户自己的链接/表单提交
      // 完成（保留 POST 与 flow 状态），不再拦截后改用
      // loadUrl 发 GET。菜单元素找不到（壳页结构变化）时才
      // 退回门户公布的栏目地址 portalSectionUrl——那是门户
      // 自己链接的目标、不是拼造的深链，旧实现已验证可达。
      final sectionName = portalSectionNameForTab(tabId);
      final clicked = sectionName != null && await clickChild(sectionName);
      if (!clicked) {
        await controller.loadUrl(
          urlRequest: URLRequest(url: WebUri(portalSectionUrl(tabId))),
        );
      }
      await completer.future.timeout(const Duration(seconds: 20));
    } finally {
      if (identical(_sectionLoadCompleter, completer)) {
        _sectionLoadCompleter = null;
        _sectionLoadExpectedTabId = null;
      }
    }
  }

  @override
  Future<bool> clickChild(String target) async {
    // 轮询等待唯一命中（第 6 轮）：栏目页是 portlet 异步渲染，
    // loadStop 时子功能链接可能还没出现；也可能菜单与 portlet 里
    // 暂时各有一份同名链接、重渲染后才收敛为一个。旧实现即时
    // 单发判定，两种正常时序都会被误判为「点不到」而放弃深链，
    // 抓取根本不启动。改为最多等约 6 秒，命中唯一元素立即点。
    for (var attempt = 0; attempt < 24; attempt++) {
      // 请求被取消/取代后立即停手：继续轮询点击只会去点
      // 用户已经接管的页面（第 11 轮）。
      if (_request?.taskToken?.isCancelled ?? false) return false;
      if (await _clickChildOnce(target)) return true;
      if (!mounted) return false;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    return false;
  }

  Future<bool> _clickChildOnce(String target) async {
    final result = await _controller?.callAsyncJavaScript(
      functionBody: '''
        const normalize = (value) => value.replace(/\\s+/g, ' ').trim();
        const docs = [
          document,
          ...Array.from(document.querySelectorAll('iframe'))
            .map((frame) => frame.contentDocument)
            .filter((frameDocument) => frameDocument !== null)
        ];
        const selectors =
          'a,button,[role="button"],[role="menuitem"],[onclick],input[type="button"],input[type="submit"]';
        const matches = docs.flatMap((frameDocument) =>
          Array.from(frameDocument.querySelectorAll(selectors)).filter((item) =>
            item.getClientRects().length > 0 &&
            normalize(item.innerText || item.value || '') === normalize(target)
          )
        );
        if (matches.length !== 1) return false;
        matches[0].click();
        return true;
      ''',
      arguments: {'target': target},
    );
    return result?.value == true;
  }

  @override
  Future<bool> waitForTitle(String title) async {
    final result = await _controller?.callAsyncJavaScript(
      functionBody: '''
        const normalize = (value) => value.replace(/\\s+/g, ' ').trim();
        const expected = normalize(title);
        const docs = [
          document,
          ...Array.from(document.querySelectorAll('iframe'))
            .map((frame) => frame.contentDocument)
            .filter((frameDocument) => frameDocument !== null)
        ];
        const matches = () => docs.some((frameDocument) =>
          normalize(frameDocument.title || '') === expected ||
          Array.from(frameDocument.querySelectorAll(
            'h1,h2,h3,[role="heading"],.portlet-title,.page-title'
          )).some((item) => normalize(item.innerText || '') === expected)
        );
        if (matches()) return true;
        return await new Promise((resolve) => {
          const observers = [];
          let complete = false;
          const finish = (matched) => {
            if (complete) return;
            complete = true;
            observers.forEach((observer) => observer.disconnect());
            clearTimeout(timeout);
            resolve(matched);
          };
          const check = () => {
            if (matches()) finish(true);
          };
          for (const frameDocument of docs) {
            const observer = new MutationObserver(check);
            observer.observe(frameDocument.documentElement, {
              childList: true,
              subtree: true,
              characterData: true
            });
            observers.push(observer);
          }
          const timeout = setTimeout(() => finish(false), 8000);
          check();
        });
      ''',
      arguments: {'title': title},
    );
    return result?.value == true;
  }

  @override
  Future<bool> waitForExternalDestination() async {
    final current = _currentUrl;
    if (current != null && !isPortalUrl(current)) return true;
    final loadedExternalFrame = await _controller?.evaluateJavascript(
      source: '''
        Array.from(document.querySelectorAll('iframe')).some((frame) => {
          const frameUrl = frame.src.toLowerCase();
          const isHttp = frameUrl.startsWith('http://') ||
            frameUrl.startsWith('https://');
          return isHttp &&
            !frameUrl.startsWith(location.origin.toLowerCase() + '/');
        });
      ''',
    );
    if (loadedExternalFrame == true) {
      if (mounted && !_externalSite) setState(() => _externalSite = true);
      return true;
    }
    try {
      final destination = await _urlChanges.stream
          .firstWhere((url) => url != null && !isPortalUrl(url))
          .timeout(const Duration(seconds: 10));
      return destination != null;
    } on TimeoutException {
      return false;
    }
  }

  void _logDiagnostic(String event, {Uri? url}) {
    final safePath = url?.path.split(';').first ?? '';
    debugPrint('[portal] $event path=$safePath');
  }

  void _showMessage(String message) {
    if (!mounted) return;
    if (_backgroundSession || _request == null) {
      // 后台请求/常驻待命时不弹 snackbar（宿主页停靠在屏幕
      // 外，弹了也看不见），只留日志。
      _logDiagnostic('background message: $message', url: _currentUrl);
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    widget.sessionController._detach(this);
    _releaseLoginLock();
    _backgroundSessionTimeout?.cancel();
    _controller?.removeJavaScriptHandler(
      handlerName: 'portalCredentialsSubmitted',
    );
    _controller?.removeJavaScriptHandler(handlerName: 'portalPageState');
    _urlChanges.close();
    super.dispose();
  }
}
