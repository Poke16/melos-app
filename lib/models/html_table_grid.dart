import 'package:html/dom.dart';

/// HTML 表格二维网格展开器（第 9 轮补充⑥，CampusSquare 课表
/// 解析的主干）。
///
/// 浏览器渲染表格时，rowspan/colspan 单元格会占住后续行列的
/// 坐标；按 DOM 顺序逐行数单元格（旧解析器的做法）会在有
/// 跨节次连堂课时把后续行的单元格整体左移、错位到别的星期
/// 列下。本展开器用稀疏坐标映射还原真实网格：每个单元格按
/// colspan 向右展开、按 rowspan 向下占位，后续行先填上方
/// 跨行占位再放本行单元格，返回的 grid[行][列] 与视觉网格
/// 严格对齐（同一 Element 会在它覆盖的每个坐标上重复出现，
/// 调用方按「元素+列」去重、只在起源行处理）。
///
/// 行只取表格的直接子 tr（经 thead/tbody/tfoot 分组时取分组
/// 的直接子 tr）：单元格内嵌套的子表是独立表格、其行绝不
/// 混进外层网格——旧解析器用 querySelectorAll('tr') 会把
/// 嵌套子表的行也当成课表行（无时限表头时整表解析失败），
/// 本展开器从结构上隔离。
class HtmlTableGridExpander {
  const HtmlTableGridExpander();

  /// 表格的直接行（外层行）：table 的直接子 tr，加上
  /// thead/tbody/tfoot 直接子 tr，按文档顺序。
  static List<Element> directRows(Element table) {
    final rows = <Element>[];
    for (final child in table.children) {
      if (child.localName == 'tr') {
        rows.add(child);
      } else if (child.localName == 'thead' ||
          child.localName == 'tbody' ||
          child.localName == 'tfoot') {
        rows.addAll(child.children.where((row) => row.localName == 'tr'));
      }
    }
    return rows;
  }

  /// 行的直接单元格（th/td）。
  static List<Element> directCells(Element row) => row.children
      .where((cell) => cell.localName == 'th' || cell.localName == 'td')
      .toList();

  /// 单元格的 span 值（colspan/rowspan），缺失或非法时为 1。
  static int spanOf(Element cell, String attribute) {
    final value = int.tryParse(cell.attributes[attribute] ?? '');
    return value == null || value < 1 ? 1 : value;
  }

  /// 把表格展开成坐标对齐的二维网格。
  ///
  /// 返回 grid[行下标][列下标]：被 rowspan/colspan 覆盖的
  /// 坐标上是同一个单元格 Element；没有任何单元格覆盖的
  /// 坐标为 null。每行的长度 = 该行实际占到的最右列 + 1，
  /// 行与行之间长度可不同，调用方按列下标取值前先判界。
  List<List<Element?>> expand(Element table) {
    final rows = directRows(table);
    final grid = <List<Element?>>[];
    // 跨行占位：行下标 → （列下标 → 单元格）。
    final carried = <int, Map<int, Element>>{};
    for (var r = 0; r < rows.length; r++) {
      final occupied = <int, Element>{...?carried[r]};
      var column = 0;
      for (final cell in directCells(rows[r])) {
        while (occupied.containsKey(column)) {
          column++;
        }
        final colspan = spanOf(cell, 'colspan');
        final rowspan = spanOf(cell, 'rowspan');
        for (var dc = 0; dc < colspan; dc++) {
          occupied[column + dc] = cell;
          if (rowspan > 1) {
            for (var dr = 1; dr < rowspan; dr++) {
              carried.putIfAbsent(r + dr, () => <int, Element>{})[column + dc] =
                  cell;
            }
          }
        }
        column += colspan;
      }
      if (occupied.isEmpty) {
        grid.add(const []);
        continue;
      }
      final maxColumn = occupied.keys.reduce((a, b) => a > b ? a : b);
      grid.add(
        List<Element?>.generate(maxColumn + 1, (index) => occupied[index]),
      );
    }
    return grid;
  }
}
