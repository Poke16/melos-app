// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/main.dart';
import 'package:melos_app/services/portal_auth.dart';
import 'package:melos_app/widgets/portal_web_view.dart';

/// 第 8 轮：抓取改走后台会话的回归。
///
/// 1.4.8 真机：抓取寄生在可见门户页路由上，路由 pop 守护把
/// 进行中的抓取落成 interrupted。这里钉死新口径：
/// 1) 点「読み取る」后不推出可见门户页，抓取在后台会话里跑，
///    状态停在「読み取り中…」；
/// 2) 抓取进行中打开又关掉任意可见门户页，状态不被打成
///    interrupted；
/// 3) 进行中重复点读取不叠加（状态保持进行中、不报错）；
/// 4) 「ページ構造を書き出す」入口在原生時間割/お知らせ页在位。
class MemoryCredentialStore implements CredentialStore {
  MemoryCredentialStore({this.saved});

  factory MemoryCredentialStore.withSavedCredentials() =>
      MemoryCredentialStore(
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

void main() {
  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MelosApp(
          credentialStore: MemoryCredentialStore.withSavedCredentials(),
          rememberPasswordStore: RememberPasswordStore(
            MemorySecureValueStore(),
          ),
          enableStartupSilentLogin: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapNav(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('読み取るは後台セッションで走り、原生ページ切替でも interrupted にならない', (
    tester,
  ) async {
    await pumpApp(tester);

    await tapNav(tester, '時間割');
    await tester.tap(find.text('ポータルの時間割を読み取る'));
    await tester.pump();

    // 状态进入进行中；没有可见门户页被推出（抓取在后台会话）。
    expect(find.textContaining('読み取り中'), findsOneWidget);
    expect(find.byType(PortalWebViewPage, skipOffstage: true), findsNothing);

    // 进行中再点一次：不叠加、不报错，状态不变。
    await tester.tap(find.text('ポータルの時間割を読み取る'));
    await tester.pump();
    expect(find.textContaining('読み取り中'), findsOneWidget);

    // 原生ページを切り替えて戻っても状態は進行中のまま、
    // interrupted はどこにも出ない。
    // 注：可視ポータルページの開閉そのものはテストホストに
    // WebView プラットフォーム実装が無く widget テストでは
    // 再現できない。interrupted の書き手だったルート pop 守護は
    // 第 8 轮で削除済み（構造的な保証）であり、ここでは後台隔離と
    // 原生側の状態不変を釘付ける。
    await tapNav(tester, 'お知らせ');
    await tapNav(tester, '時間割');
    expect(find.textContaining('読み取り中'), findsOneWidget);
    expect(find.textContaining('interrupted'), findsNothing);
  });

  testWidgets('ページ構造を書き出すの入口が原生ページに在る', (tester) async {
    await pumpApp(tester);

    await tapNav(tester, '時間割');
    expect(find.text('ページ構造を書き出す'), findsOneWidget);

    await tapNav(tester, 'お知らせ');
    expect(find.text('ページ構造を書き出す'), findsOneWidget);
  });
}
