import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/class_change_notice.dart';
import 'package:melos_app/models/week_grid.dart';

/// 第 9 轮补充⑦②：授業変更流水数据层——规范化关联键、
/// 流水明细表解析、叠加开关语义。
void main() {
  group('normalizeJapaneseCourseKey', () {
    test('波浪号两种表记同键（U+301C 与 U+FF5E）', () {
      expect(
        normalizeJapaneseCourseKey('経済〜入門'),
        normalizeJapaneseCourseKey('経済～入門'),
      );
    });

    test('全角 ASCII 转半角、空白全去除', () {
      expect(normalizeJapaneseCourseKey(' ＡＢＣ　入門 '), 'ABC入門');
    });

    test('半角片假名转全角（浊点合成）', () {
      expect(normalizeJapaneseCourseKey('ﾏｸﾛ経済'), 'マクロ経済');
      expect(normalizeJapaneseCourseKey('ｶﾞｲﾀﾞﾝｽ'), 'ガイダンス');
    });
  });

  group('parseClassChangeNotices', () {
    final now = DateTime(2026, 12, 16);
    const html = '''
      <table>
        <tr><th>日付</th><th>曜限</th><th>科目名</th><th>担当教員</th><th>区分</th><th>備考</th></tr>
        <tr><td>2026/12/21</td><td>月3</td><td>経済史</td><td>架空教員A</td><td>休講</td><td>都合により</td></tr>
        <tr><td>2026/12/22</td><td>火曜2限</td><td>市場の経済学</td><td>架空教員B</td><td>教室変更</td><td>64Aへ変更</td></tr>
        <tr><td>2027/1/5</td><td>月5</td><td>市民生活とビジネス</td><td>架空教員C</td><td>補講</td><td></td></tr>
      </table>
    ''';

    test('列序按参考解析：区分归类、教員・備考保留', () {
      final result = parseClassChangeNotices(html, now: now);
      expect(result.isComplete, isTrue);
      expect(result.notices, hasLength(3));
      final cancelled = result.notices[0];
      expect(cancelled.kind, ClassChangeKind.cancelled);
      expect(cancelled.weekday, 1);
      expect(cancelled.period, 3);
      expect(cancelled.teacher, '架空教員A');
      expect(cancelled.note, '都合により');
      expect(result.notices[1].kind, ClassChangeKind.roomChange);
      expect(result.notices[1].weekday, 2);
      expect(result.notices[1].period, 2);
      expect(result.notices[2].kind, ClassChangeKind.makeup);
      expect(result.notices[2].note, isNull);
    });

    test('关联键 = 日期 + 节次 + 规范化课程名', () {
      final result = parseClassChangeNotices(html, now: now);
      expect(
        result.notices[0].associationKey,
        '2026-12-21|3|${normalizeJapaneseCourseKey('経済史')}',
      );
    });

    test('対応する表が無い場合は isComplete=false', () {
      final result = parseClassChangeNotices('<div>無関係</div>', now: now);
      expect(result.isComplete, isFalse);
      expect(result.notices, isEmpty);
    });
  });

  group('applyClassChangeNotices（叠加开关）', () {
    const courses = [
      CourseEntry(
        weekday: 1,
        period: 3,
        name: '経済〜史',
        room: null,
        term: AcademicTerm.second,
      ),
      CourseEntry(
        weekday: 2,
        period: 2,
        name: '市場の経済学',
        room: null,
        term: AcademicTerm.second,
      ),
    ];
    final notices = [
      ClassChangeNotice(
        date: DateTime(2026, 12, 21),
        weekday: 1,
        period: 3,
        courseName: '経済～史',
        kindLabel: '休講',
        kind: ClassChangeKind.cancelled,
      ),
    ];

    test('默认关闭：原样返回（真实结构未验前不生效）', () {
      expect(kClassChangeOverlayEnabled, isFalse);
      expect(applyClassChangeNotices(courses, notices), hasLength(2));
    });

    test('显式启用：休講按规范化键移除对应格，波浪号表记差异不影响关联', () {
      final applied = applyClassChangeNotices(courses, notices, enabled: true);
      expect(applied, hasLength(1));
      expect(applied.single.name, '市場の経済学');
    });
  });
}
