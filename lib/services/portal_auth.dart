import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class PortalCredentials {
  const PortalCredentials({required this.username, required this.password});

  final String username;
  final String password;
}

abstract interface class CredentialStore {
  Future<PortalCredentials?> read();
  Future<void> write(PortalCredentials credentials);
  Future<void> delete();
}

abstract interface class SecureValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureValueStore implements SecureValueStore {
  const FlutterSecureValueStore({this.storage = const FlutterSecureStorage()});

  final FlutterSecureStorage storage;

  @override
  Future<String?> read(String key) => storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => storage.delete(key: key);
}

class SecureCredentialStore implements CredentialStore {
  const SecureCredentialStore({this.storage = const FlutterSecureValueStore()});

  static const _key = 'portal_credentials';

  final SecureValueStore storage;

  @override
  Future<PortalCredentials?> read() async {
    final value = await storage.read(_key);
    if (value == null) return null;
    final decoded = jsonDecode(value);
    if (decoded is! Map<String, dynamic> ||
        decoded['username'] is! String ||
        decoded['password'] is! String) {
      throw const FormatException('Stored portal credentials are invalid.');
    }
    return PortalCredentials(
      username: decoded['username'] as String,
      password: decoded['password'] as String,
    );
  }

  @override
  Future<void> write(PortalCredentials credentials) => storage.write(
    _key,
    jsonEncode({
      'username': credentials.username,
      'password': credentials.password,
    }),
  );

  @override
  Future<void> delete() => storage.delete(_key);
}

enum PortalPageState { login, authenticating, authenticated, unknown }

PortalPageState portalPageStateFromIndicators({
  required bool hasLoginForm,
  required bool isAuthenticating,
  required bool hasActiveSession,
}) {
  if (isAuthenticating) return PortalPageState.authenticating;
  if (hasLoginForm) return PortalPageState.login;
  if (hasActiveSession) return PortalPageState.authenticated;
  return PortalPageState.unknown;
}

PortalPageState portalPageStateFromHtml(String html) {
  final hasUsername = RegExp(
    r'''<input\b[^>]*\bname\s*=\s*["']userName["']''',
    caseSensitive: false,
    dotAll: true,
  ).hasMatch(html);
  final hasPassword = RegExp(
    r'''<input\b[^>]*\bname\s*=\s*["']password["']''',
    caseSensitive: false,
    dotAll: true,
  ).hasMatch(html);
  return portalPageStateFromIndicators(
    hasLoginForm: hasUsername && hasPassword,
    isAuthenticating: html.contains('now login...'),
    hasActiveSession: html.contains('残り約30分') || html.contains('ログアウト'),
  );
}

class SilentLoginGuard {
  SilentLoginGuard(this.credentials);

  final CredentialStore credentials;
  bool _attempted = false;

  Future<PortalCredentials?> beginAttempt() async {
    if (_attempted) return null;
    final saved = await credentials.read();
    if (saved != null) _attempted = true;
    return saved;
  }

  void authenticated() {
    _attempted = false;
  }
}

abstract interface class PortalSessionCleaner {
  Future<void> clear();
}

class WebViewPortalSessionCleaner implements PortalSessionCleaner {
  const WebViewPortalSessionCleaner();

  @override
  Future<void> clear() async {
    final cookiesDeleted = await CookieManager().deleteAllCookies();
    if (!cookiesDeleted) {
      throw StateError('Unable to clear portal cookies.');
    }
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS)) {
      await WebStorageManager().deleteAllData();
    }
  }
}

Future<void> clearPortalCredentials({
  required CredentialStore credentials,
  required PortalSessionCleaner session,
}) async {
  await credentials.delete();
  await session.clear();
}
