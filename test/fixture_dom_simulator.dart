import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:melos_app/models/html_table_grid.dart';

/// 夹具 DOM 模拟器（第 9 轮补充⑤测试台）。
///
/// 用 package:html 在内存里复刻 extractFragmentsScript 的
/// 跨帧语义——空文档过滤、嵌套命中去重、UTF-8 字节统计、
/// 密码框/会话超时信号、学期识别——产出与脚本回传同形状的
/// extractPayload，让「提取 → 真解析器 → 四态裁决」整条链
/// 能在 flutter test 里跑。字节数按模拟器自身的序列化计
/// （与浏览器 outerHTML 可能有个别字符差异），链路语义的
/// 回归在这里验，脚本本体的字节精确性在 js_checks 验。
class FixtureFrameInput {
  const FixtureFrameInput({
    required this.path,
    required this.url,
    required this.html,
  });

  final String path;
  final String url;
  final String html;
}

class FixtureDomSimulator {
  const FixtureDomSimulator._();

  static final RegExp _sessionTimeoutPattern = RegExp(
    'セッションがタイムアウト|有効期限が切れ|再度ログイン|ログインし直して',
  );

  /// 模拟一次提取，返回与脚本回传同键名的 payload。
  static Map<String, Object?> simulateExtraction({
    required List<FixtureFrameInput> frames,
    required String target,
  }) {
    var totalHtmlBytes = 0;
    var accessibleFrames = 0;
    var hasPasswordInput = false;
    var hasSessionTimeout = false;
    String? pageTerm;
    final fragments = <String>[];
    final frameDetails = <Map<String, Object?>>[];
    final fallbackHtml = <String>[];

    for (final frame in frames) {
      final document = html_parser.parse(frame.html);
      final body = document.body;
      final normalizedText = (body?.text ?? '').replaceAll(
        RegExp(r'\s+'),
        '',
      );
      final isEmpty =
          body == null ||
          (body.children.isEmpty && normalizedText.isEmpty) ||
          (_isBlankUrl(frame.url) && (body.children.isEmpty));
      final outerHtml = document.documentElement?.outerHtml ?? '';
      final htmlBytes = utf8.encode(outerHtml).length;
      final tables = document.querySelectorAll('table');
      final hits = _dedupeNested(
        tables.where((table) => _isTargetTable(table, target)).toList(),
      );
      var rowCount = 0;
      for (final hit in hits) {
        rowCount += HtmlTableGridExpander.directRows(hit).length;
      }
      if (!isEmpty) {
        accessibleFrames++;
        totalHtmlBytes += htmlBytes;
        fallbackHtml.add(outerHtml);
        if (document.querySelector('input[type="password"]') != null) {
          hasPasswordInput = true;
        }
        if (_sessionTimeoutPattern.hasMatch(body.text)) {
          hasSessionTimeout = true;
        }
        pageTerm ??= _selectedTerm(document);
        for (final hit in hits) {
          fragments.add(hit.outerHtml);
        }
      }
      frameDetails.add({
        'path': frame.path,
        'url': frame.url,
        'crossOrigin': false,
        'empty': isEmpty,
        'htmlBytes': isEmpty ? 0 : htmlBytes,
        'tableCount': tables.length,
        'hitCount': isEmpty ? 0 : hits.length,
        'rowCount': isEmpty ? 0 : rowCount,
      });
    }

    final hitContainerCount = frameDetails.fold<int>(
      0,
      (sum, detail) => sum + (detail['hitCount'] as int),
    );
    final rawRowCount = frameDetails.fold<int>(
      0,
      (sum, detail) => sum + (detail['rowCount'] as int),
    );
    final onLoginPage =
        hasPasswordInput || frames.any((f) => f.url.contains('login'));
    return {
      'target': target,
      'totalHtmlBytes': totalHtmlBytes,
      'accessibleFrames': accessibleFrames,
      'crossOriginFrames': 0,
      'hasPasswordInput': hasPasswordInput,
      'hasSessionTimeout': hasSessionTimeout,
      'onLoginPage': onLoginPage,
      'fragments': fragments,
      'frameDetails': frameDetails,
      'html': fragments.isNotEmpty
          ? fragments.join('\n')
          : fallbackHtml.join('\n'),
      'hitContainerCount': hitContainerCount,
      'rawRowCount': rawRowCount,
      'pageTerm': pageTerm,
      'pageUrl': frames.isEmpty ? null : frames.first.url,
      'pageTitle': null,
      'finishReason': hitContainerCount > 0 ? 'hit' : 'timeout',
      'elapsedMs': 0,
    };
  }

  static bool _isBlankUrl(String url) =>
      url.isEmpty ||
      url == 'about:blank' ||
      url == 'nullblank' ||
      url.endsWith('/nullblank');

  static List<dom.Element> _dedupeNested(List<dom.Element> hits) {
    return hits
        .where(
          (hit) =>
              !hits.any((other) => other != hit && _containsNode(other, hit)),
        )
        .toList();
  }

  static bool _containsNode(dom.Element ancestor, dom.Element node) {
    var current = node.parent;
    while (current != null) {
      if (current == ancestor) return true;
      current = current.parent;
    }
    return false;
  }

  static bool _isTargetTable(dom.Element table, String target) {
    return target == 'notices'
        ? _isNoticeTable(table)
        : _isScheduleTable(table);
  }

  static String _normalize(String value) =>
      value.replaceAll(RegExp(r'\s+'), '');

  static bool _isScheduleTable(dom.Element table) {
    final rows = HtmlTableGridExpander.directRows(table);
    final hasWeekdays = rows.any((row) {
      final labels = HtmlTableGridExpander.directCells(
        row,
      ).map((cell) => _normalize(cell.text)).toList();
      return const [
        '月',
        '火',
        '水',
        '木',
        '金',
        '土',
      ].every((day) => labels.any((label) => label.startsWith(day)));
    });
    final hasPeriods = rows.any(
      (row) => HtmlTableGridExpander.directCells(row).any(
        (cell) =>
            cell.localName == 'th' &&
            RegExp(r'^第?[1-5]時?限').hasMatch(_normalize(cell.text)),
      ),
    );
    return hasWeekdays && hasPeriods;
  }

  static bool _isNoticeTable(dom.Element table) {
    final rows = HtmlTableGridExpander.directRows(table);
    if (rows.isEmpty) return false;
    final headers = HtmlTableGridExpander.directCells(
      rows.first,
    ).map((cell) => _normalize(cell.text)).toList();
    final hasDate = headers.any(
      (header) => const ['日付', '掲載日', '公開日', '掲示日', '投稿日'].any(header.contains),
    );
    final hasTitle = headers.any(
      (header) => const ['タイトル', '件名', '表題', '標題'].any(header.contains),
    );
    final hasDateTitleRow = rows.skip(1).any((row) {
      final cells = HtmlTableGridExpander.directCells(row);
      return cells.length >= 2 &&
          RegExp(
            r'^\d{4}[/-]\d{1,2}[/-]\d{1,2}',
          ).hasMatch(_normalize(cells[0].text)) &&
          _normalize(cells[1].text).isNotEmpty;
    });
    return (hasDate && hasTitle) || hasDateTitleRow;
  }

  static String? _termFromText(String value) {
    final text = _normalize(value);
    final first = text.contains('前期');
    final second = text.contains('後期');
    if (first == second) return null;
    return first ? 'first' : 'second';
  }

  /// 与脚本 selectedTermIn 同口径：元素自身文本优先，父级
  /// 文本只作兜底（第 7 轮学期判定 bug 的修法，模拟器同步）。
  static String? _selectedTerm(dom.Document document) {
    for (final element in document.querySelectorAll('*')) {
      final isChecked =
          (element.localName == 'input' || element.localName == 'option') &&
          element.attributes.containsKey('checked');
      final isMarked =
          element.attributes['aria-selected'] == 'true' ||
          element.attributes['aria-pressed'] == 'true' ||
          (element.classes.contains('active') ||
              element.classes.contains('selected'));
      if (!isChecked && !isMarked) continue;
      final ownTerm = _termFromText(
        '${element.text} ${element.attributes['value'] ?? ''}',
      );
      if (ownTerm != null) return ownTerm;
      final parent = element.parent;
      if (parent != null) {
        final parentTerm = _termFromText(parent.text);
        if (parentTerm != null) return parentTerm;
      }
    }
    return null;
  }
}
