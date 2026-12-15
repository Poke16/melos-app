import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/portal_content_parser.dart';

void main() {
  test('parses semantic headings, paragraphs, and table rows', () {
    const fictionalPage = '''
      <h1>架空の出欠状況</h1>
      <p>これはテスト用の架空データです。</p>
      <table>
        <thead><tr><th>科目</th><th>状況</th></tr></thead>
        <tbody><tr><th>架空科目</th><td>出席</td></tr></tbody>
      </table>
    ''';

    final content = const PortalContentParser().parse(fictionalPage);

    expect(content.headings, ['架空の出欠状況']);
    expect(content.paragraphs, ['これはテスト用の架空データです。']);
    expect(content.tables.single.headers, ['科目', '状況']);
    expect(content.tables.single.rows, [
      ['架空科目', '出席'],
    ]);
  });

  test(
    'parses the fictional portal notice table by its date and title columns',
    () {
      const fictionalNotices = '''
      <table>
        <thead>
          <tr><th>掲示日</th><th>タイトル</th><th>返信/未読</th><th>種類</th>
            <th>連絡先</th><th>氏名</th><th>掲示期間</th></tr>
        </thead>
        <tbody>
          <tr><td>2026/04/01 09:00:00</td><td>架空のお知らせ</td><td>0/0</td>
            <td>架空区分</td><td>架空窓口</td><td>架空担当者</td><td>架空期間</td></tr>
        </tbody>
      </table>
    ''';

      final notices = const PortalNoticeParser().parse(fictionalNotices);

      expect(notices, hasLength(1));
      expect(notices.single.title, '架空のお知らせ');
      expect(notices.single.date, '2026/04/01 09:00:00');
      expect(notices.single.summary, contains('0/0'));
      expect(notices.single.summary, isNot(contains('架空担当者')));
    },
  );

  test(
    'rejects unsupported or incomplete pages without returning stale data',
    () {
      expect(
        () => const PortalNoticeParser().parse('<div>架空のお知らせ</div>'),
        throwsA(isA<PortalContentParseException>()),
      );
      expect(
        () => const PortalNoticeParser().parse('''
        <table><tr><th>掲示日</th><th>タイトル</th></tr>
          <tr><td>日付不明</td><td>架空のお知らせ</td></tr></table>
      '''),
        throwsA(isA<PortalContentParseException>()),
      );
    },
  );

  test('recognizes a supported notice table with no entries as empty', () {
    expect(
      const PortalNoticeParser().parse('''
        <table><tr><th>掲示日</th><th>タイトル</th></tr></table>
      '''),
      isEmpty,
    );
  });

  test(
    'prefers the explicit notice table over an earlier heuristic match',
    () {
      // 主文書（連結 HTML の前半）にある「日付＋タイトル」形の別表が
      // 先に来ても、見出し明示の通知表（iframe 側）を取り違えない。
      const concatenated = '''
      <table>
        <tr><td>2026/04/02</td><td>架空の別ポータル情報</td></tr>
        <tr><td>2026/04/03</td><td>架空の別ポータル情報2</td></tr>
      </table>
      <table>
        <thead><tr><th>掲示日</th><th>タイトル</th></tr></thead>
        <tbody><tr><td>2026/04/01</td><td>架空の本物のお知らせ</td></tr></tbody>
      </table>
    ''';

      final notices = const PortalNoticeParser().parse(concatenated);

      expect(notices, hasLength(1));
      expect(notices.single.title, '架空の本物のお知らせ');
    },
  );

  test('falls through to a later valid table when the first candidate breaks', () {
    const concatenated = '''
      <table>
        <thead><tr><th>掲示日</th><th>タイトル</th></tr></thead>
        <tbody><tr><td>日付不明</td><td>架空の壊れた表</td></tr></tbody>
      </table>
      <table>
        <thead><tr><th>掲示日</th><th>タイトル</th></tr></thead>
        <tbody><tr><td>2026/04/01</td><td>架空の正常なお知らせ</td></tr></tbody>
      </table>
    ''';

    final notices = const PortalNoticeParser().parse(concatenated);

    expect(notices, hasLength(1));
    expect(notices.single.title, '架空の正常なお知らせ');
  });

  test('includes the first row of a headerless notice table as data', () {
    const headerless = '''
      <table>
        <tr><td>2026/04/01</td><td>架空の一件目のお知らせ</td></tr>
        <tr><td>2026/04/02</td><td>架空の二件目のお知らせ</td></tr>
      </table>
    ''';

    final notices = const PortalNoticeParser().parse(headerless);

    expect(notices, hasLength(2));
    expect(notices.first.title, '架空の一件目のお知らせ');
    expect(notices.last.title, '架空の二件目のお知らせ');
  });

  test('still skips a non-data first row in a headerless table', () {
    const headerlessWithCaptionRow = '''
      <table>
        <tr><td>お知らせ</td><td>一覧</td></tr>
        <tr><td>2026/04/01</td><td>架空のお知らせ</td></tr>
      </table>
    ''';

    final notices = const PortalNoticeParser().parse(headerlessWithCaptionRow);

    expect(notices, hasLength(1));
    expect(notices.single.title, '架空のお知らせ');
  });

  test('does not treat a page heading alone as parsed content', () {
    expect(
      () => const PortalContentParser().parse('<h1>架空ページ見出し</h1>'),
      throwsA(isA<PortalContentParseException>()),
    );
  });
}
