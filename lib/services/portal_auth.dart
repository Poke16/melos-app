import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'portal_web_view_environment.dart';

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
  // 会话指标优先于登录表单（第 10 轮修正）：门户壳页在已登录
  // 状态下也会同时渲染登录 portlet 的表单（顶层文档里带
  // userName+password 的 form 与「残り約N分」「ログアウト」
  // 指标同页共存），旧顺序把登录表单放第一位，于是每个新
  // 页面都被判 login、页内重跑一遍凭据提交——真机看到的
  // 「每页重登」就是这么来的（诊断报告症状 4 已查实 cookie
  // 本身在插件层共享，问题纯在判定优先级）。已有会话指标
  // 时直接判已登录，禁止再提交凭据；只有确实停在没有任何
  // 会话指标的登录页时才判 login 走自动登录。
  if (hasActiveSession) return PortalPageState.authenticated;
  if (hasLoginForm) return PortalPageState.login;
  if (isMainPage) return PortalPageState.authenticated;
  if (isAuthenticating) return PortalPageState.authenticating;
  return PortalPageState.unknown;
}

/// 可见浏览请求活动时，页面状态机是否必须禁止静默登录（第 11 轮）。
///
/// 第 10 轮单实例化后，常驻实例同时是用户的浏览器：用户在
/// 可见区点门户菜单切换栏目时，壳页文档每次重载都被观察器
/// 从零评估，而登录 portlet 的表单是壳页静态结构的一部分
/// （与会话指标同页共存，第 10 轮已查实），会话指标却随
/// portlet 异步渲染才出现——表单先到、指标未到的一瞬会被
/// 报成 login。此时若照旧自动提交凭据，门户的登录流程会把
/// 壳页重载回登录后落地页，用户刚点开的页面被当场扔掉，
/// 表现为 1.4.11 真机的「登录后没法切换页面」。且
/// [SilentLoginGuard.authenticated] 在每次认证成功后清零
/// 尝试计数，这类干扰不会自限、可以每页重演。
///
/// 故规则：活动请求是可见浏览请求（非后台、且不是原生登录
/// 表单提交流程——无 initialCredentials、不
/// closeOnAuthentication）时，login 报告一律不触发静默
/// 登录，状态机不许抢用户的方向盘。原生登录表单提交流程
/// 的凭据提交与失败判定不受此限；后台请求与无请求待命时
/// 也不受此限（那边没有用户在开车）。
bool silentLoginSuppressedForVisibleBrowsing({
  required bool hasActiveRequest,
  required bool requestIsBackground,
  required bool requestHasInitialCredentials,
  required bool requestCloseOnAuthentication,
}) {
  if (!hasActiveRequest || requestIsBackground) return false;
  if (requestHasInitialCredentials || requestCloseOnAuthentication) {
    return false;
  }
  return true;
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
///
/// 1.4.4 真机实测（2026-12-15，用户 Windows 电脑）推翻了旧脚本的假设：
/// 字段里明明有值（学号与密码圆点可见），门户却弹红字
/// 「ユーザー名またはパスワードを入力してください」——门户在提交时
/// 读到的字段是空的。旧脚本只在主文档里找第一张命中的表单、赋值后
/// 30ms 直接点击，从不回读校验。本轮按三条防线重做：
/// 1. 跨文档查找：主文档＋同源 iframe 文档（门户内容大量住在 iframe
///    里，本仓其他脚本早已按此契约遍历），且优先「可见」的表单
///    （字段有布局盒且未被 display/visibility 隐藏），避免填进同页
///    另一张不可见的表单实例。
/// 2. 全事件序列填充：focus → keydown/keypress → 原生 value setter →
///    input → keyup → change → blur，让只认键盘/失焦事件的页面校验
///    也能感知到输入（事件对象取自字段所属文档的 window，iframe 内
///    同样成立）。
/// 3. 回读校验：填完立即回读两字段的值必须与目标完全相等；不等就
///    重新查找表单（页面重渲染可能已换掉节点）再填一次；点击前的
///    最后一刻在活节点上再回读一次。值保不住就返回
///    {error: 'values_not_retained'}，绝不点空表单——点空表单正是
///    真机那次红字 alert 的成因。
/// 提交前置位 __melosSilentLogin（主窗口与表单所在窗口都置位），
/// 名称必须与 portal_web_view.dart 中凭证捕获监听器读取的
/// __melosSilentLogin 完全一致，否则自动提交会被误捕为手动提交。
/// 点击在回读通过后才派发并随即 resolve；等待期间表单/按钮脱离
/// 文档则返回 {error: 'submit_target_detached'}，不假报成功。
/// 该字符串是 callAsyncJavaScript 的 functionBody，username/password 由 arguments 传入。
const String portalLoginSubmitFunctionBody = r'''
  const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
  const collectDocs = () => {
    const docs = [];
    const visit = (doc, win) => {
      if (doc == null || docs.some((entry) => entry.doc === doc)) return;
      docs.push({doc, win});
      let frames = [];
      try {
        frames = Array.from(doc.querySelectorAll('iframe'));
      } catch (ignored) {
        frames = [];
      }
      for (const frame of frames) {
        let frameDoc = null;
        let frameWin = null;
        try {
          frameDoc = frame.contentDocument;
          frameWin = frame.contentWindow;
        } catch (ignored) {
          frameDoc = null;
          frameWin = null;
        }
        if (frameDoc != null) visit(frameDoc, frameWin);
      }
    };
    visit(document, window);
    return docs;
  };
  const isVisibleField = (input) => {
    if (input == null || input.getClientRects().length === 0) return false;
    const view = input.ownerDocument.defaultView;
    if (view == null) return true;
    // display is not inherited: an input inside a display:none form
    // still reports its own display as block, so walk the ancestors.
    let node = input;
    while (node != null && node !== input.ownerDocument.documentElement) {
      const style = view.getComputedStyle(node);
      if (style.display === 'none' || style.visibility === 'hidden') {
        return false;
      }
      node = node.parentElement;
    }
    return true;
  };
  const findLoginForms = () => {
    const found = [];
    for (const entry of collectDocs()) {
      const candidates = [];
      const named = entry.doc.querySelector('#wf_PTW0000011_20120827233559-form');
      if (named != null) candidates.push(named);
      for (const form of Array.from(entry.doc.forms)) {
        if (!candidates.includes(form)) candidates.push(form);
      }
      for (const form of candidates) {
        const usernameInput = form.querySelector('input[name="userName"]');
        const passwordInput = form.querySelector('input[name="password"]');
        if (usernameInput == null || passwordInput == null) continue;
        found.push({
          form,
          win: entry.win,
          usernameInput,
          passwordInput,
          named: form.id === 'wf_PTW0000011_20120827233559-form',
          visible: isVisibleField(usernameInput) && isVisibleField(passwordInput)
        });
      }
    }
    found.sort((a, b) =>
      (Number(b.visible) - Number(a.visible)) ||
      (Number(b.named) - Number(a.named)));
    return found;
  };
  const setNativeValue = (input, value) => {
    const view = input.ownerDocument.defaultView || window;
    const setter = Object.getOwnPropertyDescriptor(view.HTMLInputElement.prototype, 'value').set;
    setter.call(input, value);
  };
  const fillField = (input, value) => {
    const view = input.ownerDocument.defaultView || window;
    try {
      input.focus({preventScroll: true});
    } catch (ignored) {
      input.focus();
    }
    input.dispatchEvent(new view.KeyboardEvent('keydown', {bubbles: true}));
    input.dispatchEvent(new view.KeyboardEvent('keypress', {bubbles: true}));
    setNativeValue(input, value);
    input.dispatchEvent(new view.Event('input', {bubbles: true}));
    input.dispatchEvent(new view.KeyboardEvent('keyup', {bubbles: true}));
    input.dispatchEvent(new view.Event('change', {bubbles: true}));
    input.dispatchEvent(new view.FocusEvent('blur', {bubbles: true}));
    try {
      input.blur();
    } catch (ignored) {
      // The blur event above already notified listeners.
    }
  };
  const valuesHeld = (entry) =>
    entry.usernameInput.value === username &&
    entry.passwordInput.value === password;
  const fillAndVerify = async (entry) => {
    fillField(entry.usernameInput, username);
    fillField(entry.passwordInput, password);
    if (valuesHeld(entry) && entry.form.isConnected) return entry;
    // The page may have replaced the form node while it was being
    // filled (the portal re-renders its portlets); wait a beat, look
    // the form up again and fill the live nodes once more.
    await sleep(150);
    const freshForms = findLoginForms();
    const fresh = freshForms.find((candidate) => candidate.visible) ||
      freshForms[0] || null;
    if (fresh == null) return null;
    if (!valuesHeld(fresh)) {
      fillField(fresh.usernameInput, username);
      fillField(fresh.passwordInput, password);
    }
    return valuesHeld(fresh) ? fresh : null;
  };
  if (!username.trim() || !password.trim()) return {error: 'credentials_missing'};
  const deadline = Date.now() + 10000;
  let target = null;
  while (target == null) {
    const forms = findLoginForms();
    target = forms.find((entry) => entry.visible) || null;
    if (target == null && Date.now() >= deadline) {
      target = forms[0] || null;
      break;
    }
    if (target == null) await sleep(200);
  }
  if (target == null) return {error: 'login_form_missing'};
  const ready = await fillAndVerify(target);
  if (ready == null) return {error: 'values_not_retained'};
  window.__melosSilentLogin = true;
  if (ready.win != null) ready.win.__melosSilentLogin = true;
  const submitter = ready.form.querySelector('button[type="submit"]') ||
    ready.form.querySelector('[type="submit"]');
  return await new Promise((resolve) => {
    setTimeout(() => {
      if (!ready.form.isConnected ||
          (submitter != null && !submitter.isConnected)) {
        resolve({error: 'submit_target_detached'});
        return;
      }
      // Final read-back on the live nodes: never click into a form
      // whose values did not survive until the click — that is what
      // made the portal answer 「ユーザー名またはパスワードを
      // 入力してください」 on the real device.
      if (!valuesHeld(ready)) {
        resolve({error: 'values_not_retained'});
        return;
      }
      if (submitter != null) {
        submitter.click();
        resolve({ok: true});
        return;
      }
      if (typeof ready.form.requestSubmit === 'function') {
        ready.form.requestSubmit();
        resolve({ok: true});
        return;
      }
      resolve({error: 'login_submitter_missing'});
    }, 30);
  });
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
    // On Windows the portal WebViews run in the shared environment, so
    // the cookie manager must target that same environment/profile —
    // the default instance would clear a different profile and leave
    // the portal session cookie behind.
    final environment = await sharedPortalWebViewEnvironment();
    final cookiesDeleted = await CookieManager.instance(
      webViewEnvironment: environment,
    ).deleteAllCookies();
    if (!cookiesDeleted) {
      throw StateError('Unable to clear portal cookies.');
    }
    if (!kIsWeb) {
      await tryClearWebStorageData(() => WebStorageManager().deleteAllData());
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
