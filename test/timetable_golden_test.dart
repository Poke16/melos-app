// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:melos_app/main.dart';

void main() {
  testWidgets('fictional timetable renders term-specific course details', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MelosApp());
    await tester.tap(find.text('時間割').last);
    await tester.pumpAndSettle();

    expect(find.text('架空地域政策学'), findsOneWidget);
    expect(find.text('架空教室 101'), findsOneWidget);
    const longCourseName = '架空地域における持続可能な観光計画のための政策分析演習';
    final longCourseFinder = find.text(longCourseName);
    expect(longCourseFinder, findsOneWidget);
    final longCourseText = tester.widget<Text>(longCourseFinder);
    expect(longCourseText.maxLines, 2);
    expect(longCourseText.overflow, TextOverflow.ellipsis);
    expect(find.text('架空土曜演習'), findsOneWidget);
    await expectLater(
      find.byType(Scaffold).first,
      matchesGoldenFile('goldens/timetable_page.png'),
    );

    await tester.tap(find.text('後期'));
    await tester.pumpAndSettle();
    expect(find.text('架空地域政策学'), findsNothing);
    expect(find.text('架空プロジェクト実践'), findsOneWidget);
  });
}
