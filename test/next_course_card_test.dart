// flutter/material.dart の非推奨 info を抑制する（lib/main.dart の注記を参照）。
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/main.dart';
import 'package:melos_app/models/week_grid.dart';
import 'package:melos_app/services/portal_auth.dart';

/// 首页「下一节课」卡片：按注入的 now 显示下一节课；休讲节次可跳过。
Widget app({
  required List<CourseEntry> courses,
  required DateTime now,
  Set<int>? cancelledPeriods,
}) {
  return MaterialApp(
    home: MelosApp(
      credentialStore: MemoryCredentialStore.withSavedCredentials(),
      rememberPasswordStore: RememberPasswordStore(MemorySecureValueStore()),
      now: now,
      enableStartupSilentLogin: false,
      initialCourses: courses,
      initialCancelledPeriods: cancelledPeriods,
    ),
  );
}

const mondayCourses = [
  CourseEntry(
    name: '経済学',
    teacher: '田中先生',
    weekday: DateTime.monday,
    period: 1,
    room: null,
  ),
  CourseEntry(
    name: '数学',
    teacher: '佐藤先生',
    weekday: DateTime.monday,
    period: 2,
    room: 'A101',
  ),
];

Finder card() => find.byKey(const ValueKey('nextCourseCard'));

Finder inCard(String text) =>
    find.descendant(of: card(), matching: find.text(text));

Finder inCardContaining(String text) =>
    find.descendant(of: card(), matching: find.textContaining(text));

void main() {
  group('下一节课卡片', () {
    testWidgets('上课中：显示下一节课', (tester) async {
      await tester.pumpWidget(
        app(courses: mondayCourses, now: DateTime(2026, 12, 14, 10, 0)),
      );
      await tester.pumpAndSettle();
      expect(find.text('次の授業', skipOffstage: true), findsOneWidget);
      expect(inCardContaining('2限 11:10–12:40'), findsOneWidget);
      expect(inCard('数学'), findsOneWidget);
      expect(inCardContaining('佐藤先生'), findsOneWidget);
    });

    testWidgets('课间：显示下一节课', (tester) async {
      await tester.pumpWidget(
        app(courses: mondayCourses, now: DateTime(2026, 12, 14, 11, 5)),
      );
      await tester.pumpAndSettle();
      expect(inCardContaining('2限 11:10–12:40'), findsOneWidget);
      expect(inCard('数学'), findsOneWidget);
    });

    testWidgets('放学后：显示今日课程已结束', (tester) async {
      await tester.pumpWidget(
        app(courses: mondayCourses, now: DateTime(2026, 12, 14, 19, 0)),
      );
      await tester.pumpAndSettle();
      expect(inCard('今日の授業は終了しました'), findsOneWidget);
      expect(inCard('数学'), findsNothing);
    });

    testWidgets('周末：显示今天没有课程', (tester) async {
      await tester.pumpWidget(
        app(courses: mondayCourses, now: DateTime(2026, 12, 19, 10, 0)),
      );
      await tester.pumpAndSettle();
      expect(inCard('今日は授業がありません'), findsOneWidget);
    });

    testWidgets('无课日：显示今天没有课程', (tester) async {
      await tester.pumpWidget(
        app(courses: mondayCourses, now: DateTime(2026, 12, 15, 10, 0)),
      );
      await tester.pumpAndSettle();
      expect(inCard('今日は授業がありません'), findsOneWidget);
    });

    testWidgets('当天有休讲：跳过该课指向再下一节', (tester) async {
      await tester.pumpWidget(
        app(
          courses: mondayCourses,
          now: DateTime(2026, 12, 14, 8, 0),
          cancelledPeriods: {1},
        ),
      );
      await tester.pumpAndSettle();
      expect(inCardContaining('2限 11:10–12:40'), findsOneWidget);
      expect(inCard('数学'), findsOneWidget);
      expect(inCardContaining('1限 09:30–11:00'), findsNothing);
    });

    testWidgets('教室可靠时显示、不可靠时不显示', (tester) async {
      // 1 限进行中，下一节是 2 限数学（教室 A101 可靠显示）。
      await tester.pumpWidget(
        app(courses: mondayCourses, now: DateTime(2026, 12, 14, 10, 0)),
      );
      await tester.pumpAndSettle();
      expect(inCardContaining('A101'), findsOneWidget);
      // 8:00，下一节是 1 限経済学（教室未解析，不显示教室）。
      await tester.pumpWidget(
        app(courses: mondayCourses, now: DateTime(2026, 12, 14, 8, 0)),
      );
      await tester.pumpAndSettle();
      expect(inCardContaining('1限 09:30–11:00'), findsOneWidget);
      expect(inCardContaining('A101'), findsNothing);
    });
  });
}

// 测试替身（与 widget_test.dart、read_failure_fallback_test.dart 相同定义）。
class MemoryCredentialStore implements CredentialStore {
  MemoryCredentialStore(this.saved);

  factory MemoryCredentialStore.withSavedCredentials() => MemoryCredentialStore(
    PortalCredentials(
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
