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

class PortalNotice {
  const PortalNotice({
    required this.title,
    required this.date,
    required this.summary,
  });

  final String title;
  final String date;
  final String summary;
}

class PortalContentParser {
  const PortalContentParser();

  PortalContent parse(String html) {
    final document = html_parser.parse(html);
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
    if (headerElements.isEmpty) {
      final firstRow = table.querySelector('tr');
      if (firstRow?.querySelector('th') != null) {
        headerElements = firstRow!.querySelectorAll('th');
      }
    }
    final headers = _texts(headerElements);
    final rows = <List<String>>[];
    for (final row in table.querySelectorAll('tr')) {
      if (row.querySelector('th') != null) continue;
      final cells = _texts(row.querySelectorAll('td'));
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

class PortalNoticeParser {
  const PortalNoticeParser();

  List<PortalNotice> parse(String html) {
    final document = html_parser.parse(html);
    final articles = document.querySelectorAll('article');
    if (articles.isEmpty) {
      throw const PortalContentParseException(
        'No supported notice articles were found.',
      );
    }

    final notices = <PortalNotice>[];
    for (final article in articles) {
      final title = _text(article.querySelector('h1,h2,h3'));
      final dateElement = article.querySelector('time');
      final date = dateElement?.attributes['datetime'] ?? _text(dateElement);
      final summary = _text(article.querySelector('p'));
      if (title.isEmpty || date.isEmpty || summary.isEmpty) {
        throw const PortalContentParseException(
          'A notice is missing its title, date, or summary.',
        );
      }
      notices.add(PortalNotice(title: title, date: date, summary: summary));
    }
    return List.unmodifiable(notices);
  }

  String _text(Element? element) =>
      element?.text.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';
}
