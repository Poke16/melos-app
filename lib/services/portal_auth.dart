import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class PortalCredentials {
  const PortalCredentials({required this.username, required this.password});

  final String username;
  final String password;

  bool get isUsable => username.trim().isNotEmpty && password.trim().isNotEmpty;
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
    final credentials = PortalCredentials(
      username: decoded['username'] as String,
      password: decoded['password'] as String,
    );
    if (!credentials.isUsable) {
      throw const FormatException('Stored portal credentials are empty.');
    }
    return credentials;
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
  bool isMainPage = false,
}) {
  if (hasLoginForm) return PortalPageState.login;
  if (isMainPage) return PortalPageState.authenticated;
  if (isAuthenticating) return PortalPageState.authenticating;
  if (hasActiveSession) return PortalPageState.authenticated;
  return PortalPageState.unknown;
}

PortalPageState portalPageStateFromHtml(String html) {
  String normalized(String value) =>
      value.replaceAll(RegExp(r'\s+'), '').replaceAll('　', '');
  final normalizedHtml = normalized(html);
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
    isAuthenticating: normalizedHtml.contains(normalized('now login...')),
    hasActiveSession:
        RegExp(r'残り約\d+分').hasMatch(normalizedHtml) ||
        normalizedHtml.contains(normalized('ログアウト')),
  );
}

class SilentLoginGuard {
  SilentLoginGuard(this.credentials, {this.maxAttempts = 2});

  final CredentialStore credentials;
  final int maxAttempts;
  int _attempts = 0;
  bool _rejected = false;

  Future<PortalCredentials?> beginAttempt() async {
    if (_rejected || _attempts >= maxAttempts) return null;
    final saved = await credentials.read();
    if (saved != null) _attempts++;
    return saved;
  }

  bool get canRetry => !_rejected && _attempts < maxAttempts;

  void rejected() {
    _rejected = true;
  }

  void authenticated() {
    _attempts = 0;
    _rejected = false;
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
