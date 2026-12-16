import 'dart:async';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../models/portal_nav.dart';
import 'portal_web_view_environment.dart';

/// A running web view whose only job is to exist.
///
/// The portal session keeper holds one of these alive so the shared
/// WebView2 browser process — and with it the in-memory session
/// cookies — survives from login to the last feature page.
abstract interface class SessionWarmView {
  Future<void> run();
  Future<void> dispose();
}

class _HeadlessSessionWarmView implements SessionWarmView {
  _HeadlessSessionWarmView(this._webView);

  final HeadlessInAppWebView _webView;

  @override
  Future<void> run() => _webView.run();

  @override
  Future<void> dispose() => _webView.dispose();
}

/// Creates the production warm view: a headless WebView in the shared
/// portal environment (Windows only; null elsewhere).
///
/// Even when the shared environment failed to create (null), the
/// warm view still matters: plugin-implicit environments all use the
/// WebView2 default user data folder with identical (empty) options,
/// so their WebViews join the one browser process for that folder —
/// and this view keeps that process alive just the same.
Future<SessionWarmView?> createPortalSessionWarmView() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) {
    return null;
  }
  final environment = await sharedPortalWebViewEnvironment();
  return _HeadlessSessionWarmView(
    HeadlessInAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(portalBaseUrl)),
      webViewEnvironment: environment,
      // 非零逻辑视口（第 9 轮补）：此前这里没传 initialSize，
      // 插件默认是 Size(-1, -1)（未指定）。保活视图只加载门户
      // 首页、不跑抓取脚本，0 尺寸的定时器节流对它本身影响
      // 有限，但与后台抓取视图（1280x800）口径统一，免得门户
      // 脚本在未指定尺寸下走跳过渲染的分支、页面状态机异常。
      initialSize: const Size(1280, 800),
      initialSettings: InAppWebViewSettings(javaScriptEnabled: true),
    ),
  );
}

/// Keeps the portal's WebView2 session alive for the app's lifetime.
///
/// Why this exists (root cause established 2026-12-15, round 5):
/// CampusSquare keeps its login session in session cookies — cookies
/// with no expiry, held in memory by the WebView2 browser process and
/// discarded when that process exits. The browser process exits once
/// the last WebView of the environment closes (Microsoft's
/// BrowserProcessExited documentation: the event fires "when all
/// associated WebViews are closed"). Every melos WebView is transient
/// by design: the startup/manual login page pops itself on success,
/// the background session disposes its headless WebView when done,
/// and each feature page is pushed and popped per visit — so between
/// any two pages there was a moment with no WebView alive at all, the
/// browser process exited, and the next feature page started a fresh
/// process with no session cookie and hit the portal login wall. The
/// round-4 shared environment could not fix this on its own: sharing
/// an environment shares the profile on disk, but a session cookie's
/// lifetime is the browser process, not the profile ("a custom data
/// directory does not change a cookie's session or persistence
/// settings" — WebView2 cookie guidance).
///
/// The keeper removes the zero-WebView moment: one headless WebView
/// in the shared environment runs from app start until the app state
/// is disposed, so the browser process — and the session cookie —
/// survives every page transition. It never navigates anywhere after
/// its initial load and never touches credentials; logging out still
/// deletes the cookies through the cookie manager, which empties the
/// session the keeper is keeping warm.
class PortalSessionKeeper {
  PortalSessionKeeper({
    Future<SessionWarmView?> Function()? warmViewFactory,
  }) : _warmViewFactory = warmViewFactory ?? createPortalSessionWarmView;

  final Future<SessionWarmView?> Function() _warmViewFactory;

  SessionWarmView? _warmView;
  Future<void>? _starting;
  bool _running = false;

  bool get isRunning => _running;

  /// Starts the warm view. Idempotent: concurrent or repeated calls
  /// share one start. Fail-open: any failure leaves the keeper
  /// stopped (pages still load, just without the keep-alive) and is
  /// logged, never thrown into app startup.
  Future<void> start() {
    if (_running) return Future<void>.value();
    return _starting ??= _start();
  }

  Future<void> _start() async {
    try {
      final view = await _warmViewFactory();
      if (view == null) {
        debugPrint('[portal] session keeper inactive on this platform');
        return;
      }
      await view.run();
      _warmView = view;
      _running = true;
      debugPrint('[portal] session keeper started');
    } catch (error) {
      // Deliberately untyped: platform failures surface as Errors as
      // well as Exceptions, and neither may break app startup.
      debugPrint('[portal] session keeper failed to start: $error');
    } finally {
      _starting = null;
    }
  }

  /// Disposes the warm view. Safe to call when never started; the
  /// keeper can be started again afterwards.
  Future<void> stop() async {
    final starting = _starting;
    if (starting != null) await starting;
    final view = _warmView;
    _warmView = null;
    _running = false;
    if (view != null) {
      try {
        await view.dispose();
        debugPrint('[portal] session keeper stopped');
      } catch (error) {
        debugPrint('[portal] session keeper stop failed: $error');
      }
    }
  }
}
