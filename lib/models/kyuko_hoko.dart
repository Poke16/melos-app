import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

/// 休講・補講の種類。
enum KyukoKind {
  /// 休講。
  cancelled,

  /// 補講。
  makeup,
}

/// 休講・補講の 1 件（構造化データ）。
///
/// 科目名・時限・日付・区分は必須。教室・担当教員は解析できた場合のみ入る
/// （なければ null）。差分比对では、教室・担当教員が片方でも欠けている
/// 項目は比較対象から外し、誤報を出さない。
class KyukoEntry {
  const KyukoEntry({
    required this.date,
    required this.period,
    required this.courseName,
    required this.kind,
    this.room,
    this.teacher,
  });

  /// 対象日（時刻は 00:00）。
  final DateTime date;

  /// 時限（1〜5）。
  final int period;

  /// 科目名。
  final String courseName;

  /// 休講 / 補講。
  final KyukoKind kind;

  /// 教室（解析できた場合のみ。なければ null）。
  final String? room;

  /// 担当教員（解析できた場合のみ。なければ null）。
  final String? teacher;

  /// 差分・去重用の安定キー。
  String get key => '${_ymd(date)}|$period|$courseName|${kind.name}';

  Map<String, dynamic> toJson() => {
    'date': _ymd(date),
    'period': period,
    'courseName': courseName,
    'kind': kind.name,
    if (room != null) 'room': room,
    if (teacher != null) 'teacher': teacher,
  };

  static KyukoEntry? tryFromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final date = _parseDateString(json['date']);
    final period = json['period'];
    final courseName = json['courseName'];
    final kind = _parseKindName(json['kind']);
    if (date == null) return null;
    if (period is! int || period < 1 || period > 5) return null;
    if (courseName is! String || courseName.isEmpty) return null;
    if (kind == null) return null;
    final room = json['room'];
    final teacher = json['teacher'];
    return KyukoEntry(
      date: date,
      period: period,
      courseName: courseName,
      kind: kind,
      room: room is String && room.isNotEmpty ? room : null,
      teacher: teacher is String && teacher.isNotEmpty ? teacher : null,
    );
  }

  static DateTime? _parseDateString(Object? value) {
    if (value is! String) return null;
    final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(value);
    if (m == null) return null;
    return _validDate(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }

  static KyukoKind? _parseKindName(Object? value) {
    if (value is! String) return null;
    for (final kind in KyukoKind.values) {
      if (kind.name == value) return kind;
    }
    return null;
  }

  static String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// 休講・補講参照ページの解析結果。
class KyukoParseResult {
  const KyukoParseResult({
    required this.entries,
    required this.isComplete,
    required this.skippedRows,
  });

  /// 解析できた休講・補講の一覧。
  final List<KyukoEntry> entries;

  /// 対応する構造が見つかり、必須項目を欠く行が 1 行もなかった場合のみ true。
  /// false の場合、呼び出し側は「未能確認」として扱う（差分を取らない・
  /// 基線を更新しない）。
  final bool isComplete;

  /// 必須項目を欠いたため読み飛ばした行数。
  final int skippedRows;
}

/// 休講・補講参照ページの HTML を構造化データへ変換する。
///
/// 対応する形式：
/// - `data-kyuko` 属性を持つ要素内の行（`data-date` / `data-period` /
///   `data-course` / `data-kind` 属性。`data-room` / `data-teacher` は任意）
/// - 上記が無い場合、見出し文字（日付・時限・科目・区分）で列を特定できる表
///   （門戸の id / class には依存しないセマンティック解析）。
/// 対応する構造が無い場合は [KyukoParseResult.isComplete] が false になる。
/// 実ポータルの認証後 DOM は未検証のため、この形式はテスト用 fixture と
/// 同じ documented format であり、実機ログイン検証で確認する必要がある。
KyukoParseResult parseKyukoHoko(String html, {required DateTime now}) {
  final document = html_parser.parse(html);
  final yearHint = now.year;
  final marked = document.querySelectorAll('[data-kyuko]');
  if (marked.isNotEmpty) {
    final entries = <KyukoEntry>[];
    var skipped = 0;
    for (final container in marked) {
      final rows = container.localName == 'tr'
          ? <Element>[container]
          : container.querySelectorAll('tr');
      for (final row in rows) {
        if (row.querySelector('th') != null) continue;
        final entry = _entryFromAttributes(row.attributes, yearHint: yearHint);
        if (entry == null) {
          skipped++;
        } else {
          entries.add(entry);
        }
      }
    }
    return KyukoParseResult(
      entries: entries,
      isComplete: skipped == 0,
      skippedRows: skipped,
    );
  }
  for (final table in document.querySelectorAll('table')) {
    final columns = _headerColumns(table);
    if (columns == null) continue;
    return _parseHeaderTable(table, columns, yearHint: yearHint);
  }
  return const KyukoParseResult(entries: [], isComplete: false, skippedRows: 0);
}

KyukoEntry? _entryFromAttributes(
  Map<Object, String> attrs, {
  required int yearHint,
}) {
  final dateRaw = attrs['data-date'];
  final periodRaw = attrs['data-period'];
  final courseRaw = attrs['data-course'];
  final kindRaw = attrs['data-kind'];
  if (dateRaw == null ||
      periodRaw == null ||
      courseRaw == null ||
      kindRaw == null) {
    return null;
  }
  final date = _parseDate(dateRaw, yearHint: yearHint);
  final period = _parsePeriod(periodRaw);
  final courseName = courseRaw.trim();
  final kind = _parseKind(kindRaw);
  if (date == null || period == null) return null;
  if (courseName.isEmpty || kind == null) return null;
  return KyukoEntry(
    date: date,
    period: period,
    courseName: courseName,
    kind: kind,
    room: _nonEmpty(attrs['data-room']),
    teacher: _nonEmpty(attrs['data-teacher']),
  );
}

DateTime? _parseDate(String raw, {required int yearHint}) {
  final text = raw
      .replaceAll(RegExp(r'\s+'), '')
      .replaceAll(RegExp(r'[（(][^）)]*[）)]'), '');
  final ymd = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(text);
  if (ymd != null) {
    return _validDate(
      int.parse(ymd[1]!),
      int.parse(ymd[2]!),
      int.parse(ymd[3]!),
    );
  }
  final md = RegExp(r'^(\d{1,2})/(\d{1,2})$').firstMatch(text);
  if (md != null) {
    return _validDate(yearHint, int.parse(md[1]!), int.parse(md[2]!));
  }
  final jp = RegExp(r'^(\d{1,2})月(\d{1,2})日$').firstMatch(text);
  if (jp != null) {
    return _validDate(yearHint, int.parse(jp[1]!), int.parse(jp[2]!));
  }
  return null;
}

DateTime? _validDate(int year, int month, int day) {
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final date = DateTime(year, month, day);
  if (date.month != month || date.day != day) return null;
  return date;
}

KyukoKind? _parseKind(String raw) {
  final text = raw.replaceAll(RegExp(r'\s+'), '');
  final lower = text.toLowerCase();
  if (text.contains('休講') || text.contains('休讲') || lower.contains('cancel')) {
    return KyukoKind.cancelled;
  }
  if (text.contains('補講') ||
      text.contains('补讲') ||
      lower.contains('makeup') ||
      lower.contains('make-up')) {
    return KyukoKind.makeup;
  }
  return null;
}

int? _parsePeriod(String raw) {
  final match = RegExp(r'(\d+)').firstMatch(raw);
  if (match == null) return null;
  final period = int.tryParse(match.group(1)!);
  if (period == null || period < 1 || period > 5) return null;
  return period;
}

String? _nonEmpty(String? value) {
  final text = value?.trim();
  if (text == null || text.isEmpty) return null;
  return text;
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
  int? date, period, course, kind, room, teacher;
  for (var i = 0; i < cells.length; i++) {
    final text = cells[i].text.replaceAll(RegExp(r'\s+'), '');
    if (date == null &&
        (text.contains('日付') || text.contains('月日') || text == '日')) {
      date = i;
    } else if (period == null && (text.contains('時限') || text == '限')) {
      period = i;
    } else if (course == null &&
        (text.contains('科目') || text.contains('授業') || text.contains('講義'))) {
      course = i;
    } else if (kind == null &&
        (text.contains('区分') ||
            text.contains('種別') ||
            text.contains('休講') ||
            text.contains('補講'))) {
      kind = i;
    } else if (room == null && (text.contains('教室') || text.contains('部屋'))) {
      room = i;
    } else if (teacher == null &&
        (text.contains('担当') || text.contains('教員'))) {
      teacher = i;
    }
  }
  if (date == null || period == null || course == null || kind == null) {
    return null;
  }
  return {
    'date': date,
    'period': period,
    'course': course,
    'kind': kind,
    if (room != null) 'room': room,
    if (teacher != null) 'teacher': teacher,
  };
}

KyukoParseResult _parseHeaderTable(
  Element table,
  Map<String, int> columns, {
  required int yearHint,
}) {
  final entries = <KyukoEntry>[];
  var skipped = 0;
  var seenHeader = false;
  for (final row in table.querySelectorAll('tr')) {
    if (!seenHeader && row.querySelector('th') != null) {
      seenHeader = true;
      continue;
    }
    final cells = row.querySelectorAll('td, th');
    if (cells.isEmpty) continue;
    final entry = _entryFromCells(cells, columns, yearHint: yearHint);
    if (entry == null) {
      skipped++;
    } else {
      entries.add(entry);
    }
  }
  return KyukoParseResult(
    entries: entries,
    isComplete: skipped == 0,
    skippedRows: skipped,
  );
}

KyukoEntry? _entryFromCells(
  List<Element> cells,
  Map<String, int> columns, {
  required int yearHint,
}) {
  String? cell(int? index) {
    if (index == null || index >= cells.length) return null;
    return cells[index].text;
  }

  final dateRaw = cell(columns['date']);
  final periodRaw = cell(columns['period']);
  final courseRaw = cell(columns['course']);
  final kindRaw = cell(columns['kind']);
  if (dateRaw == null ||
      periodRaw == null ||
      courseRaw == null ||
      kindRaw == null) {
    return null;
  }
  final date = _parseDate(dateRaw, yearHint: yearHint);
  final period = _parsePeriod(periodRaw);
  final courseName = courseRaw.trim();
  final kind = _parseKind(kindRaw);
  if (date == null || period == null) return null;
  if (courseName.isEmpty || kind == null) return null;
  return KyukoEntry(
    date: date,
    period: period,
    courseName: courseName,
    kind: kind,
    room: _nonEmpty(cell(columns['room'])),
    teacher: _nonEmpty(cell(columns['teacher'])),
  );
}
