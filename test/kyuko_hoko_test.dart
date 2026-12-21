import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/kyuko_hoko.dart';

void main() {
  final now = DateTime(2026, 12, 14);

  group('parseKyukoHoko', () {
    test('data-kyuko 形式：休講・補講・教室を解析する', () {
      const html = '''
<html><body>
<table data-kyuko>
  <tr><th>日付</th><th>時限</th><th>科目</th><th>区分</th><th>教室</th></tr>
  <tr data-date="2026-12-15" data-period="1" data-course="数学" data-kind="休講" data-room="A101" data-teacher="佐藤先生"></tr>
  <tr data-date="12/16" data-period="2" data-course="英語" data-kind="補講"></tr>
</table>
</body></html>
''';
      final result = parseKyukoHoko(html, now: now);
      expect(result.isComplete, isTrue);
      expect(result.skippedRows, 0);
      expect(result.entries.length, 2);
      final first = result.entries[0];
      expect(first.date, DateTime(2026, 12, 15));
      expect(first.period, 1);
      expect(first.courseName, '数学');
      expect(first.kind, KyukoKind.cancelled);
      expect(first.room, 'A101');
      expect(first.teacher, '佐藤先生');
      final second = result.entries[1];
      expect(second.date, DateTime(2026, 12, 16));
      expect(second.period, 2);
      expect(second.courseName, '英語');
      expect(second.kind, KyukoKind.makeup);
      expect(second.room, isNull);
    });

    test('見出し語義の表：列を見出しで特定して解析する', () {
      const html = '''
<html><body>
<table>
  <tr><th>日付</th><th>時限</th><th>科目</th><th>区分</th><th>教室</th></tr>
  <tr><td>12/15（月）</td><td>1限</td><td>数学</td><td>休講</td><td>A101</td></tr>
  <tr><td>2026-12-16</td><td>2</td><td>英語</td><td>補講</td><td></td></tr>
</table>
</body></html>
''';
      final result = parseKyukoHoko(html, now: now);
      expect(result.isComplete, isTrue);
      expect(result.entries.length, 2);
      expect(result.entries[0].date, DateTime(2026, 12, 15));
      expect(result.entries[0].room, 'A101');
      expect(result.entries[1].date, DateTime(2026, 12, 16));
      expect(result.entries[1].kind, KyukoKind.makeup);
      expect(result.entries[1].room, isNull);
    });

    test('対応する構造が無い：不完全として空を返す', () {
      const html = '<html><body><p>休講はありません。</p></body></html>';
      final result = parseKyukoHoko(html, now: now);
      expect(result.entries, isEmpty);
      expect(result.isComplete, isFalse);
    });

    test('必須項目を欠く行：読み飛ばして不完全にする', () {
      const html = '''
<html><body>
<table data-kyuko>
  <tr data-date="2026-12-15" data-period="1" data-course="数学" data-kind="休講"></tr>
  <tr data-date="2026-12-16" data-period="2" data-course="英語"></tr>
</table>
</body></html>
''';
      final result = parseKyukoHoko(html, now: now);
      expect(result.isComplete, isFalse);
      expect(result.skippedRows, 1);
      expect(result.entries.length, 1);
      expect(result.entries[0].courseName, '数学');
    });

    test('不正な時限・日付・区分：読み飛ばす', () {
      const html = '''
<html><body>
<table data-kyuko>
  <tr data-date="2026-12-15" data-period="9" data-course="数学" data-kind="休講"></tr>
  <tr data-date="15日" data-period="1" data-course="英語" data-kind="休講"></tr>
  <tr data-date="2026-12-15" data-period="1" data-course="物理" data-kind="自習"></tr>
  <tr data-date="2026-12-15" data-period="3" data-course="化学" data-kind="補講"></tr>
</table>
</body></html>
''';
      final result = parseKyukoHoko(html, now: now);
      expect(result.isComplete, isFalse);
      expect(result.skippedRows, 3);
      expect(result.entries.length, 1);
      expect(result.entries[0].courseName, '化学');
    });

    test('日付の書式：YYYY-MM-DD / M/D / M月D日 / 曜日付き', () {
      const html = '''
<html><body>
<table data-kyuko>
  <tr data-date="2026-12-15" data-period="1" data-course="数学" data-kind="休講"></tr>
  <tr data-date="12/16" data-period="2" data-course="英語" data-kind="補講"></tr>
  <tr data-date="12月17日" data-period="3" data-course="物理" data-kind="休講"></tr>
  <tr data-date="12/18（金）" data-period="4" data-course="化学" data-kind="補講"></tr>
</table>
</body></html>
''';
      final result = parseKyukoHoko(html, now: now);
      expect(result.isComplete, isTrue);
      expect(result.entries.length, 4);
      expect(result.entries[0].date, DateTime(2026, 12, 15));
      expect(result.entries[1].date, DateTime(2026, 12, 16));
      expect(result.entries[2].date, DateTime(2026, 12, 17));
      expect(result.entries[3].date, DateTime(2026, 12, 18));
    });

    test('年省略の日付：12月取得の翌年1月の補講を当年1月に化けさせない', () {
      // 実在するケース：2026-12 中旬に取得した 2027-01-05 の補講。
      const html = '''
<html><body>
<table data-kyuko>
  <tr data-date="1/5" data-period="5" data-course="市民生活とビジネス" data-kind="補講"></tr>
  <tr data-date="1月12日" data-period="1" data-course="数学" data-kind="休講"></tr>
  <tr data-date="12/20" data-period="2" data-course="英語" data-kind="補講"></tr>
</table>
</body></html>
''';
      final result = parseKyukoHoko(html, now: DateTime(2026, 12, 14));
      expect(result.isComplete, isTrue);
      expect(result.entries[0].date, DateTime(2027, 1, 5));
      expect(result.entries[1].date, DateTime(2027, 1, 12));
      expect(result.entries[2].date, DateTime(2026, 12, 20));
    });

    test('年省略の日付：1月取得の前年12月の休講を翌年12月に化けさせない', () {
      const html = '''
<html><body>
<table data-kyuko>
  <tr data-date="12/20" data-period="2" data-course="英語" data-kind="休講"></tr>
</table>
</body></html>
''';
      final result = parseKyukoHoko(html, now: DateTime(2027, 1, 10));
      expect(result.entries.single.date, DateTime(2026, 12, 20));
    });

    test('年省略の日付：3月取得の4月の補講は同年4月として読む', () {
      const html = '''
<html><body>
<table data-kyuko>
  <tr data-date="4/5" data-period="1" data-course="数学" data-kind="補講"></tr>
</table>
</body></html>
''';
      final result = parseKyukoHoko(html, now: DateTime(2027, 3, 20));
      expect(result.entries.single.date, DateTime(2027, 4, 5));
    });

    test('見出し表が複数ある場合：完全に解析できる表を優先する', () {
      const html = '''
<html><body>
<table>
  <tr><th>日付</th><th>時限</th><th>科目</th><th>区分</th></tr>
  <tr><td>12/15</td><td>1限</td><td>数学</td><td>不明な区分</td></tr>
</table>
<table>
  <tr><th>日付</th><th>時限</th><th>科目</th><th>区分</th></tr>
  <tr><td>12/16</td><td>2限</td><td>英語</td><td>補講</td></tr>
</table>
</body></html>
''';
      final result = parseKyukoHoko(html, now: now);
      expect(result.isComplete, isTrue);
      expect(result.entries.single.courseName, '英語');
    });
  });

  group('KyukoEntry', () {
    test('toJson / tryFromJson の往返', () {
      final entry = KyukoEntry(
        date: DateTime(2026, 12, 15),
        period: 1,
        courseName: '数学',
        kind: KyukoKind.cancelled,
        room: 'A101',
      );
      final restored = KyukoEntry.tryFromJson(entry.toJson());
      expect(restored, isNotNull);
      expect(restored!.key, entry.key);
      expect(restored.room, 'A101');
      expect(restored.teacher, isNull);
    });

    test('tryFromJson は不正な入力で null を返す', () {
      expect(
        KyukoEntry.tryFromJson({
          'date': '2026-13-40',
          'period': 1,
          'courseName': '数学',
          'kind': 'cancelled',
        }),
        isNull,
      );
      expect(
        KyukoEntry.tryFromJson({
          'date': '2026-12-15',
          'period': 9,
          'courseName': '数学',
          'kind': 'cancelled',
        }),
        isNull,
      );
      expect(
        KyukoEntry.tryFromJson({
          'date': '2026-12-15',
          'period': 1,
          'courseName': '',
          'kind': 'cancelled',
        }),
        isNull,
      );
      expect(
        KyukoEntry.tryFromJson({
          'date': '2026-12-15',
          'period': 1,
          'courseName': '数学',
          'kind': '自習',
        }),
        isNull,
      );
      expect(KyukoEntry.tryFromJson('not a map'), isNull);
    });
  });
}
