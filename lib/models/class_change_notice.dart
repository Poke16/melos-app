import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import 'week_grid.dart';

/// 授業変更（休講・補講・教室変更）流水明细的数据层
/// （第 9 轮补充⑦②）。
///
/// 与既有 kyuko_hoko.dart 的分工：那份解析「休講・補講参照」
/// 页（差分通知用，区分只有休講/補講两类、无備考列）；本文件
/// 面向门户的授業変更流水表（列序：日付|曜限|科目名|担当教員|
/// 区分|備考），区分含教室変更等任意文案、備考保留原文。
/// 两份解析器互不替代：真实流水表结构未经真机验证前，本数据
/// 层只进测试与差分管线，UI 叠加由 [applyClassChangeNotices]
/// 的开关控制、默认关闭（见该函数说明）。

/// 変更区分的大类（流水表「区分」列的原文另存于
/// [ClassChangeNotice.kindLabel]，归类不能时为 other）。
enum ClassChangeKind { cancelled, makeup, roomChange, other }

/// 授業変更流水 1 件。
class ClassChangeNotice {
  const ClassChangeNotice({
    required this.date,
    required this.weekday,
    required this.period,
    required this.courseName,
    required this.kindLabel,
    required this.kind,
    this.teacher,
    this.note,
  });

  /// 対象日（時刻は 00:00）。
  final DateTime date;

  /// 曜日（1=月 … 6=土）；曜限列解析不能时为 null。
  final int? weekday;

  /// 時限（1〜5）。
  final int period;

  /// 科目名（原文）。
  final String courseName;

  /// 区分列原文（如「休講」「教室変更」）。
  final String kindLabel;

  /// 区分大类。
  final ClassChangeKind kind;

  /// 担当教員（解析できた場合のみ）。
  final String? teacher;

  /// 備考（原文、解析できた場合のみ）。
  final String? note;

  /// 关联键：日期 + 节次 + 规范化课程名。课程名先经
  /// [normalizeJapaneseCourseKey] 规范化（波浪号/全半角/空白
  /// 的表记摇摆不影响关联）。
  String get associationKey =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}|$period|'
      '${normalizeJapaneseCourseKey(courseName)}';
}

/// 日语课程名关联键规范化（补充⑦②）：
/// * 波浪号 U+301C（〜）与全角 U+FF5E（～）统一为同一字
///   （随后与全角 ASCII 一并转半角 ~，两种表记同键）；
/// * 全角 ASCII（！-～）转半角、半角片假名转全角；
/// * 去除全部空白（含全角空格）。
String normalizeJapaneseCourseKey(String input) {
  final buffer = StringBuffer();
  final runes = input.runes.toList();
  for (var i = 0; i < runes.length; i++) {
    var rune = runes[i];
    // 半角片假名浊点/半浊点与前一字合并。
    if (rune == 0xFF9E || rune == 0xFF9F) {
      continue; // 已在前一字的转换里处理（见 _halfKanaToFull）。
    }
    if (rune == 0x301C) rune = 0xFF5E; // 〜 → ～
    if (rune >= 0xFF01 && rune <= 0xFF5E) {
      rune -= 0xFEE0; // 全角 ASCII → 半角
    }
    if (rune >= 0xFF61 && rune <= 0xFF9F) {
      final next = i + 1 < runes.length ? runes[i + 1] : null;
      final converted = _halfKanaToFull(rune, next);
      buffer.write(converted.text);
      if (converted.consumedNext) i++;
      continue;
    }
    if (rune == 0x20 || rune == 0x3000 || rune == 0x09) {
      continue;
    }
    buffer.writeCharCode(rune);
  }
  return buffer.toString();
}

/// 半角片假名 → 全角（含浊点合成）。返回合成后的字符串与
/// 是否消费了后一字（浊点符）。
({String text, bool consumedNext}) _halfKanaToFull(int rune, int? next) {
  const base = {
    0xFF61: '。',
    0xFF62: '「',
    0xFF63: '」',
    0xFF64: '、',
    0xFF65: '・',
    0xFF66: 'ヲ',
    0xFF67: 'ァ',
    0xFF68: 'ィ',
    0xFF69: 'ゥ',
    0xFF6A: 'ェ',
    0xFF6B: 'ォ',
    0xFF6C: 'ャ',
    0xFF6D: 'ュ',
    0xFF6E: 'ョ',
    0xFF6F: 'ッ',
    0xFF70: 'ー',
    0xFF71: 'ア',
    0xFF72: 'イ',
    0xFF73: 'ウ',
    0xFF74: 'エ',
    0xFF75: 'オ',
    0xFF76: 'カ',
    0xFF77: 'キ',
    0xFF78: 'ク',
    0xFF79: 'ケ',
    0xFF7A: 'コ',
    0xFF7B: 'サ',
    0xFF7C: 'シ',
    0xFF7D: 'ス',
    0xFF7E: 'セ',
    0xFF7F: 'ソ',
    0xFF80: 'タ',
    0xFF81: 'チ',
    0xFF82: 'ツ',
    0xFF83: 'テ',
    0xFF84: 'ト',
    0xFF85: 'ナ',
    0xFF86: 'ニ',
    0xFF87: 'ヌ',
    0xFF88: 'ネ',
    0xFF89: 'ノ',
    0xFF8A: 'ハ',
    0xFF8B: 'ヒ',
    0xFF8C: 'フ',
    0xFF8D: 'ヘ',
    0xFF8E: 'ホ',
    0xFF8F: 'マ',
    0xFF90: 'ミ',
    0xFF91: 'ム',
    0xFF92: 'メ',
    0xFF93: 'モ',
    0xFF94: 'ヤ',
    0xFF95: 'ユ',
    0xFF96: 'ヨ',
    0xFF97: 'ラ',
    0xFF98: 'リ',
    0xFF99: 'ル',
    0xFF9A: 'レ',
    0xFF9B: 'ロ',
    0xFF9C: 'ワ',
    0xFF9D: 'ン',
  };
  const dakuten = {
    'カ': 'ガ',
    'キ': 'ギ',
    'ク': 'グ',
    'ケ': 'ゲ',
    'コ': 'ゴ',
    'サ': 'ザ',
    'シ': 'ジ',
    'ス': 'ズ',
    'セ': 'ゼ',
    'ソ': 'ゾ',
    'タ': 'ダ',
    'チ': 'ヂ',
    'ツ': 'ヅ',
    'テ': 'デ',
    'ト': 'ド',
    'ハ': 'バ',
    'ヒ': 'ビ',
    'フ': 'ブ',
    'ヘ': 'ベ',
    'ホ': 'ボ',
    'ウ': 'ヴ',
  };
  const handakuten = {'ハ': 'パ', 'ヒ': 'ピ', 'フ': 'プ', 'ヘ': 'ペ', 'ホ': 'ポ'};
  final full = base[rune];
  if (full == null) {
    return (text: String.fromCharCode(rune), consumedNext: false);
  }
  if (next == 0xFF9E && dakuten.containsKey(full)) {
    return (text: dakuten[full]!, consumedNext: true);
  }
  if (next == 0xFF9F && handakuten.containsKey(full)) {
    return (text: handakuten[full]!, consumedNext: true);
  }
  return (text: full, consumedNext: false);
}

/// 授業変更流水表的解析结果。
class ClassChangeParseResult {
  const ClassChangeParseResult({
    required this.notices,
    required this.isComplete,
    required this.skippedRows,
  });

  final List<ClassChangeNotice> notices;

  /// 対応する構造が見つかり、必須項目を欠く行が無かった場合のみ true。
  final bool isComplete;

  /// 必須項目を欠いたため読み飛ばした行数。
  final int skippedRows;
}

/// 解析授業変更流水表（列序：日付|曜限|科目名|担当教員|区分|備考，
/// 表头文字で列を特定するので列の多少・順序違いには追随する）。
/// 対応する表が無い場合は isComplete=false で返す（呼び出し側は
/// 「未能確認」として扱う）。
ClassChangeParseResult parseClassChangeNotices(
  String html, {
  required DateTime now,
}) {
  final document = html_parser.parse(html);
  ClassChangeParseResult? firstCandidate;
  ClassChangeParseResult? bestComplete;
  for (final table in document.querySelectorAll('table')) {
    final columns = _headerColumns(table);
    if (columns == null) continue;
    final result = _parseTable(table, columns, now: now);
    firstCandidate ??= result;
    if (result.isComplete) bestComplete = result;
  }
  if (bestComplete != null) return bestComplete;
  if (firstCandidate != null) return firstCandidate;
  return const ClassChangeParseResult(
    notices: [],
    isComplete: false,
    skippedRows: 0,
  );
}

Map<String, int>? _headerColumns(Element table) {
  Element? headerRow;
  for (final row in table.querySelectorAll('tr')) {
    if (row.querySelector('th') != null) {
      headerRow = row;
      break;
    }
  }
  headerRow ??= table.querySelector('tr');
  if (headerRow == null) return null;
  final cells = headerRow.querySelectorAll('th, td');
  int? date, span, course, kind, teacher, note;
  for (var i = 0; i < cells.length; i++) {
    final text = cells[i].text.replaceAll(RegExp(r'\s+'), '');
    if (date == null &&
        (text.contains('日付') || text.contains('月日') || text == '日')) {
      date = i;
    } else if (span == null &&
        (text.contains('曜限') || text.contains('時限') || text == '限')) {
      span = i;
    } else if (course == null &&
        (text.contains('科目') || text.contains('授業') || text.contains('講義'))) {
      course = i;
    } else if (kind == null && text.contains('区分')) {
      kind = i;
    } else if (teacher == null &&
        (text.contains('担当') || text.contains('教員'))) {
      teacher = i;
    } else if (note == null && text.contains('備考')) {
      note = i;
    }
  }
  if (date == null || span == null || course == null || kind == null) {
    return null;
  }
  return {
    'date': date,
    'span': span,
    'course': course,
    'kind': kind,
    if (teacher != null) 'teacher': teacher,
    if (note != null) 'note': note,
  };
}

ClassChangeParseResult _parseTable(
  Element table,
  Map<String, int> columns, {
  required DateTime now,
}) {
  final notices = <ClassChangeNotice>[];
  var skipped = 0;
  var seenHeader = false;
  for (final row in table.querySelectorAll('tr')) {
    if (!seenHeader && row.querySelector('th') != null) {
      seenHeader = true;
      continue;
    }
    final cells = row.querySelectorAll('td, th');
    if (cells.isEmpty) continue;
    final notice = _noticeFromCells(cells, columns, now: now);
    if (notice == null) {
      skipped++;
    } else {
      notices.add(notice);
    }
  }
  return ClassChangeParseResult(
    notices: notices,
    isComplete: skipped == 0,
    skippedRows: skipped,
  );
}

ClassChangeNotice? _noticeFromCells(
  List<Element> cells,
  Map<String, int> columns, {
  required DateTime now,
}) {
  String? cell(int? index) {
    if (index == null || index >= cells.length) return null;
    return cells[index].text;
  }

  final dateRaw = cell(columns['date']);
  final spanRaw = cell(columns['span']);
  final courseRaw = cell(columns['course']);
  final kindRaw = cell(columns['kind']);
  if (dateRaw == null ||
      spanRaw == null ||
      courseRaw == null ||
      kindRaw == null) {
    return null;
  }
  final date = _parseDate(dateRaw, now: now);
  final span = _parseWeekdayPeriod(spanRaw);
  final courseName = courseRaw.trim();
  final kindLabel = kindRaw.trim();
  if (date == null || span == null || courseName.isEmpty || kindLabel.isEmpty) {
    return null;
  }
  return ClassChangeNotice(
    date: date,
    weekday: span.weekday,
    period: span.period,
    courseName: courseName,
    kindLabel: kindLabel,
    kind: _classifyKind(kindLabel),
    teacher: _nonEmpty(cell(columns['teacher'])),
    note: _nonEmpty(cell(columns['note'])),
  );
}

ClassChangeKind _classifyKind(String label) {
  final text = label.replaceAll(RegExp(r'\s+'), '');
  if (text.contains('休講')) return ClassChangeKind.cancelled;
  if (text.contains('補講')) return ClassChangeKind.makeup;
  if (text.contains('教室変更') || (text.contains('教室') && text.contains('変更'))) {
    return ClassChangeKind.roomChange;
  }
  return ClassChangeKind.other;
}

/// 曜限列（「月3」「水曜2限」「木曜日4時限」等）→ 星期 + 节次。
({int? weekday, int period})? _parseWeekdayPeriod(String raw) {
  final text = raw.replaceAll(RegExp(r'\s+'), '');
  int? weekday;
  for (final entry in const {
    '月': 1,
    '火': 2,
    '水': 3,
    '木': 4,
    '金': 5,
    '土': 6,
    '日': 7,
  }.entries) {
    if (text.contains(entry.key)) {
      weekday = entry.value;
      break;
    }
  }
  final match =
      RegExp(r'([1-5])\s*(?:時限|限)').firstMatch(text) ??
      RegExp(r'([1-5])').firstMatch(text);
  if (match == null) return null;
  final period = int.parse(match.group(1)!);
  return (weekday: weekday, period: period);
}

DateTime? _parseDate(String raw, {required DateTime now}) {
  final text = raw
      .replaceAll(RegExp(r'\s+'), '')
      .replaceAll(RegExp(r'[（(][^）)]*[）)]'), '');
  final ymd = RegExp(r'^(\d{4})[/-](\d{1,2})[/-](\d{1,2})').firstMatch(text);
  if (ymd != null) {
    return _validDate(
      int.parse(ymd.group(1)!),
      int.parse(ymd.group(2)!),
      int.parse(ymd.group(3)!),
    );
  }
  final md = RegExp(r'^(\d{1,2})[/-](\d{1,2})').firstMatch(text);
  if (md != null) {
    return _inferMonthDay(
      now,
      int.parse(md.group(1)!),
      int.parse(md.group(2)!),
    );
  }
  final jp = RegExp(r'^(\d{1,2})月(\d{1,2})日').firstMatch(text);
  if (jp != null) {
    return _inferMonthDay(
      now,
      int.parse(jp.group(1)!),
      int.parse(jp.group(2)!),
    );
  }
  return null;
}

DateTime? _inferMonthDay(DateTime now, int month, int day) {
  final today = DateTime(now.year, now.month, now.day);
  DateTime? best;
  var bestDistance = 1 << 62;
  for (final year in [now.year - 1, now.year, now.year + 1]) {
    final candidate = _validDate(year, month, day);
    if (candidate == null) continue;
    final distance = candidate.difference(today).inDays;
    final abs = distance.abs();
    if (abs < bestDistance || (abs == bestDistance && distance > 0)) {
      best = candidate;
      bestDistance = abs;
    }
  }
  return best;
}

DateTime? _validDate(int year, int month, int day) {
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final date = DateTime(year, month, day);
  if (date.month != month || date.day != day) return null;
  return date;
}

String? _nonEmpty(String? value) {
  final text = value?.trim();
  if (text == null || text.isEmpty) return null;
  return text;
}

/// 授業変更流水向周课表的叠加（补充⑦②的数据层）。
///
/// 开关 [enabled] 默认取 [kClassChangeOverlayEnabled]（false）：
/// 真实流水表结构未经真机验证前，叠加不进生效路径——本函数
/// 只在测试与后续接线时以显式 enabled=true 调用。启用时的
/// 语义：按 星期+节次+规范化课程名 关联，kind=cancelled 的
/// 通知移除对应格的课程；补講/教室変更不增删周课表条目
/// （补講是课表外追加、教室変更需真实教室字段核对，都留给
/// 既有休講・補講差分路径呈现，不在这里造第二套展示）。
const bool kClassChangeOverlayEnabled = false;

List<CourseEntry> applyClassChangeNotices(
  List<CourseEntry> courses,
  List<ClassChangeNotice> notices, {
  bool enabled = kClassChangeOverlayEnabled,
}) {
  if (!enabled || notices.isEmpty) return List.unmodifiable(courses);
  final cancelledKeys = <String>{
    for (final notice in notices)
      if (notice.kind == ClassChangeKind.cancelled)
        '${notice.weekday}|${notice.period}|'
            '${normalizeJapaneseCourseKey(notice.courseName)}',
  };
  if (cancelledKeys.isEmpty) return List.unmodifiable(courses);
  return List.unmodifiable(
    courses.where(
      (course) => !cancelledKeys.contains(
        '${course.weekday}|${course.period}|'
        '${normalizeJapaneseCourseKey(course.name)}',
      ),
    ),
  );
}
