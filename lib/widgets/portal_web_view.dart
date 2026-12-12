import 'dart:async';
import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../models/portal_nav.dart';
import '../services/portal_auth.dart';
import '../services/portal_navigation.dart';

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
  final ValueChanged<String>? onScheduleHtml;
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
  PortalCredentials? _pendingCredentials;
  bool _awaitingManualLogin = false;
  bool _silentLoginInProgress = false;
  bool _navigationStarted = false;
  bool _externalSite = false;
  String? _lastPageState;
  Uri? _currentUrl;
  Completer<void>? _sectionLoadCompleter;
  final _urlChanges = StreamController<Uri?>.broadcast();

  static const _pageObserver = r'''
    (() => {
      if (window.__melosPortalObserver) return;
      window.__melosPortalObserver = true;
      let previous = '';
      const report = () => {
        const text = document.body?.innerText ?? '';
        const hasLoginForm = Array.from(document.forms).some((form) =>
          form.querySelector('input[name="userName"]') &&
          form.querySelector('input[name="password"]'));
        const indicators = {
          login: hasLoginForm,
          authenticating: text.includes('now login...'),
          activeSession: text.includes('残り約30分') || text.includes('ログアウト')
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.title),
      actions: [
        if (_isScheduleFunction && widget.onScheduleHtml != null)
          IconButton(
            tooltip: widget.readScheduleLabel,
            onPressed: _captureSchedule,
            icon: const Icon(Icons.download_outlined),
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
          child: InAppWebView(
            initialUrlRequest: URLRequest(url: WebUri(portalBaseUrl)),
            initialSettings: InAppWebViewSettings(
              javaScriptEnabled: true,
              useShouldOverrideUrlLoading: true,
              supportMultipleWindows: true,
            ),
            onWebViewCreated: (controller) {
              _controller = controller;
              controller.addJavaScriptHandler(
                handlerName: 'portalCredentialsSubmitted',
                callback: _captureCredentials,
              );
              controller.addJavaScriptHandler(
                handlerName: 'portalPageState',
                callback: _onPageState,
              );
            },
            shouldOverrideUrlLoading: (controller, action) async {
              final uri = action.request.url;
              if (uri == null || _isPortalUrl(uri)) {
                return NavigationActionPolicy.ALLOW;
              }
              if (uri.scheme == 'https' || uri.scheme == 'http') {
                return NavigationActionPolicy.ALLOW;
              }
              return NavigationActionPolicy.CANCEL;
            },
            onCreateWindow: (controller, action) async {
              final url = action.request.url;
              if (url == null ||
                  (url.scheme != 'https' && url.scheme != 'http')) {
                return false;
              }
              await controller.loadUrl(urlRequest: action.request);
              return true;
            },
            onLoadStart: (controller, url) {
              _currentUrl = url;
              _urlChanges.add(url);
              if (url != null) {
                final external = !_isPortalUrl(url);
                if (external != _externalSite && mounted) {
                  setState(() => _externalSite = external);
                }
              }
            },
            onLoadStop: (controller, url) async {
              if (url != null && _isPortalUrl(url)) {
                _sectionLoadCompleter?.complete();
                _sectionLoadCompleter = null;
                _lastPageState = null;
                await controller.evaluateJavascript(
                  source: _pageObserver.replaceFirst(
                    '__BRIDGE_TOKEN__',
                    _bridgeToken,
                  ),
                );
                await controller.evaluateJavascript(
                  source: _credentialListener.replaceFirst(
                    '__BRIDGE_TOKEN__',
                    _bridgeToken,
                  ),
                );
              }
            },
            onReceivedError: (controller, request, error) {
              if (request.isForMainFrame == true) {
                _showMessage(widget.loadFailedMessage);
              }
            },
          ),
        ),
      ],
    ),
  );

  Future<dynamic> _captureCredentials(List<dynamic> arguments) async {
    final url = await _controller?.getUrl();
    if (arguments.length < 3 ||
        arguments[0] != _bridgeToken ||
        url == null ||
        !_isPortalUrl(url)) {
      return false;
    }
    final username = arguments[1];
    final password = arguments[2];
    if (username is! String ||
        password is! String ||
        username.isEmpty ||
        password.isEmpty) {
      return false;
    }
    _pendingCredentials = PortalCredentials(
      username: username,
      password: password,
    );
    _awaitingManualLogin = true;
    return true;
  }

  Future<dynamic> _onPageState(List<dynamic> arguments) async {
    final url = await _controller?.getUrl();
    if (arguments.length < 2 ||
        arguments[0] != _bridgeToken ||
        arguments[1] is! Map ||
        url == null ||
        !_isPortalUrl(url) ||
        !mounted) {
      return null;
    }
    final value = arguments[1] as Map;
    final state = portalPageStateFromIndicators(
      hasLoginForm: value['login'] == true,
      isAuthenticating: value['authenticating'] == true,
      hasActiveSession: value['activeSession'] == true,
    );
    if (state.name == _lastPageState) return null;
    _lastPageState = state.name;
    switch (state) {
      case PortalPageState.authenticated:
        _loginGuard.authenticated();
        _silentLoginInProgress = false;
        final pending = _pendingCredentials;
        _pendingCredentials = null;
        _awaitingManualLogin = false;
        if (pending != null) await widget.credentials.write(pending);
        if (widget.initialFunction != null && !_navigationStarted) {
          _navigationStarted = true;
          await _openInitialFunction();
        }
      case PortalPageState.authenticating:
        return null;
      case PortalPageState.login:
        if (_awaitingManualLogin) {
          _awaitingManualLogin = false;
          _pendingCredentials = null;
          _showMessage(widget.loginFailedMessage);
          return null;
        }
        if (_silentLoginInProgress) {
          _silentLoginInProgress = false;
          await _controller?.evaluateJavascript(
            source: 'window.__melosSilentLogin = false;',
          );
          _showMessage(widget.silentLoginFailedMessage);
          return null;
        }
        await _trySilentLogin();
      case PortalPageState.unknown:
        return null;
    }
    return null;
  }

  Future<void> _trySilentLogin() async {
    final credentials = await _loginGuard.beginAttempt();
    if (credentials == null) return;
    final controller = _controller;
    if (controller == null) return;
    _silentLoginInProgress = true;
    final result = await controller.callAsyncJavaScript(
      functionBody: '''
        const form = Array.from(document.forms).find((candidate) =>
          candidate.querySelector('input[name="userName"]') &&
          candidate.querySelector('input[name="password"]'));
        if (!form) return false;
        window.__melosSilentLogin = true;
        form.querySelector('input[name="userName"]').value = username;
        form.querySelector('input[name="password"]').value = password;
        form.requestSubmit();
        return true;
      ''',
      arguments: {
        'username': credentials.username,
        'password': credentials.password,
      },
    );
    if (result?.value == false && mounted) {
      _silentLoginInProgress = false;
      await controller.evaluateJavascript(
        source: 'window.__melosSilentLogin = false;',
      );
      _showMessage(widget.silentLoginFailedMessage);
    }
  }

  Future<void> _openInitialFunction() async {
    final function = widget.initialFunction;
    if (function == null) return;
    try {
      final outcome = await PortalDeepLinker().open(function, this);
      if (outcome == PortalNavigationOutcome.arrived &&
          _isScheduleFunction &&
          widget.onScheduleHtml != null) {
        await _captureSchedule();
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
    final controller = _controller;
    final url = await controller?.getUrl();
    if (controller == null || url == null || !_isPortalUrl(url)) {
      _showMessage(widget.loadFailedMessage);
      return;
    }

    final result = await controller.callAsyncJavaScript(
      functionBody: '''
        const documents = [
          document,
          ...Array.from(document.querySelectorAll('iframe'))
            .map((frame) => frame.contentDocument)
            .filter((frameDocument) => frameDocument !== null)
        ];
        return documents
          .map((frameDocument) => frameDocument.documentElement?.outerHTML ?? '')
          .join('\\n');
      ''',
    );
    final html = result?.value;
    if (html is! String || html.isEmpty) {
      _showMessage(widget.loadFailedMessage);
      return;
    }
    widget.onScheduleHtml?.call(html);
    if (mounted) Navigator.of(context).pop();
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
    if (current != null && !_isPortalUrl(current)) return true;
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
          .firstWhere((url) => url != null && !_isPortalUrl(url))
          .timeout(const Duration(seconds: 10));
      return destination != null;
    } on TimeoutException {
      return false;
    }
  }

  bool _isPortalUrl(Uri url) =>
      url.scheme == 'https' &&
      url.host == 'melos-s.nagoya-ku.ac.jp' &&
      url.path.endsWith('/campusportal.do');

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _controller?.removeJavaScriptHandler(
      handlerName: 'portalCredentialsSubmitted',
    );
    _controller?.removeJavaScriptHandler(handlerName: 'portalPageState');
    _urlChanges.close();
    super.dispose();
  }
}
