// flutter/material.dart の非推奨 info を抑制する（lib/main.dart の注記を参照）。
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/main.dart';

Future<void> pumpBusPage(WidgetTester tester, DateTime now) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: BusPage(copy: AppCopy.japanese, now: now)),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('平日 08:00 田県発：下一班 08:27、倒计时 27:00、来源标注', (tester) async {
    await pumpBusPage(tester, DateTime(2026, 12, 14, 8, 0));
    expect(find.text('次のバス'), findsWidgets);
    expect(find.text('08:27'), findsWidgets);
    expect(find.text('平日ダイヤ'), findsWidgets);
    expect(find.text('発車まで 27:00'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('出典：'), 500);
    await tester.pump();
    expect(find.textContaining('出典：名古屋経済大学公式サイト'), findsOneWidget);
    expect(find.textContaining('ダイヤ改正 2025-09-27'), findsOneWidget);
    expect(find.textContaining('https://www.nagoya-ku.ac.jp/access/schoolbus.php'), findsOneWidget);
  });

  testWidgets('末班已过：平日 20:50 田県発显示次日首班 08:27 与日期', (tester) async {
    await pumpBusPage(tester, DateTime(2026, 12, 14, 20, 50));
    expect(find.text('08:27'), findsWidgets);
    expect(find.textContaining('12/15'), findsOneWidget);
  });

  testWidgets('休日：周日显示运休、下一班为周一 08:27', (tester) async {
    await pumpBusPage(tester, DateTime(2026, 12, 13, 12, 0));
    expect(find.textContaining('運休'), findsOneWidget);
    expect(find.text('08:27'), findsWidgets);
    expect(find.textContaining('12/14'), findsOneWidget);
  });

  testWidgets('补讲日：12/5 09:00 田県発下一班 09:16', (tester) async {
    await pumpBusPage(tester, DateTime(2026, 12, 5, 9, 0));
    expect(find.text('09:16'), findsWidgets);
    expect(find.text('補講ダイヤ'), findsWidgets);
  });

  testWidgets('切换日型：平日切到补讲后列表显示补讲时刻', (tester) async {
    await pumpBusPage(tester, DateTime(2026, 12, 14, 8, 0));
    expect(find.text('08:42'), findsWidgets);
    await tester.tap(find.text('補講ダイヤ'));
    await tester.pump();
    expect(find.text('08:42'), findsNothing);
    expect(find.text('08:45'), findsOneWidget);
  });

  testWidgets('特别日：12/12 显示特别时刻说明、下一班为 12/14 08:27', (tester) async {
    await pumpBusPage(tester, DateTime(2026, 12, 12, 10, 0));
    expect(find.textContaining('特別ダイヤ'), findsOneWidget);
    expect(find.text('08:27'), findsWidgets);
  });

  testWidgets('切换方向：大学发平日 08:00 下一班 08:54', (tester) async {
    await pumpBusPage(tester, DateTime(2026, 12, 14, 8, 0));
    await tester.tap(find.text('大学発'));
    await tester.pump();
    expect(find.text('08:54'), findsWidgets);
    expect(find.text('発車まで 54:00'), findsOneWidget);
  });

  testWidgets('倒计时归零滚动：08:27 整点下一班变为 08:42', (tester) async {
    await pumpBusPage(tester, DateTime(2026, 12, 14, 8, 27));
    expect(find.text('08:42'), findsWidgets);
    expect(find.text('発車まで 15:00'), findsOneWidget);
  });
}
