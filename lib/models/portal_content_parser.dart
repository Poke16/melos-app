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

class PortalNoticeParser {
  const PortalNoticeParser();

  List<PortalNotice> parse(String html) {
    final document = html_parser.parse(html);
    // 取得 HTML は主文書＋対象 iframe の連結であり、主文書側の別表
    // （情報ポータル等）が先に一致すると通知を取り違える。候補表を
    // すべて集め、(1) 日付・タイトル見出しが明示された表を推測一致の
    // 表より優先、(2) 同格では文書の後方（対象 iframe 側）を優先して
    // 試し、行構造まで完全に解析できた最初の候補を採用する。
    final candidates = <({int rank, int position, Element table})>[];
    final tables = document.querySelectorAll('table');
    for (var position = 0; position < tables.length; position++) {
      final rank = _candidateRank(tables[position]);
      if (rank != null) {
        candidates.add((rank: rank, position: position, table: tables[position]));
      }
    }
    candidates.sort((a, b) {
      final byRank = b.rank.compareTo(a.rank);
      return byRank != 0 ? byRank : b.position.compareTo(a.position);
    });
    PortalContentParseException? failure;
    for (final candidate in candidates) {
      try {
        return _parseTable(candidate.table);
      } on PortalContentParseException catch (error) {
        failure ??= error;
      }
    }
    if (failure != null) throw failure;
    throw const PortalContentParseException(
      'No supported notice table was found.',
    );
  }

  /// 通知表らしさの格付け。2 = 先頭行に日付・タイトルの見出しが明示、
  /// 1 = データ行が「日付＋タイトル」形に一致するだけの推測、
  /// null = 候補外。
  int? _candidateRank(Element table) {
    final rows = table.querySelectorAll('tr');
    if (rows.isEmpty) return null;
    final headerCells = _texts(_cells(rows.first));
    if (_headerIndex(headerCells, _isDateHeader) != null &&
        _headerIndex(headerCells, _isTitleHeader) != null) {
      return 2;
    }
    final hasDateTitleRow = rows.skip(1).any((row) {
      final cells = _texts(_cells(row));
      return cells.length >= 2 &&
          _datePattern.hasMatch(cells.first) &&
          cells[1].isNotEmpty;
    });
    return hasDateTitleRow ? 1 : null;
  }

  List<PortalNotice> _parseTable(Element table) {
    final rows = table.querySelectorAll('tr');
    final headerCells = _texts(_cells(rows.first));
    var dateIndex = _headerIndex(headerCells, _isDateHeader);
    var titleIndex = _headerIndex(headerCells, _isTitleHeader);
    final hasExplicitHeader = dateIndex != null && titleIndex != null;
    if (dateIndex == null || titleIndex == null) {
      dateIndex = 0;
      titleIndex = 1;
    }

    // 見出し行が明示されていない表（推測一致の候補）では、先頭行が
    // 見出しではなくデータ行そのもののことがある。先頭行が
    // 「日付＋タイトル」の形をしていればデータとして含める
    // （以前は無条件に読み飛ばし、1 件目のお知らせが消えていた）。
    Iterable<Element> bodyRows = rows.skip(1);
    if (!hasExplicitHeader) {
      final firstCells = _texts(_cells(rows.first));
      if (firstCells.length > titleIndex &&
          _datePattern.hasMatch(firstCells[dateIndex]) &&
          firstCells[titleIndex].isNotEmpty) {
        bodyRows = rows;
      }
    }

    final notices = <PortalNotice>[];
    for (final row in bodyRows) {
      final cells = _texts(_cells(row));
      if (cells.isEmpty || cells.every((cell) => cell.isEmpty)) continue;
      if (dateIndex >= cells.length || titleIndex >= cells.length) {
        throw const PortalContentParseException(
          'A notice row does not match the supported table structure.',
        );
      }
      final date = cells[dateIndex];
      final title = cells[titleIndex];
      if (!_datePattern.hasMatch(date) || title.isEmpty) {
        throw const PortalContentParseException(
          'A notice is missing its date or title.',
        );
      }
      final summary = <String>[];
      for (var index = 0; index < cells.length; index++) {
        if (index == dateIndex ||
            index == titleIndex ||
            (index < headerCells.length &&
                _isPersonalHeader(headerCells[index]))) {
          continue;
        }
        if (cells[index].isNotEmpty) summary.add(cells[index]);
      }
      notices.add(
        PortalNotice(title: title, date: date, summary: summary.join(' · ')),
      );
    }
    return List.unmodifiable(notices);
  }

  static final _datePattern = RegExp(r'^\d{4}[/-]\d{1,2}[/-]\d{1,2}');

  List<Element> _cells(Element row) => row.querySelectorAll('th,td').toList();

  List<String> _texts(Iterable<Element> elements) => elements
      .map((element) => element.text.replaceAll(RegExp(r'\s+'), ' ').trim())
      .toList();

  int? _headerIndex(
    List<String> headers,
    bool Function(String header) matches,
  ) {
    final index = headers.indexWhere(matches);
    return index < 0 ? null : index;
  }

  bool _isDateHeader(String value) =>
      value.contains('日付') ||
      value.contains('掲載日') ||
      value.contains('公開日') ||
      value.contains('掲示日') ||
      value.contains('投稿日') ||
      value.toLowerCase().contains('date');

  bool _isTitleHeader(String value) =>
      value.contains('タイトル') ||
      value.contains('件名') ||
      value.contains('表題') ||
      value.contains('標題') ||
      value.toLowerCase().contains('title');

  bool _isPersonalHeader(String value) =>
      value.contains('氏名') || value.contains('連絡') || value.contains('名前');
}
