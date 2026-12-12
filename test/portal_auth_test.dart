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

  test('silent login is limited to one attempt until authentication', () async {
    final store = SecureCredentialStore(storage: FakeSecureValueStore());
    const credentials = PortalCredentials(
      username: 'fictional-student',
      password: 'fictional-test-password',
    );
    await store.write(credentials);
    final guard = SilentLoginGuard(store);

    expect((await guard.beginAttempt())?.username, credentials.username);
    expect(await guard.beginAttempt(), isNull);
    guard.authenticated();
    expect((await guard.beginAttempt())?.username, credentials.username);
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
