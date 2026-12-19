// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/main.dart';
import 'package:melos_app/services/portal_auth.dart';
import 'package:melos_app/widgets/portal_web_view.dart';

/// 第 8/9 轮：抓取走后台会话、状态必有终态的回归。
///
/// 1.4.8 真机：抓取寄生在可见门户页路由上，路由 pop 守护把
/// 进行中的抓取落成 interrupted。第 8 轮钉死新口径：
/// 1) 点「読み取る」后不推出可见门户页，抓取在后台会话里跑，
///    状态停在「読み取り中…」；
/// 2) 抓取进行中原生页切换不把状态打成 interrupted；
/// 3) 进行中重复点读取不叠加（状态保持进行中、不报错）。
/// 第 9 轮再补终态缺口：本测试环境（Linux）没有 WebView
/// 实现，后台会话会立刻结束——第 8 轮口径下这种「抓取
/// 还没开始会话就结束」的路径没有补报，状态会永远停在
/// 「読み取り中」。现在应落四态小字「ページを取得できませんでした」
/// 终态，且闸门放行后能再次发起读取。
/// 第 10 轮适配单实例：抓取载体是唯一常驻实例上的后台
/// 请求；断言从「没有 PortalWebViewPage 被推出」改为「全
/// 树恰好一个常驻实例」（停靠在屏幕外，不随抓取增减）。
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

  testWidgets('読み取るは後台セッションで走り、会話終了時は終態に落ちる', (
    tester,
  ) async {
    await pumpApp(tester);

    await tapNav(tester, '時間割');
    await tester.tap(find.text('ポータルの時間割を読み取る'));
    await tester.pump();

    // 状态进入进行中；抓取在唯一常驻实例的后台请求里跑，
    // 不新开页面/实例：全树恰好一个 PortalWebViewPage。
    expect(find.textContaining('読み取り中'), findsOneWidget);
    expect(find.byType(PortalWebViewPage, skipOffstage: true), findsOneWidget);

    // 进行中再点一次：不叠加、不报错，状态不变。
    await tester.tap(find.text('ポータルの時間割を読み取る'));
    await tester.pump();
    expect(find.textContaining('読み取り中'), findsOneWidget);

    // 本环境无 headless WebView，会话随即结束：第 9 轮补报后
    // 状态落失败终态，不再永远停在「読み取り中」；
    // interrupted 全程不出现。
    await tester.pumpAndSettle();
    expect(find.textContaining('読み取り中'), findsNothing);
    expect(find.textContaining('ページを取得できませんでした'), findsOneWidget);
    expect(find.textContaining('interrupted'), findsNothing);

    // 原生页切换不改写已落定的终态。
    await tapNav(tester, 'すべて');
    await tapNav(tester, '時間割');
    expect(find.textContaining('ページを取得できませんでした'), findsOneWidget);
    expect(find.textContaining('interrupted'), findsNothing);

    // 闸门已放行、防重复已解除：再次点读取能重新发起
    // （状态回到进行中），会话结束后再次落同一终态。
    await tester.tap(find.text('ポータルの時間割を読み取る'));
    await tester.pump();
    expect(find.textContaining('読み取り中'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.textContaining('ページを取得できませんでした'), findsOneWidget);
    expect(find.textContaining('interrupted'), findsNothing);
  });

  testWidgets('ページ構造を書き出すの入口が原生ページに在る', (tester) async {
    await pumpApp(tester);

    await tapNav(tester, '時間割');
    expect(find.text('ページ構造を書き出す'), findsOneWidget);

    // 第 10 轮：原生通知页已删除，导出入口只剩時間割页与
    // マイページ（点一次即在唯一实例上跑完，不再两段式）。
    await tapNav(tester, 'マイページ');
    expect(find.text('ページ構造を書き出す'), findsOneWidget);
  });
}
