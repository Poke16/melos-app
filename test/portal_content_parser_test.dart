import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/portal_content_parser.dart';

void main() {
  test('parses semantic headings, paragraphs, and table rows', () {
    const fictionalPage = '''
      <h1>架空の出欠状況</h1>
      <p>これはテスト用の架空データです。</p>
      <table>
        <thead><tr><th>科目</th><th>状況</th></tr></thead>
        <tbody><tr><td>架空科目</td><td>出席</td></tr></tbody>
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

  test('parses fictional notice articles with all required fields', () {
    const fictionalNotices = '''
      <article>
        <h2>架空のお知らせ</h2>
        <time datetime="2026-04-01">2026年4月1日</time>
        <p>このお知らせはテスト用の架空データです。</p>
      </article>
    ''';

    final notices = const PortalNoticeParser().parse(fictionalNotices);

    expect(notices, hasLength(1));
    expect(notices.single.title, '架空のお知らせ');
    expect(notices.single.date, '2026-04-01');
    expect(notices.single.summary, 'このお知らせはテスト用の架空データです。');
  });

  test(
    'rejects unsupported or incomplete pages without returning stale data',
    () {
      expect(
        () => const PortalNoticeParser().parse('<div>架空のお知らせ</div>'),
        throwsA(isA<PortalContentParseException>()),
      );
      expect(
        () => const PortalNoticeParser().parse('''
        <article><h2>架空のお知らせ</h2><p>缺少日期的虚构通知。</p></article>
      '''),
        throwsA(isA<PortalContentParseException>()),
      );
    },
  );

  test('does not treat a page heading alone as parsed content', () {
    expect(
      () => const PortalContentParser().parse('<h1>架空ページ見出し</h1>'),
      throwsA(isA<PortalContentParseException>()),
    );
  });
}
