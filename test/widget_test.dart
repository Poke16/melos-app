// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/main.dart';

void main() {
  testWidgets('starts in Japanese and switches page copy to Chinese', (
    tester,
  ) async {
    await tester.pumpWidget(const MelosApp());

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
    await tester.pumpWidget(const MelosApp());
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
}
