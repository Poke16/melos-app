import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/course_schedule_parser.dart';

/// 第 9 轮补充⑥⑦③：网格展开主干与季度标签的构造夹具回归。
///
/// 旧解析器按 DOM 顺序逐行数单元格：rowspan 连堂会让后续行
/// 左移错位、嵌套子表的行会混进外层网格。以下用例逐条钉死
/// 新主干的行为：跨节次不左移、嵌套隔离、罗马数字节次、
/// 一格多课拆分、午休分隔行不错位、集中講義汇总行跳过、
/// quarterTag 独立字段。
void main() {
  const parser = CourseScheduleParser();

  String page(String rows) =>
      '''
    <label><input type="radio" value="前期" checked>前期</label>
    <table>
      <tr><th>時限</th><th>月</th><th>火</th><th>水</th><th>木</th><th>金</th><th>土</th></tr>
      $rows
    </table>
  ''';

  const emptyCells =
      '<td>未登録</td><td>未登録</td><td>未登録</td>'
      '<td>未登録</td><td>未登録</td>';

  test('rowspan 连堂：后续行不左移，连堂按覆盖节次展开并记范围', () {
    final courses = parser.parse(
      page(
        '<tr><th>1限</th>'
        '<td rowspan="2">11111<br>連堂科目<br>教員A</td>'
        '$emptyCells</tr>'
        '<tr><th>2限</th>'
        '<td>22222<br>火曜科目<br>教員B</td>'
        '<td>未登録</td><td>未登録</td><td>未登録</td><td>未登録</td></tr>',
      ),
    );
    final consecutive = courses.where((c) => c.name == '連堂科目').toList();
    expect(consecutive, hasLength(2));
    expect(consecutive.map((c) => c.period), [1, 2]);
    expect(consecutive.every((c) => c.weekday == 1), isTrue);
    expect(consecutive.first.startPeriod, 1);
    expect(consecutive.first.endPeriod, 2);
    expect(consecutive.first.isConsecutive, isTrue);
    final tuesday = courses.singleWhere((c) => c.name == '火曜科目');
    expect(tuesday.weekday, 2);
    expect(tuesday.period, 2);
    expect(tuesday.isConsecutive, isFalse);
  });

  test('嵌套子表：子表行不混入外层网格，子表内容作为一门课解析', () {
    final courses = parser.parse(
      page(
        '<tr><th>1限</th>'
        '<td><table><tr><td>33333<br>嵌套科目<br>教員C</td></tr></table></td>'
        '$emptyCells</tr>',
      ),
    );
    expect(courses, hasLength(1));
    expect(courses.single.name, '嵌套科目');
    expect(courses.single.weekday, 1);
    expect(courses.single.period, 1);
    expect(courses.single.teacher, '教員C');
  });

  test('罗马数字节次：第Ⅱ限 / 第III限 识别为 2 / 3', () {
    final courses = parser.parse(
      page(
        '<tr><th>第Ⅱ限</th>'
        '<td>11111<br>罗马科目甲<br>教員A</td>$emptyCells</tr>'
        '<tr><th>第III限</th>'
        '<td>22222<br>罗马科目乙<br>教員B</td>$emptyCells</tr>',
      ),
    );
    expect(courses, hasLength(2));
    expect(courses[0].period, 2);
    expect(courses[1].period, 3);
  });

  test('一格多门课：嵌套子表两门课拆分', () {
    final courses = parser.parse(
      page(
        '<tr><th>1限</th>'
        '<td>'
        '<table><tr><td>11111<br>科目甲<br>教員甲</td></tr></table>'
        '<table><tr><td>22222<br>科目乙<br>教員乙</td></tr></table>'
        '</td>$emptyCells</tr>',
      ),
    );
    expect(courses.map((c) => c.name), ['科目甲', '科目乙']);
    expect(courses.every((c) => c.weekday == 1 && c.period == 1), isTrue);
  });

  test('一格多门课：hr 分隔的两门课拆分', () {
    final courses = parser.parse(
      page(
        '<tr><th>1限</th>'
        '<td>11111<br>科目甲<br>教員甲<hr>22222<br>科目乙<br>教員乙</td>'
        '$emptyCells</tr>',
      ),
    );
    expect(courses.map((c) => c.name), ['科目甲', '科目乙']);
  });

  test('午休空白分隔行不错位：其后课程仍落在自己的节次', () {
    final courses = parser.parse(
      page(
        '<tr><th>2限</th>'
        '<td>11111<br>午前科目<br>教員A</td>$emptyCells</tr>'
        '<tr><th>昼休み</th>'
        '<td></td><td></td><td></td><td></td><td></td><td></td></tr>'
        '<tr><th>3限</th>'
        '<td>22222<br>午後科目<br>教員B</td>$emptyCells</tr>',
      ),
    );
    expect(courses, hasLength(2));
    expect(courses[0].period, 2);
    expect(courses[1].name, '午後科目');
    expect(courses[1].period, 3);
  });

  test('集中講義汇总行（单格跨列）跳过不误解析、整表不失败', () {
    final courses = parser.parse(
      page(
        '<tr><th>1限</th>'
        '<td>11111<br>通常科目<br>教員A</td>$emptyCells</tr>'
        '<tr><td colspan="7">集中講義：架空集中科目は別途通知する</td></tr>',
      ),
    );
    expect(courses, hasLength(1));
    expect(courses.single.name, '通常科目');
  });

  test('quarterTag：[1Q] /（2Q）/ 前後半 前缀剥离为独立字段', () {
    final courses = parser.parse(
      page(
        '<tr><th>1限</th>'
        '<td>11111<br>[1Q] 季度科目<br>教員Q</td>'
        '<td>22222<br>（2Q）第二季度科目<br>教員Q</td>'
        '<td>33333<br>前後半 半期科目<br>教員Q</td>'
        '<td>未登録</td><td>未登録</td><td>未登録</td></tr>',
      ),
    );
    expect(courses, hasLength(3));
    expect(courses[0].name, '季度科目');
    expect(courses[0].quarterTag, '1Q');
    expect(courses[1].name, '第二季度科目');
    expect(courses[1].quarterTag, '2Q');
    expect(courses[2].name, '半期科目');
    expect(courses[2].quarterTag, '前後半');
  });

  test('隔週标签保留原文在科目名里，不被剥离', () {
    final courses = parser.parse(
      page(
        '<tr><th>1限</th>'
        '<td>11111<br>隔週 隔週開講科目<br>教員Q</td>$emptyCells</tr>',
      ),
    );
    expect(courses.single.quarterTag, isNull);
    expect(courses.single.name, contains('隔週'));
    expect(courses.single.name, contains('隔週開講科目'));
  });
}
