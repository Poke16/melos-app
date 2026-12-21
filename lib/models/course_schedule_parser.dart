import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import 'html_table_grid.dart';
import 'portal_content_parser.dart';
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

/// CampusSquare 系课表解析器（第 9 轮补充⑥接入网格展开主干）。
///
/// 第 9 轮的对账结论：旧实现按 DOM 顺序逐行数单元格，两个
/// 结构性缺陷会在真实课表上错位——①rowspan 连堂单元格占住
/// 后续行列时，后续行单元格整体左移、错位到别的星期列；
/// ②querySelectorAll('tr') 把单元格内嵌套子表的行也当成
/// 课表行。本轮改以 [HtmlTableGridExpander] 为主干（稀疏坐标
/// 映射还原 rowspan/colspan、只遍历直接子 tr 隔离嵌套子表），
/// 星期列/节次行仍按表头自动侦测；连堂按覆盖节次展开成多条
/// 记录（startPeriod/endPeriod 记原始范围）；一格多门课按
/// 嵌套子表 / hr / 科目代码行拆分；集中講義类汇总行（单格
/// 跨列）跳过不误解析、也不让整表失败。
///
/// 保留的既有已验证行为（不被参考实现覆盖）：学期以
/// 页面已选学期判定（_selectedTerm）与调用方传入的 term
/// 为准——参考实现里 expectedTermKeyword 式的「过滤」是空转
/// 的，本解析器不做假过滤，真过滤在 main 侧按诊断 pageTerm
/// 执行；结构不符的行仍响亮抛异常（不静默吞成空课表），
/// 只有汇总行/空分隔行例外；科目代码（5 位数字）剥离、
/// 未登録 跳过、教室不推断（room 恒 null）等口径不变。
/// 季度标签（[1Q]/前後半 等）解析为 CourseEntry.quarterTag
/// 独立字段（补充⑦③），不污染科目名。
class CourseScheduleParser {
  const CourseScheduleParser();

  List<CourseEntry> parse(String html) => parseSchedule(html).courses;

  ParsedCourseSchedule parseSchedule(String html, {AcademicTerm? term}) {
    final document = html_parser.parse(html);
    // 解析前に不可視要素を除去（第 10 轮，与 PortalContentParser
    // 同口径）：布局单元格里的内联脚本不能进科目文本。
    stripNonContentElements(document);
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
    final grid = const HtmlTableGridExpander().expand(scheduleTable);
    final (weekdayColumns, headerRowIndex) = _weekdayColumns(grid);
    final courses = <CourseEntry>[];
    // 跨行单元格只在其起源行处理一次（元素+列去重）。
    final processed = <(Element, int)>{};

    for (var r = 0; r < grid.length; r++) {
      if (r == headerRowIndex) continue;
      final row = grid[r];
      // 重复出现的完整星期表头行同样跳过（旧实现口径）。
      if (_weekdayColumnsForGridRow(row) != null) continue;
      final uniqueCells = <Element>[];
      final seenInRow = <Element>{};
      for (final cell in row) {
        if (cell != null && seenInRow.add(cell)) uniqueCells.add(cell);
      }
      if (uniqueCells.isEmpty) continue;

      Element? periodCell;
      // 先看行首格（网格第 0 列）：th/td 均可，能解析出节次
      // 就用它（第 12 轮——真实门户的时段格疑似 td，旧口径
      // 只认 th 会让每一行都落进「结构不符」分支）；解析不
      // 出再按旧口径找行内第一个 th（午休分隔行等仍走 th）。
      final headCell = row.isEmpty ? null : row.first;
      if (headCell != null && _periodNumber(headCell.text) != null) {
        periodCell = headCell;
      } else {
        for (final cell in row) {
          if (cell != null && cell.localName == 'th') {
            periodCell = cell;
            break;
          }
        }
      }
      final rowText = uniqueCells.map((cell) => cell.text.trim()).join();
      if (periodCell == null) {
        if (rowText.isEmpty) continue;
        // 汇总行（集中講義等）：单个单元格跨多列的行不是
        // 星期×节次数据行，跳过不误解析（补充⑥）。单格不
        // 跨列的非空行仍按旧口径响亮失败，不静默吞。
        if (uniqueCells.length == 1 &&
            HtmlTableGridExpander.spanOf(uniqueCells.single, 'colspan') >= 2) {
          continue;
        }
        throw const ScheduleParseException(
          'Schedule row does not match the supported structure.',
        );
      }

      final period = _periodNumber(periodCell.text);
      if (period == null) {
        // 午休等分隔行：节次表头不是节次、且星期列全空时
        // 跳过（后续行按各自的节次表头定位，不错位）。
        final dataEmpty = weekdayColumns.keys.every(
          (column) =>
              column >= row.length ||
              row[column] == null ||
              row[column]!.text.trim().isEmpty,
        );
        if (dataEmpty) continue;
        throw const ScheduleParseException(
          'Schedule row does not match the supported structure.',
        );
      }
      if (period < 1 || period > kPeriods) {
        throw const ScheduleParseException(
          'Schedule row has an invalid period.',
        );
      }

      for (final entry in weekdayColumns.entries) {
        final column = entry.key;
        if (column < 0 || column >= row.length) continue;
        final cell = row[column];
        if (cell == null || cell.localName != 'td') continue;
        if (!processed.add((cell, column))) continue;
        final rowspan = HtmlTableGridExpander.spanOf(cell, 'rowspan');
        var endPeriod = period + rowspan - 1;
        if (endPeriod > kPeriods) endPeriod = kPeriods;
        for (final block in _courseBlocks(cell)) {
          final course = _courseFromLines(block);
          if (course == null) continue;
          for (var p = period; p <= endPeriod; p++) {
            courses.add(
              CourseEntry(
                weekday: entry.value,
                period: p,
                name: course.name,
                room: null,
                teacher: course.teacher,
                term: resolvedTerm,
                startPeriod: period,
                endPeriod: endPeriod,
                quarterTag: course.quarterTag,
              ),
            );
          }
        }
      }
    }

    return ParsedCourseSchedule(
      term: resolvedTerm,
      courses: List.unmodifiable(courses),
    );
  }

  bool _isScheduleTable(Element table) {
    final rows = HtmlTableGridExpander.directRows(table);
    final hasWeekdays = rows.any(
      (row) =>
          _weekdayColumnsForCells(
            HtmlTableGridExpander.directCells(row),
          )?.length ==
          kWeekdays,
    );
    final hasPeriodRows = rows.any((row) {
      final cells = HtmlTableGridExpander.directCells(row);
      if (cells.isEmpty) return false;
      // 行首第一格（th/td 不问）能解析出节次即可（第 12 轮，
      // 与注入脚本 isScheduleTable 同口径）；同时保留「行内
      // 任一 th 匹配」的旧口径作兼容。
      if (_periodNumber(cells.first.text) != null) return true;
      return cells.any(
        (cell) => cell.localName == 'th' && _periodNumber(cell.text) != null,
      );
    });
    return hasWeekdays && hasPeriodRows;
  }

  Map<int, int>? _weekdayColumnsForCells(List<Element> cells) {
    final columns = <int, int>{};
    for (var index = 0; index < cells.length; index++) {
      final weekday = _weekdayNumberExact(cells[index].text);
      if (weekday != null) columns[index] = weekday;
    }
    return columns.length == kWeekdays ? columns : null;
  }

  /// 形状判定专用的星期整格精确匹配（第 12 轮）：只认
  /// 「月」「月曜」「月曜日」三种完整写法，防「月末」类
  /// 前缀文本误命中表头行。解析主干的列定位仍用
  /// [_weekdayNumber] 的首字口径（已命中表内的宽容解析）。
  int? _weekdayNumberExact(String value) {
    final normalized = value.replaceAll(RegExp(r'\s+'), '');
    return switch (normalized) {
      '月' || '月曜' || '月曜日' => 1,
      '火' || '火曜' || '火曜日' => 2,
      '水' || '水曜' || '水曜日' => 3,
      '木' || '木曜' || '木曜日' => 4,
      '金' || '金曜' || '金曜日' => 5,
      '土' || '土曜' || '土曜日' => 6,
      _ => null,
    };
  }

  /// 网格中定位表头行：返回（列下标 → 星期）与表头行下标。
  (Map<int, int>, int) _weekdayColumns(List<List<Element?>> grid) {
    for (var r = 0; r < grid.length; r++) {
      final columns = _weekdayColumnsForGridRow(grid[r]);
      if (columns != null) return (columns, r);
    }
    throw const ScheduleParseException(
      'Schedule weekday headings are missing.',
    );
  }

  /// 网格行 →（列下标 → 星期）：六个星期齐全才是表头行。
  Map<int, int>? _weekdayColumnsForGridRow(List<Element?> row) {
    final columns = <int, int>{};
    for (var index = 0; index < row.length; index++) {
      final cell = row[index];
      if (cell == null) continue;
      final weekday = _weekdayNumber(cell.text);
      if (weekday != null) columns[index] = weekday;
    }
    return columns.length == kWeekdays ? columns : null;
  }

  /// 一个单元格里的课程块列表（每块是一组文本行）。
  ///
  /// 拆分口径（补充⑥：一格多门课混排）：单元格内有嵌套子表
  /// 时每张子表是一门课（子表外的直属文本自成一块）；没有
  /// 子表时按 hr 分段；每段内再按科目代码行（5 位数字独占
  /// 一行）切分——代码行是一门课的开始标记。
  List<List<String>> _courseBlocks(Element cell) {
    final nestedTables = cell
        .querySelectorAll('table')
        .where((table) => _enclosingCell(table) == cell)
        .toList();
    final blocks = <List<String>>[];
    if (nestedTables.isNotEmpty) {
      for (final table in nestedTables) {
        final lines = _linesFromHtml(table.innerHtml);
        if (lines.isNotEmpty) blocks.add(lines);
      }
      final clone = cell.clone(true);
      clone.querySelectorAll('table').forEach((table) => table.remove());
      final ownLines = _linesFromHtml(clone.innerHtml);
      if (ownLines.isNotEmpty) blocks.add(ownLines);
    } else {
      for (final fragment in cell.innerHtml.split(
        RegExp(r'<hr[^>]*>', caseSensitive: false),
      )) {
        final lines = _linesFromHtml(fragment);
        if (lines.isNotEmpty) blocks.add(lines);
      }
    }
    // 段内按科目代码行再切分。
    final split = <List<String>>[];
    for (final lines in blocks) {
      var current = <String>[];
      for (final line in lines) {
        if (current.isNotEmpty && RegExp(r'^\d{5}$').hasMatch(line)) {
          split.add(current);
          current = <String>[];
        }
        current.add(line);
      }
      if (current.isNotEmpty) split.add(current);
    }
    return split;
  }

  Element? _enclosingCell(Element element) {
    var node = element.parent;
    while (node != null) {
      if (node.localName == 'td' || node.localName == 'th') return node;
      node = node.parent;
    }
    return null;
  }

  /// 一组文本行 → 一门课（既有口径：首行可带 5 位科目代码、
  /// 代码后第一行是科目名、第二行是担当教員、未登録 跳过）。
  /// 季度标签前缀在此剥离为 quarterTag（补充⑦③）。
  ({String name, String? teacher, String? quarterTag})? _courseFromLines(
    List<String> lines,
  ) {
    if (lines.isEmpty || lines.first == '未登録') return null;
    final courseLines = List<String>.of(lines);
    if (RegExp(r'^\d{5}$').hasMatch(courseLines.first)) {
      courseLines.removeAt(0);
    } else {
      courseLines[0] = courseLines[0].replaceFirst(RegExp(r'^\d{5}\s*'), '');
    }
    courseLines.removeWhere((line) => line.isEmpty || line == '未登録');
    if (courseLines.isEmpty) return null;
    final quarterTag = _extractQuarterTag(courseLines);
    if (courseLines.isEmpty) return null;
    return (
      name: courseLines.first,
      teacher: courseLines.length > 1 ? courseLines[1] : null,
      quarterTag: quarterTag,
    );
  }

  /// 科目名行首的季度/半学期标签 → 独立字段（补充⑦③）：
  /// [1Q]、【2Q】、（3Q）、(4Q) 与 前前半/前後半/後前半/後後半
  /// 前缀从科目名里剥离（标签独占一行时整行消费）。隔週/
  /// 奇数週/偶数週类标签不在此列——按原文保留在科目名里，
  /// 不滤除。
  String? _extractQuarterTag(List<String> lines) {
    if (lines.isEmpty) return null;
    final first = lines.first;
    final match =
        RegExp(
          r'^(?:\[|【|（|\()(1Q|2Q|3Q|4Q)(?:\]|】|）|\))\s*',
        ).firstMatch(first) ??
        RegExp(r'^(前前半|前後半|後前半|後後半)\s*').firstMatch(first);
    if (match == null) return null;
    final rest = first.substring(match.end).trim();
    if (rest.isEmpty) {
      lines.removeAt(0);
    } else {
      lines[0] = rest;
    }
    return match.group(1);
  }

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
    // 解析が失敗していた。第 9 轮补充⑥：罗马数字（Ⅰ–Ⅴ 与
    // I–V，如「第Ⅱ限」「第II限」）同样接受。
    final normalized = value
        .replaceAll(RegExp(r'\s+'), '')
        .replaceAllMapped(
          RegExp(r'[０-９]'),
          (match) =>
              String.fromCharCode(match.group(0)!.codeUnitAt(0) - 0xFEE0),
        );
    final digit = RegExp(r'^第?([1-5])時?限').firstMatch(normalized);
    if (digit != null) return int.parse(digit.group(1)!);
    final roman = RegExp(r'^第?([Ⅰ-Ⅴ]|I{1,3}|IV|V)時?限').firstMatch(normalized);
    if (roman == null) return null;
    return const {
      'Ⅰ': 1,
      'Ⅱ': 2,
      'Ⅲ': 3,
      'Ⅳ': 4,
      'Ⅴ': 5,
      'I': 1,
      'II': 2,
      'III': 3,
      'IV': 4,
      'V': 5,
    }[roman.group(1)!];
  }

  AcademicTerm? _selectedTerm(Document document) {
    final selected = document
        .querySelectorAll(
          'input, option, [aria-selected], [aria-pressed],.active,.selected',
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

  List<String> _linesFromHtml(String html) {
    final prepared = html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</(?:div|p|li)\s*>', caseSensitive: false), '\n');
    final text = html_parser.parseFragment(prepared).text ?? '';
    return text
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .toList();
  }
}
