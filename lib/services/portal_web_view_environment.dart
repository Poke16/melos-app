import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Browser arguments for the shared Windows WebView2 environment.
///
/// `--force-color-profile=srgb` makes WebView2 render pages in sRGB.
/// The plugin's Windows implementation composites WebView2 frames that
/// it captures through Windows.Graphics.Capture; under an HDR desktop
/// those frames arrive as FP16 scRGB and are clipped to white when
/// converted to BGRA8, which washed out every portal page on the user's
/// real Windows machine (verified on device 2026-12-15, builds 1.4.0 and
/// 1.4.4). Forcing the sRGB profile keeps the captured frames in SDR
/// range so the composited result is no longer overexposed.
///
/// The flag is forwarded to the WebView2 environment options by
/// flutter_inappwebview_windows 0.6.0 (verified in the plugin source,
/// windows/webview_environment/webview_environment.cpp), and an
/// environment must be created before the WebViews that use it — which
/// is why the app creates exactly one, here, and shares it.
const String portalWebViewBrowserArguments = '--force-color-profile=srgb';

/// Settings for the shared portal WebView environment. The user data
/// folder is deliberately left unset: WebView2 then uses its default
/// folder for the app, the same location the plugin's implicit
/// per-view environments used before, so cookies and storage stored by
/// earlier builds stay in the same profile.
WebViewEnvironmentSettings portalWebViewEnvironmentSettings() =>
    WebViewEnvironmentSettings(
      additionalBrowserArguments: portalWebViewBrowserArguments,
    );

Future<WebViewEnvironment?>? _sharedEnvironmentFuture;

/// The single WebView environment shared by every portal WebView.
///
/// Why one shared environment (Windows): without one, the plugin
/// creates a separate WebView2 environment object for every WebView
/// instance (visible page, headless background session, every feature
/// page). A single shared environment guarantees that all of them run
/// in the same browser profile, so persistent cookies and storage are
/// shared by every feature page.
///
/// Sharing the profile is necessary but NOT sufficient for the login
/// session itself: the portal session lives in session cookies, whose
/// lifetime is the WebView2 browser process, not the profile. Round 4
/// shipped this shared environment alone and the user still hit the
/// login wall on every feature page (real device, 1.4.5), because
/// every melos WebView was transient and the browser process exited in
/// the gaps between pages. Round 5 added a headless keeper WebView;
/// round 10 replaced both with a single resident (non-headless)
/// PortalWebViewPage hosted at the app root for the process lifetime
/// — the instance never being destroyed is what keeps the browser
/// process, and with it the session, alive.
///
/// Only Windows needs (and supports) an explicit environment; on other
/// platforms this resolves to null and WebViews keep their platform
/// default behaviour. Creation failure also resolves to null: pages
/// still load with the plugin default, just without the shared profile
/// and the sRGB forcing. The outcome is logged either way (round 5:
/// the previous silent fallback made it impossible to tell from a
/// real-device run whether the environment had actually been created).
Future<WebViewEnvironment?> sharedPortalWebViewEnvironment() {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) {
    return Future<WebViewEnvironment?>.value(null);
  }
  return _sharedEnvironmentFuture ??= _createSharedEnvironment();
}

Future<WebViewEnvironment?> _createSharedEnvironment() async {
  try {
    final environment = await WebViewEnvironment.create(
      settings: portalWebViewEnvironmentSettings(),
    );
    debugPrint('[portal] shared WebView environment created');
    return environment;
  } on Exception catch (error) {
    debugPrint('[portal] shared WebView environment creation FAILED: $error');
    return null;
  }
}
