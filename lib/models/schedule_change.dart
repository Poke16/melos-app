import 'package:melos_app/models/kyuko_hoko.dart';
import 'package:melos_app/models/page_cache.dart';
import 'package:melos_app/models/week_grid.dart';

/// 検出した変更の種類。
enum ScheduleChangeKind {
  /// 新規の休講。
  cancelled,

  /// 新規の補講。
  makeup,

  /// 教室の変更。
  roomChanged,
}

/// 検出した変更の 1 件。`id` は去重用の安定キーで、同じ変更は二度通知しない。
class ScheduleChange {
  const ScheduleChange({
    required this.id,
    required this.kind,
    required this.courseName,
    required this.date,
    required this.period,
    this.roomBefore,
    this.roomAfter,
  });

  /// 去重用の安定キー。
  final String id;

  /// 変更の種類。
  final ScheduleChangeKind kind;

  /// 科目名。
  final String courseName;

  /// 対象日（教室変更の場合は次回の授業日）。
  final DateTime date;

  /// 時限（1〜5）。
  final int period;

  /// 変更前の教室（教室変更の場合のみ）。
  final String? roomBefore;

  /// 変更後の教室（教室変更の場合のみ）。
  final String? roomAfter;

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'courseName': courseName,
    'date': _ymd(date),
    'period': period,
    if (roomBefore != null) 'roomBefore': roomBefore,
    if (roomAfter != null) 'roomAfter': roomAfter,
  };

  static ScheduleChange? tryFromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['id'];
    final kind = _kindFromName(json['kind']);
    final courseName = json['courseName'];
    final date = _dateFromString(json['date']);
    final period = json['period'];
    if (id is! String || id.isEmpty) return null;
    if (kind == null) return null;
    if (courseName is! String || courseName.isEmpty) return null;
    if (date == null) return null;
    if (period is! int || period < 1 || period > 5) return null;
    final roomBefore = json['roomBefore'];
    final roomAfter = json['roomAfter'];
    return ScheduleChange(
      id: id,
      kind: kind,
      courseName: courseName,
      date: date,
      period: period,
      roomBefore: roomBefore is String && roomBefore.isNotEmpty
          ? roomBefore
          : null,
      roomAfter: roomAfter is String && roomAfter.isNotEmpty ? roomAfter : null,
    );
  }
}

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? _dateFromString(Object? value) {
  if (value is! String) return null;
  final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(value);
  if (m == null) return null;
  final month = int.parse(m[2]!);
  final day = int.parse(m[3]!);
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final date = DateTime(int.parse(m[1]!), month, day);
  if (date.month != month || date.day != day) return null;
  return date;
}

ScheduleChangeKind? _kindFromName(Object? value) {
  if (value is! String) return null;
  for (final kind in ScheduleChangeKind.values) {
    if (kind.name == value) return kind;
  }
  return null;
}

/// 比对用的基線スナップショット：学期＋休講・補講＋自分の時間割。
class ScheduleSnapshot {
  const ScheduleSnapshot({
    required this.term,
    required this.kyuko,
    required this.courses,
  });

  /// 学期（前期 / 後期）。
  final AcademicTerm term;

  /// 休講・補講の一覧。
  final List<KyukoEntry> kyuko;

  /// 自分の時間割（教室比較用）。
  final List<CourseEntry> courses;

  Map<String, dynamic> toJson() => {
    'term': term.name,
    'kyuko': kyuko.map((e) => e.toJson()).toList(),
    'courses': courses.map((c) => _courseToJson(c)).toList(),
  };

  /// 復元する。形が壊れている場合は [FormatException] を投げる
  /// （[PageCache.tryDecode] が受け取り、null として安全に破棄する）。
  /// 1 件でも読めない項目があれば全体を破棄し、誤報の元を作らない。
  factory ScheduleSnapshot.fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      throw const FormatException('bad snapshot');
    }
    final term = _termFromName(json['term']);
    final kyukoRaw = json['kyuko'];
    final coursesRaw = json['courses'];
    if (kyukoRaw is! List || coursesRaw is! List) {
      throw const FormatException('bad snapshot lists');
    }
    final kyuko = <KyukoEntry>[];
    for (final item in kyukoRaw) {
      final entry = KyukoEntry.tryFromJson(item);
      if (entry == null) throw const FormatException('bad kyuko entry');
      kyuko.add(entry);
    }
    final courses = <CourseEntry>[];
    for (final item in coursesRaw) {
      courses.add(_courseFromJson(item));
    }
    return ScheduleSnapshot(term: term, kyuko: kyuko, courses: courses);
  }
}

Map<String, dynamic> _courseToJson(CourseEntry c) => {
  'weekday': c.weekday,
  'period': c.period,
  'name': c.name,
  if (c.room != null) 'room': c.room,
  if (c.teacher != null) 'teacher': c.teacher,
  'term': c.term.name,
};

CourseEntry _courseFromJson(Object? json) {
  if (json is! Map<String, dynamic>) {
    throw const FormatException('bad course');
  }
  final weekday = json['weekday'];
  final period = json['period'];
  final name = json['name'];
  if (weekday is! int || weekday < 1 || weekday > 7) {
    throw const FormatException('bad weekday');
  }
  if (period is! int || period < 1 || period > 5) {
    throw const FormatException('bad period');
  }
  if (name is! String || name.isEmpty) {
    throw const FormatException('bad name');
  }
  final room = json['room'];
  final teacher = json['teacher'];
  return CourseEntry(
    weekday: weekday,
    period: period,
    name: name,
    room: room is String && room.isNotEmpty ? room : null,
    teacher: teacher is String && teacher.isNotEmpty ? teacher : null,
    term: _termFromName(json['term']),
  );
}

AcademicTerm _termFromName(Object? value) {
  if (value is String) {
    for (final term in AcademicTerm.values) {
      if (term.name == value) return term;
    }
  }
  throw const FormatException('bad term');
}

/// 差分チェックへ渡す「休講・補講データが完全か」の判定。
///
/// 「まだ一度も取得していない」状態と「取得した結果 0 件」は別物である。
/// 未取得のまま空リストを完全扱いで差分すると、基線が空の休講リストで
/// 上書きされ、次に本物の一覧を取得したときに既存の休講・補講がすべて
/// 「新規変更」と誤報される。取得済みフラグが立つまでは、解析が完全でも
/// 不完全として扱い、差分も基線更新も行わない。
bool resolveKyukoComplete({
  required bool fetched,
  required bool parseComplete,
}) => fetched && parseComplete;

/// 1 回の差分チェックの結果。
class ScheduleChangeCheck {
  const ScheduleChangeCheck({
    required this.changes,
    required this.isBaseline,
    required this.isIncomplete,
    required this.newBaseline,
  });

  /// 今回新たに検出した変更（未通知のもののみ）。
  final List<ScheduleChange> changes;

  /// true の場合、基線が無かった・学期が変わった等で基線だけ作り、
  /// 変更は通知しない。
  final bool isBaseline;

  /// true の場合、今回の取得・解析が不完全で、差分を取らず基線も更新しない。
  final bool isIncomplete;

  /// このチェック後に保存すべき新しい基線（不完全な場合は null）。
  final ScheduleSnapshot? newBaseline;
}

/// 最新データと基線を比对し、新規の変更を返す（純粋関数）。
///
/// 規則：
/// - 基線が無い・バージョンが古い・学期が変わった → 基線だけ作り、変更なし。
/// - 休講・補講または時間割の取得・解析が不完全 → 差分を取らず、基線も更新しない。
/// - 休講・補講は自分の時間割にある科目（科目名・時限・曜日が一致）だけが対象。
/// - 教室変更は、変更前後の教室が両方とも解析できて異なる場合だけが対象。
///   どちらかが欠けていれば比較を飛ばし、誤報を出さない。
/// - 既に通知済みの変更（[alreadyNotifiedIds] にある id）は返さない。
ScheduleChangeCheck diffScheduleChanges({
  required PageCache<ScheduleSnapshot>? baseline,
  required List<KyukoEntry> latestKyuko,
  required List<CourseEntry> latestCourses,
  required DateTime now,
  required bool kyukoComplete,
  required bool coursesComplete,
  required Set<String> alreadyNotifiedIds,
}) {
  final term = academicTermForDate(now);
  final snapshot = ScheduleSnapshot(
    term: term,
    kyuko: latestKyuko,
    courses: latestCourses,
  );
  if (!kyukoComplete || !coursesComplete) {
    return const ScheduleChangeCheck(
      changes: [],
      isBaseline: false,
      isIncomplete: true,
      newBaseline: null,
    );
  }
  final base = baseline?.data;
  if (base == null || baseline?.isCurrentVersion != true || base.term != term) {
    return ScheduleChangeCheck(
      changes: const [],
      isBaseline: true,
      isIncomplete: false,
      newBaseline: snapshot,
    );
  }
  final changes = <ScheduleChange>[];
  final baseKeys = base.kyuko.map((e) => e.key).toSet();
  for (final entry in latestKyuko) {
    if (baseKeys.contains(entry.key)) continue;
    if (!_isMyCourse(entry, latestCourses)) continue;
    final kind = entry.kind == KyukoKind.cancelled
        ? ScheduleChangeKind.cancelled
        : ScheduleChangeKind.makeup;
    final id = 'kyuko|${entry.key}';
    if (alreadyNotifiedIds.contains(id)) continue;
    changes.add(
      ScheduleChange(
        id: id,
        kind: kind,
        courseName: entry.courseName,
        date: entry.date,
        period: entry.period,
      ),
    );
  }
  final baseCourses = <String, CourseEntry>{
    for (final c in base.courses) _courseKey(c): c,
  };
  for (final course in latestCourses) {
    final old = baseCourses[_courseKey(course)];
    if (old == null) continue;
    final before = old.room;
    final after = course.room;
    if (before == null || before.isEmpty) continue;
    if (after == null || after.isEmpty) continue;
    if (before == after) continue;
    final id = 'room|${_courseKey(course)}|$before>$after';
    if (alreadyNotifiedIds.contains(id)) continue;
    changes.add(
      ScheduleChange(
        id: id,
        kind: ScheduleChangeKind.roomChanged,
        courseName: course.name,
        date: _nextWeekdayDate(now, course.weekday),
        period: course.period,
        roomBefore: before,
        roomAfter: after,
      ),
    );
  }
  return ScheduleChangeCheck(
    changes: changes,
    isBaseline: false,
    isIncomplete: false,
    newBaseline: snapshot,
  );
}

bool _isMyCourse(KyukoEntry entry, List<CourseEntry> courses) {
  return courses.any(
    (c) =>
        c.name == entry.courseName &&
        c.period == entry.period &&
        c.weekday == entry.date.weekday,
  );
}

String _courseKey(CourseEntry c) => '${c.weekday}|${c.period}|${c.name}';

DateTime _nextWeekdayDate(DateTime now, int weekday) {
  final today = DateTime(now.year, now.month, now.day);
  final delta = (weekday - today.weekday) % 7;
  return today.add(Duration(days: delta));
}
