import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/course_schedule_parser.dart';
import 'package:melos_app/models/week_grid.dart';

void main() {
  const parser = CourseScheduleParser();

  String fixture(String name) =>
      File('test/fixtures/schedules/$name').readAsStringSync();

  test('parses fictional weekday courses and keeps term per row', () {
    final courses = parser.parse(fixture('fictional-week.html'));

    expect(courses, hasLength(3));
    expect(courses[0].name, '架空地域政策学');
    expect(courses[0].room, '架空教室 101');
    expect(courses[0].teacher, '架空担当教員 A');
    expect(courses[0].term, AcademicTerm.first);
    expect(courses[2].term, AcademicTerm.second);
    expect(courses[2].weekday, 1);
    expect(courses[2].period, 1);
  });

  test('parses Saturday as the sixth weekday', () {
    final courses = parser.parse(fixture('fictional-saturday.html'));

    expect(courses, hasLength(1));
    expect(courses.single.weekday, 6);
    expect(courses.single.period, 4);
  });

  test('returns an empty list for a supported empty schedule', () {
    expect(parser.parse(fixture('fictional-empty.html')), isEmpty);
  });

  test('does not mix courses from different terms in the same grid cell', () {
    final courses = parser.parse(fixture('fictional-week.html'));
    final firstTerm = buildWeekGrid(
      courses.where((course) => course.term == AcademicTerm.first).toList(),
    );
    final secondTerm = buildWeekGrid(
      courses.where((course) => course.term == AcademicTerm.second).toList(),
    );

    expect(firstTerm[0][0].map((course) => course.name), ['架空地域政策学']);
    expect(secondTerm[0][0].map((course) => course.name), ['架空プロジェクト実践']);
  });

  test('rejects unsupported markup without exposing page content', () {
    const fictionalUnsupportedPage = '<div>架空の非対応ページ内容</div>';
    expect(
      () => parser.parse(fictionalUnsupportedPage),
      throwsA(
        isA<ScheduleParseException>().having(
          (error) => error.message,
          'message',
          isNot(contains('架空の非対応ページ内容')),
        ),
      ),
    );
  });

  test('rejects invalid schedule coordinates', () {
    expect(
      () => parser.parse('''
        <table data-schedule data-term="first"><tr data-weekday="7" data-period="1">
          <td data-field="course">架空越界课程</td><td data-field="room">架空教室</td>
        </tr></table>
      '''),
      throwsA(isA<ScheduleParseException>()),
    );
  });

  test(
    'rejects an unrecognized row term instead of inheriting the table term',
    () {
      expect(
        () => parser.parse('''
        <table data-schedule data-term="first"><tr data-weekday="1" data-period="1" data-term="unknown">
          <td data-field="course">架空课程</td><td data-field="room">架空教室</td>
        </tr></table>
      '''),
        throwsA(isA<ScheduleParseException>()),
      );
    },
  );

  test(
    'rejects a changed non-empty table instead of reporting it as empty',
    () {
      expect(
        () => parser.parse('''
        <table data-schedule data-term="first">
          <tr><td>架空の変更されたテーブル形式</td></tr>
        </table>
      '''),
        throwsA(isA<ScheduleParseException>()),
      );
    },
  );
}
