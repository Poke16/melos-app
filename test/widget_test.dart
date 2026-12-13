// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/main.dart';
import 'package:melos_app/services/portal_auth.dart';

void main() {
  testWidgets('shows the login first screen without saved credentials', (
    tester,
  ) async {
    await tester.pumpWidget(
      MelosApp(
        credentialStore: MemoryCredentialStore(),
        rememberPasswordStore: RememberPasswordStore(MemorySecureValueStore()),
        enableStartupSilentLogin: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('MELOS にログイン'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('架空サンプル科目 A'), findsNothing);
    expect(find.text('【サンプル】午後の授業は教室変更です。'), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('starts in Japanese and switches page copy to Chinese', (
    tester,
  ) async {
    await tester.pumpWidget(
      MelosApp(
        credentialStore: MemoryCredentialStore.withSavedCredentials(),
        rememberPasswordStore: RememberPasswordStore(MemorySecureValueStore()),
        enableStartupSilentLogin: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ホーム'), findsWidgets);

    await tester.tap(find.text('マイページ').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('中文'));
    await tester.pumpAndSettle();

    expect(find.text('我的'), findsWidgets);
  });

  testWidgets('all functions disable restricted entries and mark external', (
    tester,
  ) async {
    await tester.pumpWidget(
      MelosApp(
        credentialStore: MemoryCredentialStore.withSavedCredentials(),
        rememberPasswordStore: RememberPasswordStore(MemorySecureValueStore()),
        enableStartupSilentLogin: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('すべて').last);
    await tester.pumpAndSettle();

    expect(find.text('学生カルテ'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('教職・資格関連科目修得状況確認'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    final restrictedTile = tester.widget<ListTile>(
      find.ancestor(
        of: find.text('教職・資格関連科目修得状況確認'),
        matching: find.byType(ListTile),
      ),
    );
    expect(restrictedTile.enabled, isFalse);
    expect(find.text('権限がありません'), findsWidgets);

    await tester.scrollUntilVisible(
      find.text('求人検索'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('外部サイト'), findsOneWidget);
  });

  testWidgets(
    'authenticated notices page has a real read action and no samples',
    (tester) async {
      await tester.pumpWidget(
        MelosApp(
          credentialStore: MemoryCredentialStore.withSavedCredentials(),
          rememberPasswordStore: RememberPasswordStore(MemorySecureValueStore()),
          enableStartupSilentLogin: false,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('お知らせ').last);
      await tester.pumpAndSettle();

      expect(find.text('ポータルのお知らせを読み込む'), findsOneWidget);
      expect(find.text('お知らせはまだ読み込まれていません。'), findsOneWidget);
      expect(find.textContaining('サンプル'), findsNothing);
    },
  );

  testWidgets('home has no sample timetable or notice data', (tester) async {
    await tester.pumpWidget(
      MelosApp(
        credentialStore: MemoryCredentialStore.withSavedCredentials(),
        rememberPasswordStore: RememberPasswordStore(MemorySecureValueStore()),
        enableStartupSilentLogin: false,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('架空サンプル科目 A'), findsNothing);
    expect(find.text('【サンプル】午後の授業は教室変更です。'), findsNothing);
    expect(find.text('お知らせはまだ読み込まれていません。'), findsOneWidget);
  });

  testWidgets(
    'my page shows account state and logout clears local credentials',
    (tester) async {
      final credentials = MemoryCredentialStore.withSavedCredentials();
      final session = MemoryPortalSessionCleaner();
      await tester.pumpWidget(
        MelosApp(
          credentialStore: credentials,
          rememberPasswordStore: RememberPasswordStore(MemorySecureValueStore()),
          sessionCleaner: session,
          enableStartupSilentLogin: false,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('マイページ').last);
      await tester.pumpAndSettle();

      expect(find.text('ログイン済み'), findsOneWidget);
      await tester.tap(find.text('ログアウトして認証情報を消去'));
      await tester.pumpAndSettle();

      expect(await credentials.read(), isNull);
      expect(session.wasCleared, isTrue);
      expect(find.text('MELOS にログイン'), findsOneWidget);
    },
  );
}


testWidgets('login page shows the remember-password switch on by default',
    (tester) async {
  await tester.pumpWidget(
    MelosApp(
      credentialStore: MemoryCredentialStore(),
      rememberPasswordStore: RememberPasswordStore(MemorySecureValueStore()),
      enableStartupSilentLogin: false,
    ),
  );
  await tester.pumpAndSettle();
  expect(find.text('パスワードを保存する'), findsOneWidget);
  expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
});

testWidgets('toggling the remember-password switch off persists the choice',
    (tester) async {
  final rememberStore = RememberPasswordStore(MemorySecureValueStore());
  await tester.pumpWidget(
    MelosApp(
      credentialStore: MemoryCredentialStore(),
      rememberPasswordStore: rememberStore,
      enableStartupSilentLogin: false,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byType(Switch));
  await tester.pumpAndSettle();
  expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  expect(await rememberStore.read(), isFalse);
});

testWidgets('turning the switch off in settings clears stored credentials',
    (tester) async {
  final credentialStore = MemoryCredentialStore.withSavedCredentials();
  await tester.pumpWidget(
    MelosApp(
      credentialStore: credentialStore,
      rememberPasswordStore: RememberPasswordStore(MemorySecureValueStore()),
      enableStartupSilentLogin: false,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('マイページ'));
  await tester.pumpAndSettle();
  expect(find.text('パスワードを保存する'), findsOneWidget);
  await tester.tap(find.byType(Switch));
  await tester.pumpAndSettle();
  expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  expect(await credentialStore.read(), isNull);
});

class MemoryCredentialStore implements CredentialStore {
  MemoryCredentialStore({this.saved});

  factory MemoryCredentialStore.withSavedCredentials() => MemoryCredentialStore(
    saved: const PortalCredentials(
      username: 'fictional-student',
      password: 'fictional-password',
    ),
  );

  PortalCredentials? saved;

  @override
  Future<PortalCredentials?> read() async => saved;

  @override
  Future<void> write(PortalCredentials credentials) async {
    saved = credentials;
  }

  @override
  Future<void> delete() async {
    saved = null;
  }
}

class MemoryPortalSessionCleaner implements PortalSessionCleaner {
  bool wasCleared = false;

  @override
  Future<void> clear() async {
    wasCleared = true;
  }
}
