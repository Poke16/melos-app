import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/services/portal_auth.dart';

void main() {
  test(
    'secure credential store writes, reads, deletes, and returns empty',
    () async {
      final values = FakeSecureValueStore();
      final store = SecureCredentialStore(storage: values);
      const credentials = PortalCredentials(
        username: 'fictional-student',
        password: 'fictional-test-password',
      );

      expect(await store.read(), isNull);
      await store.write(credentials);
      expect((await store.read())?.username, credentials.username);
      expect((await store.read())?.password, credentials.password);
      await store.delete();
      expect(await store.read(), isNull);
    },
  );

  test('login state reads fictional login and authenticated markup', () {
    const loginPage = '''
      <form><input name="userName"><input name="password"></form>
    ''';
    const authenticatedPage = '<header>残り約30分</header><main>架空ポータル</main>';

    expect(portalPageStateFromHtml(loginPage), PortalPageState.login);
    expect(
      portalPageStateFromHtml(authenticatedPage),
      PortalPageState.authenticated,
    );
  });

  test('main-page URL authenticates only when no login form is present', () {
    expect(
      portalPageStateFromIndicators(
        hasLoginForm: false,
        isAuthenticating: false,
        hasActiveSession: false,
        isMainPage: true,
      ),
      PortalPageState.authenticated,
    );
    expect(
      portalPageStateFromIndicators(
        hasLoginForm: true,
        isAuthenticating: false,
        hasActiveSession: false,
        isMainPage: true,
      ),
      PortalPageState.login,
    );
    expect(
      portalPageStateFromIndicators(
        hasLoginForm: false,
        isAuthenticating: true,
        hasActiveSession: false,
        isMainPage: true,
      ),
      PortalPageState.authenticated,
    );
  });

  // 第 10 轮：会话指标优先于登录表单。门户壳页在已登录状态
  // 下也会同时渲染登录 portlet 的表单（userName+password 的
  // form 与「残り約N分」「ログアウト」同页共存），旧顺序把
  // 登录表单放第一位 → 每个新页面都被判 login 并重跑凭据
  // 提交（真机「每页重登」）。已有会话指标时必须判已登录。
  test('session indicators win over a co-present login form', () {
    expect(
      portalPageStateFromIndicators(
        hasLoginForm: true,
        isAuthenticating: false,
        hasActiveSession: true,
        isMainPage: true,
      ),
      PortalPageState.authenticated,
    );
    expect(
      portalPageStateFromIndicators(
        hasLoginForm: true,
        isAuthenticating: false,
        hasActiveSession: true,
        isMainPage: false,
      ),
      PortalPageState.authenticated,
    );
    // 没有会话指标的真登录页仍判 login（自动登录照常跑）。
    expect(
      portalPageStateFromIndicators(
        hasLoginForm: true,
        isAuthenticating: false,
        hasActiveSession: false,
        isMainPage: false,
      ),
      PortalPageState.login,
    );
  });

  // 第 11 轮：可见浏览请求活动时禁止静默登录。单实例化后
  // 常驻实例就是用户的浏览器，用户点门户菜单切换栏目时壳
  // 页重载的瞬时 login 报告（表单先到、会话指标未到）若触
  // 发凭据提交，门户登录流程会把壳页重载回落地页——真机
  // 1.4.11「登录后没法切换页面」。原生登录表单提交流程
  // （带凭据/认证后即关）与后台请求不受此限。
  test('silent login is suppressed only during visible browsing', () {
    // 可见浏览（ポータルを開く/功能页浏览）：必须禁止。
    expect(
      silentLoginSuppressedForVisibleBrowsing(
        hasActiveRequest: true,
        requestIsBackground: false,
        requestHasInitialCredentials: false,
        requestCloseOnAuthentication: false,
      ),
      isTrue,
    );
    // 后台请求（抓取/静默登录/导出）：不禁止。
    expect(
      silentLoginSuppressedForVisibleBrowsing(
        hasActiveRequest: true,
        requestIsBackground: true,
        requestHasInitialCredentials: false,
        requestCloseOnAuthentication: false,
      ),
      isFalse,
    );
    // 无活动请求（常驻待命）：不禁止。
    expect(
      silentLoginSuppressedForVisibleBrowsing(
        hasActiveRequest: false,
        requestIsBackground: false,
        requestHasInitialCredentials: false,
        requestCloseOnAuthentication: false,
      ),
      isFalse,
    );
    // 原生登录表单提交流程：带凭据或认证后即关，都不禁止。
    expect(
      silentLoginSuppressedForVisibleBrowsing(
        hasActiveRequest: true,
        requestIsBackground: false,
        requestHasInitialCredentials: true,
        requestCloseOnAuthentication: false,
      ),
      isFalse,
    );
    expect(
      silentLoginSuppressedForVisibleBrowsing(
        hasActiveRequest: true,
        requestIsBackground: false,
        requestHasInitialCredentials: false,
        requestCloseOnAuthentication: true,
      ),
      isFalse,
    );
  });

  test('normalizes whitespace when matching active-session indicators', () {
    expect(
      portalPageStateFromHtml('<header>残 り 約 12 分</header>'),
      PortalPageState.authenticated,
    );
  });

  test('rejects empty or whitespace-only stored credentials', () async {
    for (final serialized in [
      '{"username":"","password":"fictional-test-password"}',
      '{"username":"fictional-student","password":"   "}',
    ]) {
      final store = SecureCredentialStore(
        storage: FakeSecureValueStore()
          ..values['portal_credentials'] = serialized,
      );
      await expectLater(store.read(), throwsA(isA<FormatException>()));
    }

    expect(
      const PortalCredentials(
        username: '  ',
        password: 'fictional-test-password',
      ).isUsable,
      isFalse,
    );
  });

  test('clearing credentials prevents a later silent login attempt', () async {
    final values = FakeSecureValueStore();
    final store = SecureCredentialStore(storage: values);
    const credentials = PortalCredentials(
      username: 'fictional-student',
      password: 'fictional-test-password',
    );
    final session = FakePortalSessionCleaner();
    await store.write(credentials);

    await clearPortalCredentials(credentials: store, session: session);

    final guardAfterClear = SilentLoginGuard(store);
    expect(await guardAfterClear.beginAttempt(), isNull);
    expect(await store.read(), isNull);
    expect(session.wasCleared, isTrue);
  });

  test(
    'silent login permits two attempts and resets after authentication',
    () async {
      final store = SecureCredentialStore(storage: FakeSecureValueStore());
      const credentials = PortalCredentials(
        username: 'fictional-student',
        password: 'fictional-test-password',
      );
      await store.write(credentials);
      final guard = SilentLoginGuard(store);

      expect((await guard.beginAttempt())?.username, credentials.username);
      expect((await guard.beginAttempt())?.username, credentials.username);
      expect(await guard.beginAttempt(), isNull);
      guard.authenticated();
      expect((await guard.beginAttempt())?.username, credentials.username);
    },
  );

  test('a rejected silent login cannot be retried on the same page', () async {
    final store = SecureCredentialStore(storage: FakeSecureValueStore());
    await store.write(
      const PortalCredentials(
        username: 'fictional-student',
        password: 'fictional-test-password',
      ),
    );
    final guard = SilentLoginGuard(store);

    expect(await guard.beginAttempt(), isNotNull);
    guard.rejected();
    expect(await guard.beginAttempt(), isNull);
  });

  group('RememberPasswordStore', () {
    test('defaults to on when nothing is stored', () async {
      final store = RememberPasswordStore(FakeSecureValueStore());
      expect(await store.read(), isTrue);
    });

    test('persists off and on', () async {
      final store = RememberPasswordStore(FakeSecureValueStore());
      await store.write(false);
      expect(await store.read(), isFalse);
      await store.write(true);
      expect(await store.read(), isTrue);
    });

    test('treats any non-zero value as on', () async {
      final backing = FakeSecureValueStore();
      await backing.write('remember_password', 'yes');
      expect(await RememberPasswordStore(backing).read(), isTrue);
    });
  });

  group('persistCredentialsForLogin', () {
    const credentials = PortalCredentials(username: 's123', password: 'secret');

    test('writes credentials when remember is on', () async {
      final store = SecureCredentialStore(storage: FakeSecureValueStore());
      await persistCredentialsForLogin(
        store: store,
        credentials: credentials,
        rememberPassword: true,
      );
      final saved = await store.read();
      expect(saved, isNotNull);
      expect(saved?.username, credentials.username);
      expect(saved?.password, credentials.password);
    });

    test(
      'removes previously stored credentials when remember is off',
      () async {
        final store = SecureCredentialStore(storage: FakeSecureValueStore());
        await store.write(credentials);
        await persistCredentialsForLogin(
          store: store,
          credentials: const PortalCredentials(
            username: 's123',
            password: 'new-secret',
          ),
          rememberPassword: false,
        );
        expect(await store.read(), isNull);
      },
    );

    test(
      'keeps storage empty when remember is off and nothing was stored',
      () async {
        final store = SecureCredentialStore(storage: FakeSecureValueStore());
        await persistCredentialsForLogin(
          store: store,
          credentials: credentials,
          rememberPassword: false,
        );
        expect(await store.read(), isNull);
      },
    );
  });
  group('portalLoginSubmitFunctionBody', () {
    test(
      'clicks the real button submitter and never assumes input[name=login]',
      () {
        expect(
          portalLoginSubmitFunctionBody,
          contains('button[type="submit"]'),
        );
        expect(portalLoginSubmitFunctionBody, contains('[type="submit"]'));
        expect(portalLoginSubmitFunctionBody, contains('form.requestSubmit()'));
        expect(
          portalLoginSubmitFunctionBody,
          isNot(contains('input[type="submit"][name="login"]')),
        );
      },
    );

    test('sets the exact silent-login flag the credential listener reads', () {
      // The listener in portal_web_view.dart checks window.__melosSilentLogin
      // (double underscore). Setting any other name lets an automatic submit
      // be captured as a manual one.
      expect(
        portalLoginSubmitFunctionBody,
        contains('window.__melosSilentLogin = true'),
      );
      expect(
        portalLoginSubmitFunctionBody,
        isNot(contains('window._melosSilentLogin = true')),
      );
    });

    test('waits for the login form and fills fields like a real user', () {
      // _flowExecutionKey lives in TopForm, not the login form, and
      // loadPortletPost never reads it: the script must not wait on it.
      expect(
        portalLoginSubmitFunctionBody,
        isNot(contains('_flowExecutionKey')),
      );
      expect(portalLoginSubmitFunctionBody, contains('Date.now() + 10000'));
      expect(
        portalLoginSubmitFunctionBody,
        contains("HTMLInputElement.prototype, 'value'"),
      );
      expect(portalLoginSubmitFunctionBody, contains("new view.Event('input'"));
      expect(
        portalLoginSubmitFunctionBody,
        contains("new view.Event('change'"),
      );
      expect(
        portalLoginSubmitFunctionBody,
        contains('wf_PTW0000011_20120827233559-form'),
      );
    });

    test('does not hand-build a POST request', () {
      expect(portalLoginSubmitFunctionBody, isNot(contains('fetch(')));
      expect(portalLoginSubmitFunctionBody, isNot(contains('XMLHttpRequest')));
    });

    test('searches iframe documents and prefers the visible form', () {
      // Portal content lives in iframes, and a page can hold more than
      // one form instance: filling a hidden one is what made the portal
      // answer 「ユーザー名またはパスワードを入力してください」 on the
      // real device even though values were visible on screen.
      expect(portalLoginSubmitFunctionBody, contains('contentDocument'));
      expect(portalLoginSubmitFunctionBody, contains('collectDocs'));
      expect(portalLoginSubmitFunctionBody, contains('isVisibleField'));
      expect(portalLoginSubmitFunctionBody, contains('getClientRects'));
    });

    test('fills with the full keyboard event sequence', () {
      expect(portalLoginSubmitFunctionBody, contains("'keydown'"));
      expect(portalLoginSubmitFunctionBody, contains("'keypress'"));
      expect(portalLoginSubmitFunctionBody, contains("'keyup'"));
      expect(portalLoginSubmitFunctionBody, contains("FocusEvent('blur'"));
      expect(portalLoginSubmitFunctionBody, contains('input.focus('));
    });

    test('verifies the values stuck before it dares to click', () {
      expect(portalLoginSubmitFunctionBody, contains('valuesHeld'));
      expect(
        portalLoginSubmitFunctionBody,
        contains("error: 'values_not_retained'"),
      );
      // The silent-login flag is set on the form's own window as well,
      // so a submit inside an iframe is not captured as a manual one.
      expect(
        portalLoginSubmitFunctionBody,
        contains('ready.win.__melosSilentLogin = true'),
      );
    });

    test('reports ok only after the click actually fires', () {
      // The click is deferred 30ms for input/change to settle, but the
      // script must not claim success before firing it, and a page reload
      // inside that window must surface as an error, not a silent ok.
      expect(portalLoginSubmitFunctionBody, contains('submit_target_detached'));
      expect(portalLoginSubmitFunctionBody, contains('isConnected'));
      expect(
        portalLoginSubmitFunctionBody,
        isNot(contains('setTimeout(() => submitter.click(), 30);\n    return')),
      );
    });
  });

  group('tryClearWebStorageData', () {
    test('runs the deletion when the platform implements it', () async {
      var called = false;
      await tryClearWebStorageData(() async {
        called = true;
      });
      expect(called, isTrue);
    });

    test('swallows UnimplementedError from unsupported platforms', () async {
      await tryClearWebStorageData(() async {
        throw UnimplementedError('not implemented on this platform');
      });
    });

    test('propagates real failures', () async {
      await expectLater(
        tryClearWebStorageData(() async {
          throw StateError('boom');
        }),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('PortalLoginMutex', () {
    test('second acquire fails while the first holder keeps the lock', () {
      expect(PortalLoginMutex.isLocked, isFalse);
      expect(PortalLoginMutex.tryAcquire(), isTrue);
      try {
        expect(PortalLoginMutex.isLocked, isTrue);
        expect(PortalLoginMutex.tryAcquire(), isFalse);
      } finally {
        PortalLoginMutex.release();
      }
      expect(PortalLoginMutex.isLocked, isFalse);
      try {
        expect(PortalLoginMutex.tryAcquire(), isTrue);
      } finally {
        PortalLoginMutex.release();
      }
      expect(PortalLoginMutex.isLocked, isFalse);
    });
  });
}

class FakeSecureValueStore implements SecureValueStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

class FakePortalSessionCleaner implements PortalSessionCleaner {
  bool wasCleared = false;

  @override
  Future<void> clear() async {
    wasCleared = true;
  }
}
