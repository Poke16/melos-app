import 'dart:async';
import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../models/portal_nav.dart';
import '../models/week_grid.dart';
import '../services/portal_auth.dart';
import '../services/portal_navigation.dart';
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
    this.initialCredentials,
    this.closeOnAuthentication = false,
    this.backgroundSession = false,
    this.initialChildTitle,
    this.onAuthenticated,
    this.rememberPassword = true,
    this.onCredentialsAuthenticated,
    this.onSessionExpired,
    this.onBackgroundSessionFinished,
    this.initialFunction,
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
  final void Function(String html, AcademicTerm term)? onScheduleHtml;
  final Future<void> Function(String html)? onFunctionHtml;
  final Future<void> Function(String html)? onNoticesHtml;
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
    unawaited(_resolveEnvironment());
  }

  Future<void> _resolveEnvironment() async {
    final environment = await sharedPortalWebViewEnvironment();
    if (!mounted) return;
    setState(() {
      _webViewEnvironment = environment;
      _environmentReady = true;
    });
    if (widget.backgroundSession && !_backgroundSessionFinished) {
      _headlessWebView = _createHeadlessWebView();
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
          if (_isScheduleFunction && widget.onScheduleHtml != null)
            IconButton(
              tooltip: widget.readScheduleLabel,
              onPressed: _captureSchedule,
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
    initialSize: const Size(1280, 800),
    initialSettings: _webViewSettings,
    onWebViewCreated: _onWebViewCreated,
    shouldOverrideUrlLoading: _shouldOverrideUrlLoading,
    onCreateWindow: _onCreateWindow,
    onLoadStart: _onLoadStart,
    onLoadStop: _onLoadStop,
    onReceivedError: _onReceivedError,
  );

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
    try {
      final outcome = await PortalDeepLinker().open(function, this);
      _logDiagnostic('deep-link result ${outcome.name}', url: _currentUrl);
      if (outcome == PortalNavigationOutcome.arrived) {
        if (widget.initialChildTitle != null) {
          final title = widget.initialChildTitle!;
          final clicked = await clickChild(title);
          final arrived = clicked && await waitForTitle(title);
          _logDiagnostic(
            'child navigation clicked=$clicked arrived=$arrived',
            url: _currentUrl,
          );
          if (!arrived && mounted) {
            _showMessage(
              widget.navigationFallbackMessage.replaceFirst(
                '{function}',
                title,
              ),
            );
          }
        }
        if (_isScheduleFunction && widget.onScheduleHtml != null) {
          await _captureSchedule();
        } else if (_isNoticesFunction && widget.onNoticesHtml != null) {
          await _captureNotices();
        } else if (function.isReadOnly && widget.onFunctionHtml != null) {
          await _captureFunctionContent();
        }
      }
      if (outcome == PortalNavigationOutcome.sectionFallback && mounted) {
        _showMessage(
          widget.navigationFallbackMessage.replaceFirst(
            '{function}',
            function.childTarget,
          ),
        );
      }
    } on TimeoutException {
      if (mounted) {
        _showMessage(
          widget.navigationFallbackMessage.replaceFirst(
            '{function}',
            function.childTarget,
          ),
        );
      }
    }
  }

  Future<void> _captureSchedule() async {
    final term = academicTermForDate(DateTime.now());
    final didSwitch = await _selectCurrentTerm(term);
    if (didSwitch == null) return;
    final html = await _capturePageHtml(
      targetTable: 'schedule',
      expectedTerm: term == AcademicTerm.first ? 'first' : 'second',
      requireRefresh: didSwitch,
    );
    if (html == null) return;
    widget.onScheduleHtml?.call(html, term);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _captureNotices() async {
    final html = await _capturePageHtml(targetTable: 'notices');
    if (html == null) return;
    await widget.onNoticesHtml?.call(html);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _captureFunctionContent() async {
    final html = await _capturePageHtml();
    if (html == null) return;
    await widget.onFunctionHtml?.call(html);
    if (mounted) Navigator.of(context).pop();
  }

  Future<bool?> _selectCurrentTerm(AcademicTerm term) async {
    final controller = _controller;
    if (controller == null) {
      _showMessage(widget.loadFailedMessage);
      return null;
    }
    final result = await controller.callAsyncJavaScript(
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
            const text = [
              element.innerText || '',
              element.value || '',
              ...labels,
              element.parentElement?.innerText || ''
            ].join(' ');
            const term = termFromText(text);
            if (term) return term;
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

        window.__melosScheduleDocsBefore = frameDocs;
        window.__melosScheduleRefreshMutation = false;
        window.__melosScheduleRefreshObservers?.forEach(
          (observer) => observer.disconnect()
        );
        window.__melosScheduleRefreshObservers = [];
        for (const doc of frameDocs) {
          const table = Array.from(doc.querySelectorAll('table')).find((item) =>
            Array.from(item.rows).some((row) => {
              const labels = Array.from(row.cells).map((cell) =>
                normalize(cell.innerText || '')
              );
              return ['月', '火', '水', '木', '金', '土'].every((day) =>
                labels.some((label) => label.startsWith(day))
              );
            })
          );
          const observed = table?.parentElement || doc.body;
          if (!observed) continue;
          const observer = new MutationObserver(() => {
            window.__melosScheduleRefreshMutation = true;
          });
          observer.observe(observed, {
            childList: true,
            subtree: true,
            characterData: true,
            attributes: true
          });
          window.__melosScheduleRefreshObservers.push(observer);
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
        } else {
          control.click();
        }
        return {ok: true, clicked: true};
      ''',
      arguments: {'target': term == AcademicTerm.first ? 'first' : 'second'},
    );
    if (result?.error != null || result?.value is! Map) {
      _logDiagnostic('term selection script failed', url: _currentUrl);
      _showMessage(widget.loadFailedMessage);
      return null;
    }
    final value = result!.value as Map;
    if (value['ok'] != true) {
      _logDiagnostic('term selection failed', url: _currentUrl);
      _showMessage(widget.loadFailedMessage);
      return null;
    }
    _logDiagnostic(
      'term selection clicked=${value['clicked'] == true}',
      url: _currentUrl,
    );
    return value['clicked'] == true;
  }

  Future<String?> _waitForTargetTable(
    String target, {
    String? expectedTerm,
    required bool requireRefresh,
    required Uri url,
  }) async {
    final controller = _controller;
    if (controller == null) return null;
    var probeFailed = false;
    for (var attempt = 0; attempt < 80; attempt++) {
      final result = await controller.callAsyncJavaScript(
        functionBody: r'''
          const normalize = (value) =>
            String(value || '').replace(/\s+/g, '').replace(/　/g, '');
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
              const text = [
                element.innerText || '',
                element.value || '',
                ...labels,
                element.parentElement?.innerText || ''
              ].join(' ');
              const term = termFromText(text);
              if (term) return term;
            }
            return null;
          };
          const scheduleTable = (doc) =>
            Array.from(doc.querySelectorAll('table')).find((table) => {
              const rows = Array.from(table.rows);
              const hasWeekdays = rows.some((row) => {
                const labels = Array.from(row.cells).map((cell) =>
                  normalize(cell.innerText || '')
                );
                return ['月', '火', '水', '木', '金', '土'].every((day) =>
                  labels.some((label) => label.startsWith(day))
                );
              });
              const hasPeriods = rows.some((row) =>
                Array.from(row.querySelectorAll('th')).some((cell) =>
                  /^第?[1-5]時?限/.test(normalize(cell.innerText || ''))
                )
              );
              return hasWeekdays && hasPeriods;
            });
          const noticeTable = (doc) =>
            Array.from(doc.querySelectorAll('table')).find((table) => {
              const row = table.rows[0];
              if (!row) return false;
              const headers = Array.from(row.cells).map((cell) =>
                normalize(cell.innerText || '')
              );
              const hasDate = headers.some((header) =>
                ['日付', '掲載日', '公開日', '掲示日', '投稿日']
                  .some((label) => header.includes(label))
              );
              const hasTitle = headers.some((header) =>
                ['タイトル', '件名', '表題', '標題']
                  .some((label) => header.includes(label))
              );
              const hasDateTitleRow = Array.from(table.rows).slice(1).some(
                (dataRow) => dataRow.cells.length >= 2 &&
                  /^\d{4}[/-]\d{1,2}[/-]\d{1,2}/.test(
                    normalize(dataRow.cells[0].innerText || '')
                  ) &&
                  normalize(dataRow.cells[1].innerText || '').length > 0
              );
              return (hasDate && hasTitle) || hasDateTitleRow;
            });
          const wantedTable = (doc) =>
            target === 'schedule' ? scheduleTable(doc) : noticeTable(doc);
          const targetFrame = frameDocs.find((doc) => wantedTable(doc));
          const currentTerm = docs.map(selectedTerm).find((value) => value) || null;
          const beforeDocs = window.__melosScheduleDocsBefore;
          const refreshed = window.__melosScheduleRefreshMutation === true ||
            (Array.isArray(beforeDocs) &&
              frameDocs.some((doc) => !beforeDocs.includes(doc)));
          const ready = targetFrame !== undefined &&
            (!expectedTerm || currentTerm === expectedTerm) &&
            (!requireRefresh || refreshed);
          const tableCount = docs.reduce((count, doc) =>
            count + doc.querySelectorAll('table').length, 0);
          if (ready && targetFrame) {
            window.__melosScheduleRefreshObservers?.forEach(
              (observer) => observer.disconnect()
            );
            window.__melosScheduleDocsBefore = null;
            return {
              ready: true,
              html: [
                document.documentElement?.outerHTML || '',
                targetFrame.documentElement?.outerHTML || ''
              ].join('\n'),
              frameCount: frames.length,
              tableCount
            };
          }
          return {ready: false, frameCount: frames.length, tableCount};
        ''',
        arguments: {
          'target': target,
          'expectedTerm': expectedTerm,
          'requireRefresh': requireRefresh,
        },
      );
      final value = result?.value;
      if (result?.error != null || value is! Map) {
        probeFailed = true;
      } else if (value['ready'] == true && value['html'] is String) {
        _logDiagnostic(
          'captured target=$target frames=${value['frameCount']} '
          'tables=${value['tableCount']}',
          url: url,
        );
        return value['html'] as String;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    _logDiagnostic(
      'target table timeout target=$target${probeFailed ? ' probe-error' : ''}',
      url: url,
    );
    _showMessage(widget.loadFailedMessage);
    return null;
  }

  Future<String?> _capturePageHtml({
    String? targetTable,
    String? expectedTerm,
    bool requireRefresh = false,
  }) async {
    final controller = _controller;
    final url = await controller?.getUrl();
    if (controller == null || url == null || !isPortalUrl(url)) {
      _showMessage(widget.loadFailedMessage);
      return null;
    }
    if (targetTable != null) {
      return _waitForTargetTable(
        targetTable,
        expectedTerm: expectedTerm,
        requireRefresh: requireRefresh,
        url: url,
      );
    }

    final result = await controller.callAsyncJavaScript(
      functionBody: '''
        const frames = Array.from(document.querySelectorAll('iframe'));
        const documents = [
          document,
          ...frames
            .map((frame) => frame.contentDocument)
            .filter((frameDocument) => frameDocument !== null)
        ];
        const html = documents
          .map((frameDocument) => frameDocument.documentElement?.outerHTML ?? '')
          .join('\\n');
        const tableCount = documents.reduce((count, frameDocument) =>
          count + frameDocument.querySelectorAll('table').length, 0);
        return {html, frameCount: frames.length, tableCount};
      ''',
    );
    final value = result?.value;
    if (value is! Map) {
      _showMessage(widget.loadFailedMessage);
      return null;
    }
    final html = value['html'];
    _logDiagnostic(
      'captured frames=${value['frameCount']} tables=${value['tableCount']}',
      url: url,
    );
    if (html is! String || html.isEmpty) {
      _showMessage(widget.loadFailedMessage);
      return null;
    }
    return html;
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
