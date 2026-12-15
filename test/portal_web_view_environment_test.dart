import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/services/portal_web_view_environment.dart';

void main() {
  group('portalWebViewEnvironmentSettings', () {
    test('forces the sRGB colour profile for the Windows capture path', () {
      // Without this, WebView2 frames captured under an HDR desktop are
      // clipped to white when composited (real-device evidence,
      // 2026-12-15).
      final settings = portalWebViewEnvironmentSettings();
      expect(settings.additionalBrowserArguments, '--force-color-profile=srgb');
      expect(portalWebViewBrowserArguments, '--force-color-profile=srgb');
    });

    test('leaves the user data folder at the WebView2 default', () {
      // A null folder keeps the profile where earlier builds put it, so
      // existing cookies/storage are not orphaned by the switch to a
      // shared environment.
      expect(portalWebViewEnvironmentSettings().userDataFolder, isNull);
    });
  });

  test('shared environment resolves to null off Windows', () async {
    // The test platform is not Windows, so no environment is created
    // and WebViews keep their platform default behaviour.
    expect(await sharedPortalWebViewEnvironment(), isNull);
  });
}
