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

  // 第 10 轮：门户是表格布局，portlet 的内联 <script> 写在
  // 布局单元格里。解析前不剔除不可见元素时，Element.text
  // 会把脚本源码当正文——真机「出欠状況参照」整屏铺满
  // JavaScript 源码就是这条路径。剔除后单元格只剩真实文本。
  test('strips inline scripts from layout table cells', () {
    const pageWithScript = '''
      <h1>架空の出欠状況</h1>
      <table>
        <tbody>
          <tr>
            <td>架空科目</td>
            <td><script type="text/javascript">
              function doPage(formName, eventName) {
                document.getElementById(formName).submit();
              }
            </script>出席</td>
          </tr>
        </tbody>
      </table>
    ''';

    final content = const PortalContentParser().parse(pageWithScript);

    expect(content.tables.single.rows, [
      ['架空科目', '出席'],
    ]);
    final allText = [
      ...content.headings,
      ...content.paragraphs,
      for (final table in content.tables) ...[
        ...table.headers,
        for (final row in table.rows) ...row,
      ],
    ].join(' ');
    expect(allText, isNot(contains('doPage')));
    expect(allText, isNot(contains('function')));
    expect(allText, isNot(contains('submit')));
  });

  test('strips style and noscript content as well', () {
    const page = '''
      <style>.portlet { color: red; }</style>
      <h1>架空ページ</h1>
      <p>本文です。</p>
      <noscript>JavaScriptを有効にしてください</noscript>
      <table><tbody><tr><td>架空データ</td></tr></tbody></table>
    ''';

    final content = const PortalContentParser().parse(page);

    expect(content.paragraphs, ['本文です。']);
    final allText = [
      ...content.headings,
      ...content.paragraphs,
      for (final table in content.tables)
        for (final row in table.rows) ...row,
    ].join(' ');
    expect(allText, isNot(contains('color')));
    expect(allText, isNot(contains('JavaScriptを有効にしてください')));
  });

  test('does not treat a page heading alone as parsed content', () {
    expect(
      () => const PortalContentParser().parse('<h1>架空ページ見出し</h1>'),
      throwsA(isA<PortalContentParseException>()),
    );
  });
}
