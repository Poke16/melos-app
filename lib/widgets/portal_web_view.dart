import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../models/portal_nav.dart';
import '../services/portal_auth.dart';

class PortalWebViewPage extends StatefulWidget {
  const PortalWebViewPage({
    required this.credentials,
    required this.title,
    required this.loadFailedMessage,
    required this.loginFailedMessage,
    required this.silentLoginFailedMessage,
    super.key,
  });

  final CredentialStore credentials;
  final String title;
  final String loadFailedMessage;
  final String loginFailedMessage;
  final String silentLoginFailedMessage;

  @override
  State<PortalWebViewPage> createState() => _PortalWebViewPageState();
}

class _PortalWebViewPageState extends State<PortalWebViewPage> {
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
  String? _lastPageState;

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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(portalBaseUrl)),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        useShouldOverrideUrlLoading: true,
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
      onLoadStop: (controller, url) async {
        if (url != null && _isPortalUrl(url)) {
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
    super.dispose();
  }
}
