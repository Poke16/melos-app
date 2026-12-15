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
      // 第 7 轮在同一卡片里加了「ページ構造を書き出す」入口，
      // 登出项被挤到首屏外，先滚动到可见再点（断言本身不变）。
      await tester.ensureVisible(find.text('ログアウトして認証情報を消去'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ログアウトして認証情報を消去'));
      await tester.pumpAndSettle();

      expect(await credentials.read(), isNull);
      expect(session.wasCleared, isTrue);
      expect(find.text('MELOS にログイン'), findsOneWidget);
    },
  );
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

  testWidgets('switch off clears stored credentials on cold start',
      (tester) async {
    final credentialStore = MemoryCredentialStore.withSavedCredentials();
    final flagStore = MemorySecureValueStore();
    await RememberPasswordStore(flagStore).write(false);
    await tester.pumpWidget(MelosApp(
      credentialStore: credentialStore,
      rememberPasswordStore: RememberPasswordStore(flagStore),
      enableStartupSilentLogin: false,
    ));
    await tester.pumpAndSettle();
    expect(find.text('MELOS \u306b\u30ed\u30b0\u30a4\u30f3'), findsOneWidget);
    final passwordField = tester.widget<TextField>(find.byWidgetPredicate(
        (widget) => widget is TextField && widget.obscureText));
    expect(passwordField.controller?.text ?? '', isEmpty);
    expect(await credentialStore.read(), isNull);
    expect(find.text('\u81ea\u52d5\u30ed\u30b0\u30a4\u30f3\u306b\u5931\u6557\u3057\u305f\u305f\u3081\u3001\u518d\u8a66\u884c\u3092\u505c\u6b62\u3057\u307e\u3057\u305f\u3002\u30dd\u30fc\u30bf\u30eb\u3067\u624b\u52d5\u30ed\u30b0\u30a4\u30f3\u3057\u3066\u304f\u3060\u3055\u3044\u3002'), findsNothing);
  });
  testWidgets('bus page is reachable from the navigation bar', (tester) async {
    await tester.pumpWidget(
      MelosApp(
        credentialStore: MemoryCredentialStore.withSavedCredentials(),
        rememberPasswordStore:
            RememberPasswordStore(MemorySecureValueStore()),
        enableStartupSilentLogin: false,
        now: DateTime(2026, 12, 14, 8, 0),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('バス').last);
    await tester.pumpAndSettle();
    expect(find.text('次のバス'), findsWidgets);
    expect(find.text('08:27'), findsWidgets);
  });

  testWidgets(
    'an unexpected credential-store failure shows the recovery page '
    'instead of spinning forever',
    (tester) async {
      await tester.pumpWidget(
        MelosApp(
          credentialStore: ThrowingCredentialStore(),
          rememberPasswordStore:
              RememberPasswordStore(MemorySecureValueStore()),
          enableStartupSilentLogin: false,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('認証情報を確認できませんでした。再試行してください。'), findsOneWidget);
      expect(find.text('認証情報を確認しています…'), findsNothing);
    },
  );

}

/// 保存層が想定外の例外で失敗する [CredentialStore]（復旧画面の検証用）。
class ThrowingCredentialStore implements CredentialStore {
  @override
  Future<PortalCredentials?> read() async =>
      throw Exception('fictional storage failure');

  @override
  Future<void> write(PortalCredentials credentials) async {}

  @override
  Future<void> delete() async {}
}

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
