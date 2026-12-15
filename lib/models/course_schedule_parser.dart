import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import 'week_grid.dart';

class ScheduleParseException implements Exception {
  const ScheduleParseException(this.message);

  final String message;

  @override
  String toString() => 'ScheduleParseException: $message';
}

class ParsedCourseSchedule {
  const ParsedCourseSchedule({required this.term, required this.courses});

  final AcademicTerm term;
  final List<CourseEntry> courses;
}

class CourseScheduleParser {
  const CourseScheduleParser();

  List<CourseEntry> parse(String html) => parseSchedule(html).courses;

  ParsedCourseSchedule parseSchedule(String html, {AcademicTerm? term}) {
    final document = html_parser.parse(html);
    final table = document.querySelectorAll('table').where(_isScheduleTable);
    if (table.isEmpty) {
      throw const ScheduleParseException('No supported schedule table found.');
    }

    final resolvedTerm = term ?? _selectedTerm(document);
    if (resolvedTerm == null) {
      throw const ScheduleParseException(
        'The selected schedule term could not be determined.',
      );
    }
    // 取得 HTML は主文書＋対象 iframe の連結で、主文書側にも週間
    // スケジュール等の「曜日見出し＋時限行」を満たす表がありうる。
    // 対象 iframe は連結の後方にあるため、一致した表のうち最後の
    // ものを採る（通知パーサの選表と同じ規約）。対象表が壊れて
    // いれば従来どおり例外で響く失敗にし、別表へ静かに切り替えない。
    final scheduleTable = table.last;
    final weekdayColumns = _weekdayColumns(scheduleTable);
    final courses = <CourseEntry>[];

    for (final row in scheduleTable.querySelectorAll('tr')) {
      final cells = _cells(row);
      if (cells.isEmpty || _weekdayColumnsForCells(cells) != null) continue;

      final periodIndex = cells.indexWhere(
        (cell) => cell.localName == 'th' && _periodNumber(cell.text) != null,
      );
      if (periodIndex < 0) {
        final allText = cells.map((cell) => cell.text.trim()).join();
        if (allText.isNotEmpty) {
          throw const ScheduleParseException(
            'Schedule row does not match the supported structure.',
          );
        }
        continue;
      }

      final period = _periodNumber(cells[periodIndex].text);
      if (period == null || period < 1 || period > kPeriods) {
        throw const ScheduleParseException(
          'Schedule row has an invalid period.',
        );
      }
      for (final entry in weekdayColumns.entries) {
        if (entry.key < 0 || entry.key >= cells.length) continue;
        final cell = cells[entry.key];
        if (cell.localName != 'td') continue;
        final lines = _cellLines(cell);
        if (lines.isEmpty || lines.first == '未登録') continue;

        final courseLines = List<String>.of(lines);
        if (RegExp(r'^\d{5}$').hasMatch(courseLines.first)) {
          courseLines.removeAt(0);
        } else {
          courseLines[0] = courseLines[0].replaceFirst(
            RegExp(r'^\d{5}\s*'),
            '',
          );
        }
        courseLines.removeWhere((line) => line.isEmpty || line == '未登録');
        if (courseLines.isEmpty) continue;

        courses.add(
          CourseEntry(
            weekday: entry.value,
            period: period,
            name: courseLines.first,
            room: null,
            teacher: courseLines.length > 1 ? courseLines[1] : null,
            term: resolvedTerm,
          ),
        );
      }
    }

    return ParsedCourseSchedule(
      term: resolvedTerm,
      courses: List.unmodifiable(courses),
    );
  }

  bool _isScheduleTable(Element table) {
    final rows = table.querySelectorAll('tr');
    final hasWeekdays = rows.any(
      (row) => _weekdayColumnsForCells(_cells(row))?.length == kWeekdays,
    );
    final hasPeriodRows = rows.any(
      (row) => _cells(row).any(
        (cell) => cell.localName == 'th' && _periodNumber(cell.text) != null,
      ),
    );
    return hasWeekdays && hasPeriodRows;
  }

  Map<int, int>? _weekdayColumnsForCells(List<Element> cells) {
    final columns = <int, int>{};
    for (var index = 0; index < cells.length; index++) {
      final weekday = _weekdayNumber(cells[index].text);
      if (weekday != null) columns[index] = weekday;
    }
    return columns.length == kWeekdays ? columns : null;
  }

  Map<int, int> _weekdayColumns(Element table) {
    for (final row in table.querySelectorAll('tr')) {
      final columns = _weekdayColumnsForCells(_cells(row));
      if (columns != null) return columns;
    }
    throw const ScheduleParseException(
      'Schedule weekday headings are missing.',
    );
  }

  List<Element> _cells(Element row) => row.children
      .where((cell) => cell.localName == 'th' || cell.localName == 'td')
      .toList();

  int? _weekdayNumber(String value) {
    final normalized = value.replaceAll(RegExp(r'\s+'), '');
    if (normalized.isEmpty) return null;
    return switch (normalized[0]) {
      '月' => 1,
      '火' => 2,
      '水' => 3,
      '木' => 4,
      '金' => 5,
      '土' => 6,
      _ => null,
    };
  }

  int? _periodNumber(String value) {
    // 「1限」のほか「第1限」「1時限」「第1時限」、全角数字「１限」も
    // 受ける。以前は「N限」始まりしか認めず、表記が違えば表全体の
    // 解析が失敗していた。
    final normalized = value
        .replaceAll(RegExp(r'\s+'), '')
        .replaceAllMapped(
          RegExp(r'[０-９]'),
          (match) => String.fromCharCode(
            match.group(0)!.codeUnitAt(0) - 0xFEE0,
          ),
        );
    final match = RegExp(r'^第?([1-5])時?限').firstMatch(normalized);
    return match == null ? null : int.parse(match.group(1)!);
  }

  AcademicTerm? _selectedTerm(Document document) {
    final selected = document
        .querySelectorAll(
          'input, option, [aria-selected], [aria-pressed], .active, .selected',
        )
        .where(
          (element) =>
              element.attributes.containsKey('checked') ||
              element.attributes.containsKey('selected') ||
              element.attributes['aria-selected'] == 'true' ||
              element.attributes['aria-pressed'] == 'true' ||
              element.classes.contains('active') ||
              element.classes.contains('selected'),
        );
    for (final element in selected) {
      final candidates = <String>[
        element.text,
        element.attributes['value'] ?? '',
        element.parent?.text ?? '',
      ];
      final id = element.attributes['id'];
      if (id != null) {
        for (final label in document.querySelectorAll('label[for]')) {
          if (label.attributes['for'] == id) candidates.add(label.text);
        }
      }
      for (final candidate in candidates) {
        final normalized = candidate.replaceAll(RegExp(r'\s+'), '');
        if (normalized.contains('前期')) return AcademicTerm.first;
        if (normalized.contains('後期')) return AcademicTerm.second;
      }
    }
    return null;
  }

  List<String> _cellLines(Element cell) {
    final html = cell.innerHtml
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</(?:div|p|li)\s*>', caseSensitive: false), '\n');
    final text = html_parser.parseFragment(html).text ?? '';
    return text
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .toList();
  }
}
