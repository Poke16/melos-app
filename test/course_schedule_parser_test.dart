import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/course_schedule_parser.dart';
import 'package:melos_app/models/week_grid.dart';

void main() {
  const parser = CourseScheduleParser();

  String fixture(String name) =>
      File('test/fixtures/schedules/$name').readAsStringSync();

  test('parses a real-table layout with th period headings', () {
    final schedule = parser.parseSchedule(fixture('fictional-week.html'));
    final courses = schedule.courses;

    expect(schedule.term, AcademicTerm.first);
    expect(courses, hasLength(2));
    expect(courses[0].name, '架空地域政策学');
    expect(courses[0].room, isNull);
    expect(courses[0].teacher, '架空担当教員 A');
    expect(courses[0].term, AcademicTerm.first);
    expect(courses[1].weekday, 3);
    expect(courses[1].period, 2);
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

  test('reads the selected term and does not infer a room', () {
    const fictionalSecondTerm = '''
      <label><input type="radio" name="term" value="前期">前期</label>
      <label><input type="radio" name="term" value="後期" checked>後期</label>
      <table>
        <tr><th>時限</th><th>月</th><th>火</th><th>水</th><th>木</th><th>金</th><th>土</th></tr>
        <tr><th>1限</th><td>54321<br>架空後期科目<br>架空担当教員 B</td>
          <td>未登録</td><td>未登録</td><td>未登録</td><td>未登録</td><td>未登録</td></tr>
      </table>
    ''';

    final schedule = parser.parseSchedule(fictionalSecondTerm);

    expect(schedule.term, AcademicTerm.second);
    expect(schedule.courses.single.term, AcademicTerm.second);
    expect(schedule.courses.single.room, isNull);
  });

  test('parses a table whose period headings are td cells', () {
    // 第 12 轮：真实门户的时段格在无障碍树里暴露为普通
    // cell（疑似 td 而非 th），星期表头是「月曜日」全称。
    // 旧口径只认 th 时段格会整表不命中、逐行也定位不到
    // 节次格。数据全为虚构。
    const fictionalTdPeriods = '''
      <label><input type="radio" name="term" value="前期">前期</label>
      <label><input type="radio" name="term" value="後期" checked>後期</label>
      <table>
        <tr><td></td><td>月曜日</td><td>火曜日</td><td>水曜日</td><td>木曜日</td><td>金曜日</td><td>土曜日</td></tr>
        <tr><td>1限</td><td>98765<br>架空Td科目<br>架空担当教員 C</td>
          <td>未登録</td><td>未登録</td><td>未登録</td><td>未登録</td><td>未登録</td></tr>
        <tr><td>2限</td><td>未登録</td><td>未登録</td>
          <td>87654<br>架空Td水曜科目<br>架空担当教員 D</td>
          <td>未登録</td><td>未登録</td><td>未登録</td></tr>
      </table>
    ''';

    final schedule = parser.parseSchedule(fictionalTdPeriods);

    expect(schedule.term, AcademicTerm.second);
    expect(schedule.courses, hasLength(2));
    expect(schedule.courses[0].name, '架空Td科目');
    expect(schedule.courses[0].weekday, 1);
    expect(schedule.courses[0].period, 1);
    expect(schedule.courses[0].teacher, '架空担当教員 C');
    expect(schedule.courses[1].name, '架空Td水曜科目');
    expect(schedule.courses[1].weekday, 3);
    expect(schedule.courses[1].period, 2);
  });

  test('prefers the later schedule table in concatenated documents', () {
    // 取得 HTML は主文書＋対象 iframe の連結。主文書側の週間
    // スケジュール表が先に一致しても、後方の対象表を採る。
    const concatenated = '''
      <label><input type="radio" name="term" value="前期" checked>前期</label>
      <table>
        <tr><th>時限</th><th>月</th><th>火</th><th>水</th><th>木</th><th>金</th><th>土</th></tr>
        <tr><th>1限</th><td>11111<br>架空メイン科目<br>架空担当教員 M</td>
          <td>未登録</td><td>未登録</td><td>未登録</td><td>未登録</td><td>未登録</td></tr>
      </table>
      <table>
        <tr><th>時限</th><th>月</th><th>火</th><th>水</th><th>木</th><th>金</th><th>土</th></tr>
        <tr><th>2限</th><td>未登録</td><td>22222<br>架空対象科目<br>架空担当教員 T</td>
          <td>未登録</td><td>未登録</td><td>未登録</td><td>未登録</td></tr>
      </table>
    ''';

    final courses = parser.parse(concatenated);

    expect(courses, hasLength(1));
    expect(courses.single.name, '架空対象科目');
    expect(courses.single.weekday, 2);
    expect(courses.single.period, 2);
  });

  test('uses the supplied term instead of serialized selected state', () {
    final schedule = parser.parseSchedule(
      fixture('fictional-week.html'),
      term: AcademicTerm.second,
    );

    expect(schedule.term, AcademicTerm.second);
    expect(
      schedule.courses.every((course) => course.term == AcademicTerm.second),
      isTrue,
    );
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
        <label><input type="radio" value="前期" checked>前期</label>
        <table>
          <tr><th>時限</th><th>月</th><th>火</th><th>水</th><th>木</th><th>金</th><th>土</th></tr>
          <tr><th>1限</th><td>未登録</td><td>未登録</td><td>未登録</td><td>未登録</td><td>未登録</td><td>未登録</td></tr>
          <tr><th>7限</th><td>架空の不正データ</td></tr>
        </table>
      '''),
      throwsA(isA<ScheduleParseException>()),
    );
  });

  test(
    'rejects a changed non-empty table instead of reporting it as empty',
    () {
      expect(
        () => parser.parse('''
        <label><input type="radio" value="前期" checked>前期</label>
        <table>
          <tr><th>時限</th><th>月</th><th>火</th><th>水</th><th>木</th><th>金</th><th>土</th></tr>
          <tr><th>1限</th><td>未登録</td><td>未登録</td><td>未登録</td><td>未登録</td><td>未登録</td><td>未登録</td></tr>
          <tr><td>架空の変更された形式</td></tr>
        </table>
      '''),
        throwsA(isA<ScheduleParseException>()),
      );
    },
  );

  test('accepts 第N限, N時限 and full-width period headings', () {
    String page(String heading) => '''
        <label><input type="radio" value="前期" checked>前期</label>
        <table>
          <tr><th>時限</th><th>月</th><th>火</th><th>水</th><th>木</th><th>金</th><th>土</th></tr>
          <tr><th>$heading</th><td>12345<br>架空科目<br>架空担当教員</td>
            <td>未登録</td><td>未登録</td><td>未登録</td><td>未登録</td><td>未登録</td></tr>
        </table>
      ''';

    for (final heading in ['第1限', '1時限', '第2時限', '１限', '２限']) {
      final courses = parser.parse(page(heading));
      expect(courses, hasLength(1), reason: heading);
      expect(courses.single.name, '架空科目', reason: heading);
    }
    expect(parser.parse(page('第2時限')).single.period, 2);
    expect(parser.parse(page('２限')).single.period, 2);
  });

  test('uses the academic term implied by the current date', () {
    expect(academicTermForDate(DateTime(2026, 4)), AcademicTerm.first);
    expect(academicTermForDate(DateTime(2026, 9)), AcademicTerm.first);
    expect(academicTermForDate(DateTime(2026, 10)), AcademicTerm.second);
    expect(academicTermForDate(DateTime(2027, 3)), AcademicTerm.second);
  });
}
