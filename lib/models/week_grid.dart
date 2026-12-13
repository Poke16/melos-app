// 周课表网格模型（共用 CourseEntry 模型）。
// 原稿来自 Claude 外援，已实跑验证（见 test/week_grid_test.dart）。
// CourseEntry 由本文件与今日课程逻辑（today_courses.dart）共用，
// 不要另起一份。

// week_grid.dart
// 纯 Dart 周课表网格模型（不依赖 Flutter 与任何第三方包）

/// 一周的天数（周一到周六）与每天的节数（第 1–5 节）。
const int kWeekdays = 6;
const int kPeriods = 5;

enum AcademicTerm { first, second }

AcademicTerm academicTermForDate(DateTime date) =>
    date.month >= 4 && date.month <= 9
    ? AcademicTerm.first
    : AcademicTerm.second;

/// 单条课程记录。
class CourseEntry {
  /// 1 = 周一 … 7 = 周日（周课表网格仅含周一–周六）
  final int weekday;

  /// 1–5 节
  final int period;

  final String name;

  final String? room;
  final String? teacher;
  final AcademicTerm term;

  const CourseEntry({
    required this.weekday,
    required this.period,
    required this.name,
    required this.room,
    this.teacher,
    this.term = AcademicTerm.first,
  });

  @override
  String toString() =>
      'CourseEntry(周$weekday 第$period节 $name @ $room'
      '${teacher == null ? '' : ' / $teacher'} / $term)';
}

/// 把课程列表铺成二维网格。
///
/// 返回值是 `grid[行][列]`：
///   - 行 = 节次，共 5 行（下标 0 对应第 1 节）
///   - 列 = 星期，共 6 列（下标 0 对应周一）
/// 即 `grid[period - 1][weekday - 1]`。
///
/// 每个格子是一个 `List<CourseEntry>`：同一格有多节课时全部保留，
/// 空格为空列表。weekday / period 超出范围时抛出 [ArgumentError]。
List<List<List<CourseEntry>>> buildWeekGrid(List<CourseEntry> entries) {
  final grid = List.generate(
    kPeriods,
    (_) => List.generate(kWeekdays, (_) => <CourseEntry>[]),
  );

  for (final e in entries) {
    if (e.weekday < 1 || e.weekday > kWeekdays) {
      throw ArgumentError.value(
        e.weekday,
        'weekday',
        '必须在 1–$kWeekdays 之间（课程：${e.name}）',
      );
    }
    if (e.period < 1 || e.period > kPeriods) {
      throw ArgumentError.value(
        e.period,
        'period',
        '必须在 1–$kPeriods 之间（课程：${e.name}）',
      );
    }
    grid[e.period - 1][e.weekday - 1].add(e);
  }
  return grid;
}
