import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/week_grid.dart';

void main() {
  // 虚构示例数据（与 Claude 原稿自测同一批）
  const entries = <CourseEntry>[
    CourseEntry(
        weekday: 1, period: 1, name: '高等数学', room: 'A101', teacher: '王老师'),
    CourseEntry(
        weekday: 1, period: 1, name: '大学英语', room: 'B202', teacher: '李老师'),
    CourseEntry(weekday: 3, period: 3, name: '大学物理', room: 'C303'),
  ];

  test('网格形状为 5 行 x 6 列', () {
    final grid = buildWeekGrid(entries);
    expect(grid.length, kPeriods);
    expect(grid.every((row) => row.length == kWeekdays), isTrue);
  });

  test('冲突格保留全部课程', () {
    final grid = buildWeekGrid(entries);
    final conflict = grid[0][0];
    expect(conflict.length, 2);
    expect(conflict.map((c) => c.name).toSet(),
        containsAll({'高等数学', '大学英语'}));
  });

  test('空格为空列表', () {
    final grid = buildWeekGrid(entries);
    expect(grid[1][5], isEmpty);
  });

  test('单课格 teacher 可空', () {
    final grid = buildWeekGrid(entries);
    expect(grid[2][2].single.teacher, isNull);
  });

  test('weekday 越界抛 ArgumentError', () {
    expect(
        () => buildWeekGrid([
              const CourseEntry(weekday: 7, period: 1, name: '越界课', room: 'X'),
            ]),
        throwsArgumentError);
  });

  test('period 越界抛 ArgumentError', () {
    expect(
        () => buildWeekGrid([
              const CourseEntry(weekday: 1, period: 0, name: '越界课', room: 'X'),
            ]),
        throwsArgumentError);
  });
}
