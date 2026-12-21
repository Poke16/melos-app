import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/today_courses.dart';
import 'package:melos_app/models/week_grid.dart';

void main() {
  // 虚构一周课表数据（与 Gemini 原稿自测同一批，故意打乱顺序以验证排序）
  const mockEntries = <CourseEntry>[
    CourseEntry(
      weekday: 1,
      period: 3,
      name: '操作系统',
      room: '信息楼 302',
      teacher: '王教授',
    ),
    CourseEntry(
      weekday: 1,
      period: 1,
      name: '高等数学 II',
      room: '理学楼 101',
      teacher: '李老师',
    ),
    CourseEntry(weekday: 1, period: 4, name: '大学英语', room: '外语楼 205'),
    CourseEntry(
      weekday: 3,
      period: 2,
      name: '数据结构与算法',
      room: '信息楼 401',
      teacher: '张老师',
    ),
    CourseEntry(
      weekday: 6,
      period: 1,
      name: '学术写作选修',
      room: '人文楼 108',
      teacher: '陈老师',
    ),
  ];

  // 场景 1：周一 10:00（1限上课中，3限、4限未开始）
  test('场景1：上课中', () {
    final list = todayCourses(mockEntries, DateTime(2026, 5, 11, 10, 0));
    expect(list.length, 3);
    expect(list[0].course.period, 1);
    expect(list[0].status, CourseStatus.ongoing);
    expect(list[1].status, CourseStatus.upcoming);
    expect(list[2].status, CourseStatus.upcoming);
    expect(
      nextCourse(mockEntries, DateTime(2026, 5, 11, 10, 0))?.course.name,
      '操作系统',
    );
  });

  // 场景 2：周一 12:55（课间：1限已结束，3限即将开始）
  test('场景2：两节课之间', () {
    final list = todayCourses(mockEntries, DateTime(2026, 5, 11, 12, 55));
    expect(list.length, 3);
    expect(list[0].status, CourseStatus.finished);
    expect(list[1].status, CourseStatus.upcoming);
    expect(list[2].status, CourseStatus.upcoming);
    expect(
      nextCourse(mockEntries, DateTime(2026, 5, 11, 12, 55))?.course.name,
      '操作系统',
    );
  });

  // 场景 3：周日 14:00（无周日数据时返回空——由数据决定，不再硬编码）
  test('场景3：周日无数据时返回空', () {
    final list = todayCourses(mockEntries, DateTime(2026, 5, 17, 14, 0));
    expect(list, isEmpty);
    expect(nextCourse(mockEntries, DateTime(2026, 5, 17, 14, 0)), isNull);
  });

  // 场景 4：周一 18:10（当日全部课程已结束，不跨天）
  test('场景4：当日课程全部结束', () {
    final list = todayCourses(mockEntries, DateTime(2026, 5, 11, 18, 10));
    expect(list.length, 3);
    expect(list.every((e) => e.status == CourseStatus.finished), isTrue);
    expect(nextCourse(mockEntries, DateTime(2026, 5, 11, 18, 10)), isNull);
  });

  // 必补测试 1：上课中状态
  test('恰好上课时刻算进行中', () {
    final list = todayCourses(mockEntries, DateTime(2026, 5, 11, 9, 30));
    expect(list[0].status, CourseStatus.ongoing);
  });

  test('上课中状态（1限进行中）', () {
    final list = todayCourses(mockEntries, DateTime(2026, 5, 11, 10, 0));
    expect(list[0].status, CourseStatus.ongoing);
    expect(list[0].course.name, '高等数学 II');
  });

  // 必补测试 2：当日全结束时 nextCourse 为 null
  test('当日全结束时 nextCourse 为 null', () {
    expect(nextCourse(mockEntries, DateTime(2026, 5, 11, 18, 10)), isNull);
    expect(nextCourse(mockEntries, DateTime(2026, 5, 11, 23, 59)), isNull);
  });

  // 边界：恰好下课时刻算已结束
  test('恰好下课时刻算已结束', () {
    final list = todayCourses(mockEntries, DateTime(2026, 5, 11, 11, 0));
    expect(list[0].status, CourseStatus.finished);
  });

  // 边界：越界 period 抛错，不静默丢弃
  test('越界 period 抛 ArgumentError', () {
    expect(
      () => todayCourses([
        const CourseEntry(weekday: 1, period: 0, name: '越界课', room: 'X'),
      ], DateTime(2026, 5, 11, 10, 0)),
      throwsArgumentError,
    );
    expect(
      () => todayCourses([
        const CourseEntry(weekday: 1, period: 6, name: '越界课', room: 'X'),
      ], DateTime(2026, 5, 11, 10, 0)),
      throwsArgumentError,
    );
  });

  test('越界 weekday 抛 ArgumentError', () {
    expect(
      () => todayCourses([
        const CourseEntry(weekday: 0, period: 1, name: '越界课', room: 'X'),
      ], DateTime(2026, 5, 11, 10, 0)),
      throwsArgumentError,
    );
    expect(
      () => todayCourses([
        const CourseEntry(weekday: 8, period: 1, name: '越界课', room: 'X'),
      ], DateTime(2026, 5, 11, 10, 0)),
      throwsArgumentError,
    );
  });

  // 边界：空列表
  test('空列表返回空且 nextCourse 为 null', () {
    expect(todayCourses([], DateTime(2026, 5, 11, 10, 0)), isEmpty);
    expect(nextCourse([], DateTime(2026, 5, 11, 10, 0)), isNull);
  });

  // 边界：同 period 多课按课程名排序
  test('同 period 多课按课程名排序', () {
    const entries = <CourseEntry>[
      CourseEntry(weekday: 1, period: 1, name: 'B课程', room: 'X'),
      CourseEntry(weekday: 1, period: 1, name: 'A课程', room: 'X'),
    ];
    final list = todayCourses(entries, DateTime(2026, 5, 11, 10, 0));
    expect(list.length, 2);
    expect(list[0].course.name, 'A课程');
    expect(list[1].course.name, 'B课程');
  });

  // 周日有补课数据时能显示（不再硬编码周日无课）
  test('周日有补课数据时能显示', () {
    const entries = <CourseEntry>[
      CourseEntry(weekday: 7, period: 1, name: '周日补课', room: 'X'),
    ];
    final list = todayCourses(entries, DateTime(2026, 5, 17, 10, 0));
    expect(list.length, 1);
    expect(list[0].status, CourseStatus.ongoing);
    expect(list[0].course.name, '周日补课');
  });

  // 返回值不可变
  test('返回值不可变', () {
    final list = todayCourses(mockEntries, DateTime(2026, 5, 11, 10, 0));
    expect(() => list.add(list[0]), throwsUnsupportedError);
  });

  // 分钟归一化：带秒/毫秒的 now 不影响边界判定
  test('带秒的 now 仍按分钟判定', () {
    final list = todayCourses(
      mockEntries,
      DateTime(2026, 5, 11, 9, 30, 45, 123),
    );
    expect(list[0].status, CourseStatus.ongoing);
  });

  group('nextCourse with cancelledPeriods', () {
    final monday = [
      CourseEntry(
        name: '数学',
        teacher: '山田先生',
        weekday: DateTime.monday,
        period: 1,
        room: 'B201',
      ),
      CourseEntry(
        name: '英語',
        teacher: '佐藤先生',
        weekday: DateTime.monday,
        period: 2,
        room: 'A101',
      ),
      CourseEntry(
        name: '物理',
        teacher: '鈴木先生',
        weekday: DateTime.monday,
        period: 3,
        room: 'C301',
      ),
    ];

    test('休讲的第一节被跳过，返回第二节', () {
      final next = nextCourse(
        monday,
        DateTime(2026, 12, 14, 8, 0),
        cancelledPeriods: {1},
      );
      expect(next?.course.name, '英語');
      expect(next?.course.period, 2);
    });

    test('休讲的是下一节时，指向再下一节', () {
      final next = nextCourse(
        monday,
        DateTime(2026, 12, 14, 10, 0),
        cancelledPeriods: {2},
      );
      expect(next?.course.name, '物理');
      expect(next?.course.period, 3);
    });

    test('当天全部休讲时返回 null', () {
      expect(
        nextCourse(
          monday,
          DateTime(2026, 12, 14, 8, 0),
          cancelledPeriods: {1, 2, 3},
        ),
        isNull,
      );
    });

    test('仅取消唯一未开始的课时返回 null', () {
      final next = nextCourse(
        monday,
        DateTime(2026, 12, 14, 12, 0),
        cancelledPeriods: {3},
      );
      expect(next, isNull);
    });
  });
}
