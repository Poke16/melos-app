import 'dart:async';
import 'dart:io';
import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

class PortalWebViewPage extends StatefulWidget {
  const PortalWebViewPage({
    required this.credentials,
    required this.title,
    required this.externalSiteLabel,
    required this.navigationFallbackMessage,
    required this.loadFailedMessage,
    required this.loginFailedMessage,
    required this.silentLoginFailedMessage,
    required this.readScheduleLabel,
    this.onScheduleHtml,
    this.onFunctionHtml,
    this.onNoticesHtml,
    this.enableStructureExport = false,
    this.exportTargets = const [],
    this.initialCredentials,
    this.closeOnAuthentication = false,
    this.backgroundSession = false,
    this.initialChildTitle,
    this.onAuthenticated,
    this.onCaptureFailed,
    this.rememberPassword = true,
    this.onCredentialsAuthenticated,
    this.onSessionExpired,
    this.onBackgroundSessionFinished,
    this.initialFunction,
    this.taskToken,
    super.key,
  });

  final CredentialStore credentials;
  final String title;
  final String externalSiteLabel;
  final String navigationFallbackMessage;
  final String loadFailedMessage;
  final String loginFailedMessage;
  final String silentLoginFailedMessage;
  final String readScheduleLabel;
  /// 课表/通知的抓取产物（第 7 轮起为提取产物：HTML＋帧级诊断）。
  /// 四态判定与解析在接收方（main）完成：抓到 HTML 不等于成功，
  /// 诊断随产物一起上交，断点不再靠现象反推。
  final void Function(CaptureExtraction extraction, AcademicTerm term)?
  onScheduleHtml;
  final Future<void> Function(String html)? onFunctionHtml;
  final Future<void> Function(CaptureExtraction extraction)? onNoticesHtml;

  /// 「ページ構造を書き出す」调试模式（第 7 轮）：为 true 时
  /// AppBar 显示导出按钮，对当前门户页执行脱敏快照并保存为
  /// 本地 JSON 文件。仅本地调试使用，入口挂在マイページ。
  final bool enableStructureExport;

  /// 导出前要先加载到就绪的目标功能页（第 8 轮）。第 7 轮的
  /// 导出只拍 WebView 当前页：用户在原生课表页点导出，打开的
  /// 门户页停在首页，导出的只是 portlet 外壳（真实快照已证实，
  /// 功能内容在 #main-frame 的 iframe 里、当时还是空白）。
  /// 本轮改为：点导出后先逐个把 [exportTargets] 导航进
  /// main-frame 并等内容就绪，再逐个快照保存，导出的才是功能
  /// 页的真实结构。为空时退回第 7 轮行为（拍当前页）。
  final List<PortalFunction> exportTargets;

  /// 抓取在 WebView 侧失败时上报（target 为 'schedule' / 'notices' /
  /// 'function'，reason 为稳定短代码）。此前每一级失败都只剩页内
  /// 一闪而过的 snackbar，页面关掉后原生侧无从分辨「抓过但失败」
  /// 与「从未抓过」；经此回调把失败留成应用状态（第 6 轮）。
  /// 抓到 HTML 本身不算成功——解析成败由回调接收方（main）判定，
  /// 故成功路径不经此回调。
  final void Function(String target, String reason)? onCaptureFailed;
  final PortalCredentials? initialCredentials;
  final bool closeOnAuthentication;
  final bool backgroundSession;
  final String? initialChildTitle;
  final Future<void> Function()? onAuthenticated;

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
  final VoidCallback? onBackgroundSessionFinished;
  final PortalFunction? initialFunction;

  /// 后台任务调度器的取消令牌（第 9 轮整合设计）。由 main 侧
  /// 调度器在启动本页对应的任务时注入：抓取被高优先级任务
  /// （导出/续期）抢占、或渲染进程退出时，令牌取消，本页随即
  /// 触发在途等待脚本的 abort 钩子、stopLoading 硬件中断并
  /// 结束后台会话，不等满脚本超时。可见页（手动浏览/导出）
  /// 不传，行为与此前一致。
  final WebViewCancellationToken? taskToken;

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
  HeadlessInAppWebView? _headlessWebView;

  /// The shared WebView environment (Windows only; null elsewhere).
  /// Resolved before any WebView is created: the environment must
  /// exist first so every WebView on the page — and every other
  /// feature page — runs in the same browser profile and the portal
  /// session survives from page to page.
  WebViewEnvironment? _webViewEnvironment;
  bool _environmentReady = false;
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

  /// 正在进行中的抓取目标（'schedule' / 'notices' / 'function'，
  /// 第 8 轮）。抓取开始时置位、产物交付或失败上报后清零；
  /// 后台会话若在抓取进行中被结束（预认证超时、主帧加载错误、
  /// headless 启动失败等异常路径），_finishBackgroundSession
  /// 据此补报 capture_session_ended，保证原生侧状态必有终态，
  /// 不再永远停在「读取中」。
  String? _capturePendingTarget;

  /// 本页的抓取是否已落终态（产物交付或失败上报，第 9 轮）。
  /// 第 8 轮的补报只覆盖「抓取已开始」的会话结束；认证没过
  /// （静默登录失败、预认证 30 秒超时）时抓取根本没开始、
  /// _capturePendingTarget 还是 null，会话照样被结束，原生侧
  /// 状态却永远停在「读取中」——本轮在 _finishBackgroundSession
  /// 里对未落终态的抓取型后台会话按其目标补报，堵上这个缺口。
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
  bool _navigationStarted = false;
  bool _backgroundSessionFinished = false;
  bool _externalSite = false;
  String? _lastPageState;
  Uri? _currentUrl;
  Completer<void>? _sectionLoadCompleter;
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

  bool get _isScheduleFunction => widget.initialFunction?.name == '履修登録状況照会';
  bool get _isNoticesFunction => widget.initialFunction?.name == '新着掲示';

  @override
  void initState() {
    super.initState();
    _pendingCredentials = widget.initialCredentials;
    _awaitingManualLogin = widget.initialCredentials != null;
    _submitPendingCredentials = widget.initialCredentials != null;
    if (widget.backgroundSession) {
      _backgroundSessionTimeout = Timer(const Duration(seconds: 30), () {
        if (!_authenticated) unawaited(_finishBackgroundSession());
      });
    }
    // 调度器取消（抢占/渲染进程退出）→ 本页即时收尾（第 9 轮
    // 整合设计）：触发在途等待的 abort 钩子、stopLoading
    // 硬件中断、结束后台会话。回调在取消时同步触发，内部
    // 动作全部 unawaited/尽力而为，不阻塞调度器。
    widget.taskToken?.registerCancelCallback(_onTaskCancelled);
    unawaited(_resolveEnvironment());
  }

  /// 任务令牌被取消时的收尾（第 9 轮）。stopLoading 会销毁
  /// 页内脚本上下文，等待脚本的 abort 钩子要赶在它之前触发
  /// （钩子触发失败也无妨：Dart 侧等待已用 Future.any 与
  /// token 竞速脱身，钩子只是让 JS 侧观察器/定时器及时清理、
  /// 不留残影）。
  void _onTaskCancelled() {
    for (final waitId in _activeWaitIds.toList()) {
      _fireWaitAbort(waitId);
    }
    final controller = _controller;
    if (controller != null) {
      unawaited(
        controller.stopLoading().catchError((_) {}),
      );
    }
    if (widget.backgroundSession) {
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
    if (widget.backgroundSession && !_backgroundSessionFinished) {
      try {
        _headlessWebView = _createHeadlessWebView();
      } on Object {
        // 平台没有 WebView 实现时（插件未注册的宿主等）：
        // HeadlessInAppWebView 构造会抛断言 Error（不是
        // Exception）。后台会话按不可用收尾，不许把页面拖崩；
        // 真机 Windows 上插件在位，不走这条。
        _logDiagnostic('headless WebView unavailable on this platform');
        await _finishBackgroundSession();
        return;
      }
      await _runHeadlessWebView();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.backgroundSession) return const Offstage();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (widget.enableStructureExport)
            IconButton(
              tooltip: 'ページ構造を書き出す',
              onPressed: _exportPageStructure,
              icon: const Icon(Icons.code_outlined),
            ),
          if (_isScheduleFunction && widget.onScheduleHtml != null)
            IconButton(
              tooltip: widget.readScheduleLabel,
              onPressed: _captureScheduleManually,
              icon: const Icon(Icons.download_outlined),
            ),
          if (_lastLoginFailureReason != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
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
            // 以前这里包着 IgnorePointer，可见门户页完全收不到触摸，
            // 登录失败横幅让用户「在门户页确认输入、手动重试」却根本点不动，
            // 是死路。2026-12-15 移除，手动兜底恢复可用。
            child: !_environmentReady
                ? const Center(child: CircularProgressIndicator())
                : InAppWebView(
                    initialUrlRequest: URLRequest(url: WebUri(portalBaseUrl)),
                    webViewEnvironment: _webViewEnvironment,
                    initialSettings: _webViewSettings,
                    onWebViewCreated: _onWebViewCreated,
                    shouldOverrideUrlLoading: _shouldOverrideUrlLoading,
                    onCreateWindow: _onCreateWindow,
                    onLoadStart: _onLoadStart,
                    onLoadStop: _onLoadStop,
                    onReceivedError: _onReceivedError,
                  ),
          ),
        ],
      ),
    );
  }

  InAppWebViewSettings get _webViewSettings => InAppWebViewSettings(
    javaScriptEnabled: true,
    useShouldOverrideUrlLoading: true,
    supportMultipleWindows: true,
  );

  HeadlessInAppWebView _createHeadlessWebView() => HeadlessInAppWebView(
    initialUrlRequest: URLRequest(url: WebUri(portalBaseUrl)),
    webViewEnvironment: _webViewEnvironment,
    // 非零逻辑视口（第 5 轮起）：0x0 的 headless 视图会被
    // Chromium 节流定时器、门户脚本也可能跳过渲染，后台抓取
    // 与静默登录都跑在这个视图里，尺寸不能省。
    initialSize: const Size(1280, 800),
    initialSettings: _webViewSettings,
    onWebViewCreated: _onWebViewCreated,
    shouldOverrideUrlLoading: _shouldOverrideUrlLoading,
    onCreateWindow: _onCreateWindow,
    onLoadStart: _onLoadStart,
    onLoadStop: _onLoadStop,
    onReceivedError: _onReceivedError,
    onRenderProcessGone: _onRenderProcessGone,
  );

  /// WebView2 渲染进程退出（第 9 轮）：进程一死，这个视图上的
  /// 在途脚本调用只能等各自的 Dart 侧超时（10–17 秒）才收尾，
  /// 视图本身也不会自愈。后台会话直接按异常结束处理（在途
  /// 抓取经 _finishBackgroundSession 补报终态），下一次读取
  /// 会新建视图，等于快速失败加重建；可见页只留日志，页面
  /// 还在用户手里，由用户返回重进。
  Future<void> _onRenderProcessGone(
    InAppWebViewController controller,
    RenderProcessGoneDetail detail,
  ) async {
    _logDiagnostic(
      'render process gone didCrash=${detail.didCrash}',
      url: _currentUrl,
    );
    // 令牌以 renderProcessGone 取消（第 9 轮）：_onTaskCancelled
    // 随即收尾后台会话，调度器侧的任务以取消异常快速失败，
    // 不等满脚本超时；main 侧靠 cancelReason 区分「进程退出」
    // 与「被抢占」（前者照常落失败终态，后者不记失败）。
    widget.taskToken?.cancel(reason: CancelReason.renderProcessGone);
    if (widget.backgroundSession) {
      await _finishBackgroundSession();
    }
  }

  Future<void> _runHeadlessWebView() async {
    try {
      await _headlessWebView?.run();
    } on Exception {
      _logDiagnostic('headless WebView failed to start');
      await _finishBackgroundSession();
    }
  }

  Future<void> _finishBackgroundSession() async {
    if (_backgroundSessionFinished) return;
    _backgroundSessionFinished = true;
    _backgroundSessionTimeout?.cancel();
    // 抓取进行中会话被异常结束（第 8 轮）：补报失败，让原生侧
    // 状态落到终态。正常完成路径在交付产物/上报失败时已清零
    // _capturePendingTarget，不会走到这里重复上报。
    var pendingTarget = _capturePendingTarget;
    if (pendingTarget == null && widget.backgroundSession && !_captureSettled) {
      // 抓取还没开始会话就结束了（第 9 轮补的缺口）：认证没过
      // （静默登录失败、预认证超时、渲染进程退出、平台无
      // WebView）时 _openInitialFunction 根本没跑到，
      // _capturePendingTarget 一直是 null，第 8 轮的补报覆盖
      // 不到——原生侧状态会永远停在「读取中」，且按目标各自
      // 判的防重复会把之后的读取全部挡掉。本页若是抓取型
      // 后台会话（课表/通知且回调在位），按其目标补报。
      if (_isScheduleFunction && widget.onScheduleHtml != null) {
        pendingTarget = 'schedule';
      } else if (_isNoticesFunction && widget.onNoticesHtml != null) {
        pendingTarget = 'notices';
      }
    }
    if (pendingTarget != null) {
      _capturePendingTarget = null;
      _logDiagnostic(
        'background session ended mid-capture target=$pendingTarget',
      );
      widget.onCaptureFailed?.call(pendingTarget, 'capture_session_ended');
    }
    final webView = _headlessWebView;
    _headlessWebView = null;
    if (webView != null) await webView.dispose();
    widget.onBackgroundSessionFinished?.call();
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
    if (uri.scheme == 'https' || uri.scheme == 'http') {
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
    _sectionLoadCompleter?.complete();
    _sectionLoadCompleter = null;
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

  void _onReceivedError(
    InAppWebViewController controller,
    WebResourceRequest request,
    WebResourceError error,
  ) {
    _logDiagnostic('load error', url: request.url);
    if (request.isForMainFrame == true) {
      if (widget.backgroundSession) {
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
        if (widget.closeOnAuthentication && mounted) {
          if (widget.backgroundSession) {
            await _finishBackgroundSession();
          } else {
            Navigator.of(context).pop();
          }
          return null;
        }
        if (widget.initialFunction != null && !_navigationStarted) {
          _navigationStarted = true;
          await _openInitialFunction();
        }
      case PortalPageState.authenticating:
        return null;
      case PortalPageState.login:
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
          // banner should be shown: hand the user back to the app login page.
          if (!widget.backgroundSession) {
            widget.onSessionExpired?.call();
            if (mounted) {
              Navigator.of(context).pop();
            }
          }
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

  Future<void> _openInitialFunction() async {
    final function = widget.initialFunction;
    if (function == null) return;
    PortalNavigationOutcome? outcome;
    var navigationTimedOut = false;
    try {
      outcome = await PortalDeepLinker().open(function, this);
      _logDiagnostic('deep-link result ${outcome.name}', url: _currentUrl);
    } on TimeoutException {
      navigationTimedOut = true;
      _logDiagnostic('deep-link timeout', url: _currentUrl);
    }
    if (outcome == PortalNavigationOutcome.arrived &&
        widget.initialChildTitle != null) {
      final title = widget.initialChildTitle!;
      final clicked = await clickChild(title);
      final arrived = clicked && await waitForTitle(title);
      _logDiagnostic(
        'child navigation clicked=$clicked arrived=$arrived',
        url: _currentUrl,
      );
      if (!arrived && mounted) {
        _showMessage(
          widget.navigationFallbackMessage.replaceFirst('{function}', title),
        );
      }
    }
    // 课表・通知的抓取不再以深链「到达」为前置条件（第 6 轮）：
    // 标题校验是精确字符串匹配，真实页面标题多一个后缀就会误判
    // 未到达，而数据可能已经在屏。课表/通知解析器对页面结构有
    // 严格校验，抓错页只会响亮地解析失败、不会填错数据，故先试
    // 抓取、以解析结果为准；导航没到达又抓失败时，把导航结果
    // 拼进失败原因（navigation_not_arrived / navigation_timeout），
    // 下一轮真机看原生页小字即可分辨断点。
    // 只读功能内容不同：通用解析器对栏目页也能「解析成功」，
    // 抓错页会填错内容，故维持到达后才抓。
    final isScheduleCapture =
        _isScheduleFunction && widget.onScheduleHtml != null;
    final isNoticesCapture = _isNoticesFunction && widget.onNoticesHtml != null;
    if (isScheduleCapture || isNoticesCapture) {
      _lastCaptureFailureReason = null;
      _capturePendingTarget = isScheduleCapture ? 'schedule' : 'notices';
      final captured = isScheduleCapture
          ? await _captureSchedule()
          : await _captureNotices();
      if (!captured) {
        var reason = _lastCaptureFailureReason ?? 'capture_failed';
        if (navigationTimedOut) {
          reason = 'navigation_timeout+$reason';
        } else if (outcome != PortalNavigationOutcome.arrived) {
          reason = 'navigation_not_arrived+$reason';
        }
        _reportCaptureFailure(
          isScheduleCapture ? 'schedule' : 'notices',
          reason,
        );
        if (mounted) {
          _showMessage(
            widget.navigationFallbackMessage.replaceFirst(
              '{function}',
              function.childTarget,
            ),
          );
        }
        // 后台抓取失败即结束会话（第 8 轮）：失败已上报、状态
        // 已落终态，会话留着只会占住覆盖层条目。可见页维持
        // 第 6 轮行为（留在页内让用户看消息/手动重试）。
        if (widget.backgroundSession) {
          await _finishBackgroundSession();
        }
      }
      return;
    }
    if (outcome == PortalNavigationOutcome.arrived &&
        function.isReadOnly &&
        widget.onFunctionHtml != null) {
      _lastCaptureFailureReason = null;
      _capturePendingTarget = 'function';
      final captured = await _captureFunctionContent();
      if (!captured) {
        _reportCaptureFailure(
          'function',
          _lastCaptureFailureReason ?? 'capture_failed',
        );
        if (widget.backgroundSession) {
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
    // 失败已上报 = 抓取落终态，清掉进行中标记，避免后台会话
    // 结束时重复补报（第 8 轮）。
    _captureSettled = true;
    if (_capturePendingTarget == target) _capturePendingTarget = null;
    _logDiagnostic('capture failed target=$target reason=$reason',
        url: _currentUrl);
    widget.onCaptureFailed?.call(target, reason);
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

  /// 抓取完成后的收尾（第 8 轮）：后台抓取结束后台会话，
  /// 可见页维持产物交付后自关。抓取自本轮起与可见浏览隔离
  /// （读取按钮走后台会话，见 main 侧 _startScheduleRead），
  /// 用户切换原生页、打开或关闭可见门户页都碰不到抓取——
  /// 第 7 轮抓取寄生在可见页路由上、页面一关就被落成
  /// interrupted 的路径已不存在。
  Future<void> _closeCapturePage() async {
    if (widget.backgroundSession) {
      await _finishBackgroundSession();
    } else if (mounted) {
      Navigator.of(context).pop();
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
    final token = widget.taskToken;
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
          token.onCancelled.then<CallAsyncJavaScriptResult?>(
            (_) => null,
          ),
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

  /// 抓到提取产物并交给上层回调返回 true；失败返回 false 且
  /// _lastCaptureFailureReason 已写入原因（由调用方上报）。
  /// 注意抓到产物不等于成功：四态判定与解析成败由上层回调判定。
  Future<bool> _captureSchedule() async {
    final term = academicTermForDate(DateTime.now());
    // 先等功能页真正加载进 main-frame 的 iframe 再动学期与
    // 提取（第 8 轮）：学期控件与课表都在 iframe 文档里，
    // iframe 还是空白时先跑只会扑空。
    _lastMainFrameReadiness = await _waitForMainFrameContent(
      target: 'schedule',
      mode: 'load',
    );
    // 切换学期之前先打基线（第 9 轮整合衔接点①）：顺序固定
    // 为 打基线 → 触发切换 → 轮询观察。基线注入失败时 reload
    // 等待退回自打基线（等待启动瞬间打），语义稍弱但不阻塞。
    final baselineId = await _prepareReloadBaseline();
    final didSwitch = await _selectCurrentTerm(term);
    if (didSwitch == null) {
      // controller 已消失（页面被销毁）才进这里，属真失败。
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
    }
    final extraction = await _runExtraction(target: 'schedule');
    if (extraction == null) return false;
    widget.onScheduleHtml?.call(_withMainFrameReadiness(extraction), term);
    _capturePendingTarget = null;
    _captureSettled = true;
    await _closeCapturePage();
    return true;
  }

  Future<bool> _captureNotices() async {
    _lastMainFrameReadiness = await _waitForMainFrameContent(
      target: 'notices',
      mode: 'load',
    );
    final extraction = await _runExtraction(target: 'notices');
    if (extraction == null) return false;
    await widget.onNoticesHtml?.call(_withMainFrameReadiness(extraction));
    _capturePendingTarget = null;
    _captureSettled = true;
    await _closeCapturePage();
    return true;
  }

  Future<bool> _captureFunctionContent() async {
    final extraction = await _runExtraction(target: 'function');
    if (extraction == null) return false;
    await widget.onFunctionHtml?.call(extraction.html);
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
  /// 只有这两个功能页有原生抓取与结构核对需求，其余返回 null
  /// （导出时只导航不等待）。
  String? _captureTargetForFunction(PortalFunction function) {
    if (function.name == '履修登録状況照会') return 'schedule';
    if (function.name == '新着掲示') return 'notices';
    return null;
  }

  /// 「ページ構造を書き出す」：保存脱敏快照为本地 JSON 并把
  /// 路径告知用户（同时可整段复制）。仅调试模式
  /// （enableStructureExport）下可达。
  ///
  /// 第 8 轮改法：exportTargets 非空时，先逐个把目标功能页按
  /// 抓取同路导航进 main-frame 并等内容就绪，再逐个快照保存
  /// （文件名带目标后缀）。第 7 轮只拍当前页，用户从原生页进来
  /// 时门户页停在首页，导出的只有 portlet 外壳加一个空白
  /// iframe——2026-12-16 真机就是这样导错了一次。就绪等不到
  /// 也照常快照：空白 iframe 本身就是诊断证据，不静默丢弃。
  Future<void> _exportPageStructure() async {
    final controller = _controller;
    if (controller == null) {
      _showMessage('ページ構造を保存できませんでした');
      return;
    }
    try {
      const exporter = DomSnapshotExporter();
      final saved = <({String label, File file, DomSnapshot snapshot})>[];
      if (widget.exportTargets.isEmpty) {
        final snapshot = await _snapshotCurrentPage();
        final file = await exporter.save(snapshot);
        saved.add((label: '', file: file, snapshot: snapshot));
      } else {
        for (final function in widget.exportTargets) {
          try {
            await PortalDeepLinker().open(function, this);
          } on Exception {
            // 导航失败不中止导出：就绪等待与快照会把当时的
            // 页面状态原样记录下来。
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
          final file = await exporter.save(
            snapshot,
            label: target ?? 'page',
          );
          saved.add((label: function.name, file: file, snapshot: snapshot));
          _logDiagnostic(
            'structure snapshot saved function=${function.name} '
            'frames=${snapshot.frameCount}',
            url: _currentUrl,
          );
        }
      }
      if (!mounted) return;
      final summary = saved
          .map(
            (entry) =>
                '${entry.label.isEmpty ? '' : '${entry.label}\n'}'
                '保存しました\n${entry.file.path}\n'
                'フレーム数：${entry.snapshot.frameCount}',
          )
          .join('\n\n');
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('ページ構造を書き出す'),
          content: Text(summary),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(
                  ClipboardData(
                    text: saved
                        .map((entry) => entry.snapshot.toExportJsonString())
                        .join('\n'),
                  ),
                );
                Navigator.of(dialogContext).pop();
                _showMessage('ページ構造をコピーしました');
              },
              child: const Text('コピー'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('閉じる'),
            ),
          ],
        ),
      );
    } on Exception {
      _logDiagnostic('structure snapshot failed', url: _currentUrl);
      _showMessage('ページ構造を保存できませんでした');
    }
  }

  Future<bool?> _selectCurrentTerm(AcademicTerm term) async {
    final controller = _controller;
    if (controller == null) {
      _showMessage(widget.loadFailedMessage);
      return null;
    }
    final CallAsyncJavaScriptResult? result;
    try {
      result = await controller.callAsyncJavaScript(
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
      arguments: {'target': term == AcademicTerm.first ? 'first' : 'second'},
      // Dart 侧 10 秒兜底（第 8 轮）：页面导航销毁脚本上下文时
      // Future 可能永不完成，按脚本失败处理（下方口径不变）。
      ).timeout(const Duration(seconds: 10));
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
    // （页面销毁）才返回 null 中止。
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
    try {
      await controller.loadUrl(
        urlRequest: URLRequest(url: WebUri(portalSectionUrl(tabId))),
      );
      await completer.future.timeout(const Duration(seconds: 20));
    } finally {
      if (identical(_sectionLoadCompleter, completer)) {
        _sectionLoadCompleter = null;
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
    if (widget.backgroundSession) {
      _logDiagnostic('background message: $message', url: _currentUrl);
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _releaseLoginLock();
    _backgroundSessionTimeout?.cancel();
    _backgroundSessionFinished = true;
    final headlessWebView = _headlessWebView;
    _headlessWebView = null;
    if (headlessWebView != null) {
      unawaited(headlessWebView.dispose());
    }
    _controller?.removeJavaScriptHandler(
      handlerName: 'portalCredentialsSubmitted',
    );
    _controller?.removeJavaScriptHandler(handlerName: 'portalPageState');
    _urlChanges.close();
    super.dispose();
  }
}
