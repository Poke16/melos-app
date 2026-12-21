import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

class PortalContentParseException implements Exception {
  const PortalContentParseException(this.message);

  final String message;
}

class PortalContent {
  const PortalContent({
    required this.headings,
    required this.paragraphs,
    required this.tables,
  });

  final List<String> headings;
  final List<String> paragraphs;
  final List<PortalTable> tables;
}

class PortalTable {
  const PortalTable({required this.headers, required this.rows});

  final List<String> headers;
  final List<List<String>> rows;
}

/// 解析前要整体剔除的不可见元素（第 10 轮）：script/style 等
/// 的文本内容不是页面正文。门户是表格布局，portlet 的内联
/// <script> 写在布局 <td> 里，旧实现不剔除时 Element.text 会
/// 把脚本源码当单元格正文拼出来——真机「出欠状況参照」整屏
/// 铺满 JavaScript 源码就是这条路径（诊断报告症状 5）。
/// 解析入口统一剔除，所有走本解析器的只读功能页共同受益。
const _nonContentTags =
    'script,style,noscript,template,iframe,frame,link,meta,base,svg,head';

void stripNonContentElements(Document document) {
  for (final element in document.querySelectorAll(_nonContentTags)) {
    element.remove();
  }
}

class PortalContentParser {
  const PortalContentParser();

  PortalContent parse(String html) {
    final document = html_parser.parse(html);
    stripNonContentElements(document);
    final headings = _texts(document.querySelectorAll('h1,h2,h3'));
    final paragraphs = _texts(document.querySelectorAll('p'));
    final tables = document
        .querySelectorAll('table')
        .map(_table)
        .where((table) => table.rows.isNotEmpty)
        .toList();
    if (paragraphs.isEmpty && tables.isEmpty) {
      throw const PortalContentParseException(
        'The page has no supported semantic content.',
      );
    }
    return PortalContent(
      headings: List.unmodifiable(headings),
      paragraphs: List.unmodifiable(paragraphs),
      tables: List.unmodifiable(tables),
    );
  }

  PortalTable _table(Element table) {
    var headerElements = table.querySelectorAll('thead th');
    Element? headerRow;
    if (headerElements.isEmpty) {
      for (final row in table.querySelectorAll('tr')) {
        if (row.querySelector('th') != null) {
          headerRow = row;
          break;
        }
      }
      if (headerRow != null) {
        headerElements = headerRow.querySelectorAll('th');
      }
    } else {
      headerRow = table.querySelector('thead tr');
    }
    final headers = _texts(headerElements);
    final rows = <List<String>>[];
    for (final row in table.querySelectorAll('tr')) {
      if (identical(row, headerRow)) continue;
      final cells = _texts(row.querySelectorAll('th,td'));
      if (cells.isNotEmpty) rows.add(List.unmodifiable(cells));
    }
    return PortalTable(
      headers: List.unmodifiable(headers),
      rows: List.unmodifiable(rows),
    );
  }

  List<String> _texts(Iterable<Element> elements) => elements
      .map((element) => element.text.replaceAll(RegExp(r'\s+'), ' ').trim())
      .where((text) => text.isNotEmpty)
      .toList();
}

// 原生通知功能已按裴哥 2026-12-16 拍板删除：第 10 轮移除了
// PortalNotice / PortalNoticeParser（原生通知页、通知后台抓取
// 与首页通知卡片一并下线，lib 内再无调用方）。门户原页面的
// お知らせ仍可从「すべて」打开（只读功能走 PortalContentParser
// 原生重排），不受影响。提取脚本的 notices 目标作为脚本库
// 能力保留（js_checks 钉着其行为），app 侧不再调用。
