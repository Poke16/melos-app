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

/// 门户登录表单提交脚本（静默登录与手动登录共用，唯一来源）。
/// 2026-12-15 对真实门户登录页 DOM 逐项核对：表单 id 为
/// wf_PTW0000011_20120827233559-form，method=post，onSubmit="return send();"，
/// 字段为 input[name="userName"]（id=userNameInput）与
/// input[name="password"]（id=passwordInput），提交按钮是
/// <button type="submit" tabindex="3">ログイン</button>，无 name、无 id；
/// 旧代码只认 input[type="submit"][name="login"]，永远命不中。
/// send() 是门户框架的 AJAX（打开 now login... 对话框后以表单 id 调
/// loadPortletPost），禁止手工拼 POST，必须让页面自己的 send() 流程跑完。
/// hidden _eventId/_flowExecutionKey 不在登录表单内、而在 TopForm 中，
/// 且 portal_main.js 的 loadPortletPost 并不引用它们——本脚本不等待、
/// 也不设置这两个字段（1.4.1 曾在登录表单内等 _flowExecutionKey，
/// 该字段根本不在此表单中，等待恒为空转，已删除）。
/// 轮询等登录表单出现（约10秒），用原生 value setter 填
/// userName/password 并派发 input/change 事件，再点击表单内真实的
/// button[type="submit"]，兜底任意 [type="submit"]，再兜底
/// form.requestSubmit()。提交前置位 window.__melosSilentLogin，
/// 名称必须与 portal_web_view.dart 中凭证捕获监听器读取的
/// __melosSilentLogin 完全一致，否则自动提交会被误捕为手动提交。
/// ボタンクリックは input/change の反映を待つため 30ms 遅らせるが、
/// クリックを実際に発火させてから解決する Promise を返す。待機中に
/// ページが再読み込みされてボタン／フォームが文書から外れた場合は
/// {error: 'submit_target_detached'} を返し、クリックできていないのに
/// ok と誤報しない（旧実装は即時 {ok: true} を返していた）。
/// 该字符串是 callAsyncJavaScript 的 functionBody，username/password 由 arguments 传入。
const String portalLoginSubmitFunctionBody = r'''
  const findLoginForm = () => {
    const named = document.querySelector('#wf_PTW0000011_20120827233559-form');
    if (named != null && named.querySelector('input[name="userName"]') != null && named.querySelector('input[name="password"]') != null) return named;
    return Array.from(document.forms).find((candidate) => candidate.querySelector('input[name="userName"]') != null && candidate.querySelector('input[name="password"]') != null) || null;
  };
  const deadline = Date.now() + 10000;
  let form = findLoginForm();
  while (form == null) {
    if (Date.now() >= deadline) break;
    await new Promise((resolve) => setTimeout(resolve, 200));
    form = findLoginForm();
  }
  if (!username.trim() || !password.trim()) return {error: 'credentials_missing'};
  if (form == null) return {error: 'login_form_missing'};
  const setNativeValue = (input, value) => {
    const setter = Object.getOwnPropertyDescriptor(window.HTMLInputElement.prototype, 'value').set;
    setter.call(input, value);
    input.dispatchEvent(new Event('input', {bubbles: true}));
    input.dispatchEvent(new Event('change', {bubbles: true}));
  };
  const usernameInput = form.querySelector('input[name="userName"]');
  const passwordInput = form.querySelector('input[name="password"]');
  if (usernameInput == null || passwordInput == null) return {error: 'login_form_missing'};
  setNativeValue(usernameInput, username);
  setNativeValue(passwordInput, password);
  window.__melosSilentLogin = true;
  const submitter = form.querySelector('button[type="submit"]') || form.querySelector('[type="submit"]');
  if (submitter != null) {
    return await new Promise((resolve) => {
      setTimeout(() => {
        if (!submitter.isConnected || !form.isConnected) {
          resolve({error: 'submit_target_detached'});
          return;
        }
        submitter.click();
        resolve({ok: true});
      }, 30);
    });
  }
  if (typeof form.requestSubmit === 'function') {
    form.requestSubmit();
    return {ok: true};
  }
  return {error: 'login_submitter_missing'};
''';

/// 门户登录的简单跨实例互斥锁。
/// 门户页（前台手动登录）与后台 headless 静默登录是两个 PortalWebView 实例，
/// 共用同一 isolate 的静态状态。手动登录进行中时静默登录不启动/不推进，
/// 反之亦然：任一登录尝试先 tryAcquire，成功才提交；失败方直接放弃本次尝试，
/// 持有方在登录成功、失败或 dispose 时 release。
class PortalLoginMutex {
  static bool _locked = false;

  static bool get isLocked => _locked;

  static bool tryAcquire() {
    if (_locked) return false;
    _locked = true;
    return true;
  }

  static void release() {
    _locked = false;
  }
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

/// Web Storage の全消去を試みる。プラットフォーム側が未実装の場合は
/// [UnimplementedError] を飲み込む（それ以外の失敗は伝播させる）。
///
/// flutter_inappwebview_windows 0.6.0 は WebStorageManager.deleteAllData
/// を実装していない（Dart 側 override が無く、ネイティブ側にも
/// チャネルハンドラが無いことを 2026-12-15 にプラグインソースで確認）。
/// セッションそのものは cookie 側にあり、cookie は呼び出し側で先に
/// 削除されるため、未実装プラットフォームでは Web Storage の残留だけが
/// 既知の制限として残る。プラグインが実装した時点で自動的に効く。
Future<void> tryClearWebStorageData(
  Future<void> Function() deleteAllData,
) async {
  try {
    await deleteAllData();
  } on UnimplementedError {
    // Unsupported on this platform's plugin build: nothing else to do.
  }
}

class WebViewPortalSessionCleaner implements PortalSessionCleaner {
  const WebViewPortalSessionCleaner();

  @override
  Future<void> clear() async {
    final cookiesDeleted = await CookieManager().deleteAllCookies();
    if (!cookiesDeleted) {
      throw StateError('Unable to clear portal cookies.');
    }
    if (!kIsWeb) {
      await tryClearWebStorageData(
        () => WebStorageManager().deleteAllData(),
      );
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

/// Stores the user's "remember password" choice in secure storage.
///
/// The switch defaults to on (no value stored yet), which preserves the
/// existing behaviour of saving credentials and silently logging in.
class RememberPasswordStore {
  const RememberPasswordStore([this._store = const FlutterSecureValueStore()]);

  final SecureValueStore _store;

  static const String _key = 'remember_password';

  Future<bool> read() async => await _store.read(_key) != '0';

  Future<void> write(bool value) async => _store.write(_key, value ? '1' : '0');
}

/// In-memory [SecureValueStore], for tests and for widgets that do not
/// need the choice to survive a restart.
class MemorySecureValueStore implements SecureValueStore {
  final Map<String, String> _values = <String, String>{};

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }
}

/// Persists [credentials] when [rememberPassword] is true; otherwise
/// removes any previously stored credentials, so a password entered with
/// the switch off never lands on disk.
Future<void> persistCredentialsForLogin({
  required CredentialStore store,
  required PortalCredentials credentials,
  required bool rememberPassword,
}) async {
  if (rememberPassword) {
    await store.write(credentials);
  } else {
    await store.delete();
  }
}
