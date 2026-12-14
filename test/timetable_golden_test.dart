// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:melos_app/main.dart';
import 'package:melos_app/models/week_grid.dart';
import 'package:melos_app/services/portal_auth.dart';

void main() {
  testWidgets('fictional timetable renders term-specific course details', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MelosApp(
        credentialStore: _SavedCredentials(),
        rememberPasswordStore: RememberPasswordStore(MemorySecureValueStore()),
        now: DateTime(2026, 12, 13),
        enableStartupSilentLogin: false,
        initialCourses: const [
          CourseEntry(
            weekday: 1,
            period: 1,
            name: '架空地域政策学',
            room: '架空教室 101',
            teacher: '架空担当教員 A',
          ),
          CourseEntry(
            weekday: 1,
            period: 1,
            name: '架空統計入門',
            room: '架空教室 202',
            teacher: '架空担当教員 B',
          ),
          CourseEntry(
            weekday: 3,
            period: 2,
            name: '架空データ分析演習',
            room: '架空教室 303',
            teacher: '架空担当教員 C',
          ),
          CourseEntry(
            weekday: 6,
            period: 4,
            name: '架空土曜演習',
            room: '架空教室 404',
            teacher: '架空担当教員 D',
          ),
          CourseEntry(
            weekday: 5,
            period: 2,
            name: '架空地域における持続可能な観光計画のための政策分析演習',
            room: '架空教室 707',
            teacher: '架空担当教員 G',
          ),
          CourseEntry(
            weekday: 1,
            period: 1,
            name: '架空プロジェクト実践',
            room: '架空教室 505',
            teacher: '架空担当教員 E',
            term: AcademicTerm.second,
          ),
          CourseEntry(
            weekday: 4,
            period: 3,
            name: '架空地域調査法',
            room: '架空教室 606',
            teacher: '架空担当教員 F',
            term: AcademicTerm.second,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('時間割').last);
    await tester.pumpAndSettle();

    if (academicTermForDate(DateTime.now()) == AcademicTerm.second) {
      expect(find.text('架空プロジェクト実践'), findsOneWidget);
      await tester.tap(find.text('前期'));
      await tester.pumpAndSettle();
    }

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

class _SavedCredentials implements CredentialStore {
  @override
  Future<PortalCredentials?> read() async => const PortalCredentials(
    username: 'fictional-student',
    password: 'fictional-password',
  );

  @override
  Future<void> delete() async {}

  @override
  Future<void> write(PortalCredentials credentials) async {}
}
