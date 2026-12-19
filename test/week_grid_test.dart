import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/week_grid.dart';

void main() {
  // 虚构示例数据；无真实课程或人员信息。
  const entries = <CourseEntry>[
    CourseEntry(
      weekday: 1,
      period: 1,
      name: '架空数学导论',
      room: '架空教室 101',
      teacher: '架空担当教員 A',
    ),
    CourseEntry(
      weekday: 1,
      period: 1,
      name: '架空言語文化',
      room: '架空教室 202',
      teacher: '架空担当教員 B',
    ),
    CourseEntry(weekday: 3, period: 3, name: '架空物理入門', room: '架空教室 303'),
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
    expect(
      conflict.map((c) => c.name).toSet(),
      containsAll({'架空数学导论', '架空言語文化'}),
    );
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
        const CourseEntry(weekday: 7, period: 1, name: '架空越界课程', room: '架空教室'),
      ]),
      throwsArgumentError,
    );
  });

  test('period 越界抛 ArgumentError', () {
    expect(
      () => buildWeekGrid([
        const CourseEntry(weekday: 1, period: 0, name: '架空越界课程', room: '架空教室'),
      ]),
      throwsArgumentError,
    );
  });
}
