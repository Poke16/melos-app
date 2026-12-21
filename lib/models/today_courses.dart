// 今日课程逻辑（共用 CourseEntry 模型，见 week_grid.dart）。
// 原稿来自 Gemini 外援，已按 DeepSeek 审查清单修复，
// 并实跑验证（见 test/today_courses_test.dart）。
import 'week_grid.dart';

/// 课程当前状态

enum CourseStatus {
  finished('已结束'),
  ongoing('进行中'),
  upcoming('未开始');

  final String label;
  const CourseStatus(this.label);
}

/// 附带状态的今日课程项
class TodayCourseItem {
  final CourseEntry course;
  final CourseStatus status;
  final DateTime startTime;
  final DateTime endTime;

  const TodayCourseItem({
    required this.course,
    required this.status,
    required this.startTime,
    required this.endTime,
  });

  @override
  String toString() {
    String fmt(DateTime t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    return '${course.toString()} | ${fmt(startTime)}-${fmt(endTime)} | 状态: ${status.label}';
  }
}

/// 1–5 限对应的时间表（小时, 分钟）。
/// 与学校官方时间带一致：1限 09:30–11:00、2限 11:10–12:40、
/// 3限 13:20–14:50、4限 15:00–16:30、5限 16:40–18:10。
const Map<int, ({int startH, int startM, int endH, int endM})> _periodSchedule =
    {
      1: (startH: 9, startM: 30, endH: 11, endM: 0),
      2: (startH: 11, startM: 10, endH: 12, endM: 40),
      3: (startH: 13, startM: 20, endH: 14, endM: 50),
      4: (startH: 15, startM: 0, endH: 16, endM: 30),
      5: (startH: 16, startM: 40, endH: 18, endM: 10),
    };

/// 筛选今日课程，按 period 升序、同 period 按课程名排序，并计算状态。
///
/// 边界语义为 [start, end)：上课时刻算进行中，下课时刻算已结束。
/// 比较前把 [now] 归一化到分钟精度（去掉秒与毫秒），防毫秒抖动。
/// [now] 按本地时间解释（调用方传入本地时间的 DateTime）。
///
/// 越界数据不静默丢弃：weekday 不在 1–7 或 period 不在 1–5 的条目
/// 一律抛 [ArgumentError]（与 [buildWeekGrid] 的口径一致）。
/// 不再硬编码「周日无课」：weekday 放开到 7，是否无课由数据决定，
/// 周日真有补课也能显示出来。
List<TodayCourseItem> todayCourses(List<CourseEntry> entries, DateTime now) {
  // 越界先校验：不许静默吞课。
  for (final e in entries) {
    if (e.weekday < 1 || e.weekday > 7) {
      throw ArgumentError.value(
        e.weekday,
        'weekday',
        '必须在 1–7 之间（课程：${e.name}）',
      );
    }
    if (e.period < 1 || e.period > 5) {
      throw ArgumentError.value(e.period, 'period', '必须在 1–5 之间（课程：${e.name}）');
    }
  }

  // 归一化到分钟精度，防毫秒抖动。
  final normalized = DateTime(
    now.year,
    now.month,
    now.day,
    now.hour,
    now.minute,
  );

  final filtered =
      entries.where((e) => e.weekday == normalized.weekday).toList()
        ..sort((a, b) {
          final byPeriod = a.period.compareTo(b.period);
          if (byPeriod != 0) return byPeriod;
          return a.name.compareTo(b.name);
        });

  final result = filtered.map((entry) {
    final slot = _periodSchedule[entry.period]!;
    final start = DateTime(
      normalized.year,
      normalized.month,
      normalized.day,
      slot.startH,
      slot.startM,
    );
    final end = DateTime(
      normalized.year,
      normalized.month,
      normalized.day,
      slot.endH,
      slot.endM,
    );

    // [start, end)：上课时刻含，下课时刻不含。
    final CourseStatus status;
    if (!normalized.isBefore(end)) {
      status = CourseStatus.finished;
    } else if (!normalized.isBefore(start)) {
      status = CourseStatus.ongoing;
    } else {
      status = CourseStatus.upcoming;
    }

    return TodayCourseItem(
      course: entry,
      status: status,
      startTime: start,
      endTime: end,
    );
  }).toList();

  return List.unmodifiable(result);
}

/// 返回今天下一节未开始的课程（没有则返回 null，不跨天）。
TodayCourseItem? nextCourse(
  List<CourseEntry> entries,
  DateTime now, {
  Set<int>? cancelledPeriods,
}) {
  final cancelled = cancelledPeriods ?? const <int>{};
  final remaining = entries
      .where((entry) => !cancelled.contains(entry.period))
      .toList();
  final list = todayCourses(remaining, now);
  for (final item in list) {
    if (item.status == CourseStatus.upcoming) {
      return item;
    }
  }
  return null;
}
