import 'dart:convert';

/// 「ページ構造を書き出す」调试导出的页面结构快照（第 7 轮）。
///
/// 内容由页内快照脚本（services/portal_scripts.dart 的
/// portalSnapshotFunctionBody）在页面侧完成脱敏后回传：标签与
/// 属性结构保留、文本已按字符类型替换、结构性关键词保留原样。
/// 本模型只负责把脚本回传值定型为可落盘的导出 JSON；导出文件
/// 的用途是日后把真实门户页面结构做成解析器测试夹具（fixture），
/// 夹具回归框架在 test/dom_fixture_test.dart，真实夹具待一次真
/// 登录运行后填充，仓库内的 synthetic 夹具只是流程验证样本，
/// 不冒充真实页面。
class DomSnapshotFrame {
  const DomSnapshotFrame({
    required this.framePath,
    required this.url,
    required this.tableCount,
    required this.html,
  });

  factory DomSnapshotFrame.fromJson(Map<dynamic, dynamic> json) {
    return DomSnapshotFrame(
      framePath: json['framePath']?.toString() ?? '',
      url: json['url']?.toString() ?? '',
      tableCount: json['tableCount'] is num
          ? (json['tableCount'] as num).toInt()
          : 0,
      html: json['html']?.toString() ?? '',
    );
  }

  /// 帧路径，如 top、top/iframe[0]。
  final String framePath;

  /// 去 query 的 URL。
  final String url;

  /// 该帧内的 table 总数。
  final int tableCount;

  /// 脱敏后的帧文档 HTML。
  final String html;

  Map<String, Object?> toJson() => {
    'framePath': framePath,
    'url': url,
    'tableCount': tableCount,
    'html': html,
  };
}

class DomSnapshot {
  const DomSnapshot({required this.frames});

  /// 由快照脚本的回传值构造。回传不是预期形状时抛
  /// [FormatException]，调用方按导出失败处理。
  factory DomSnapshot.fromScriptResult(Object? value) {
    if (value is! Map) {
      throw const FormatException('Snapshot script returned no result.');
    }
    final rawFrames = value['frames'];
    if (rawFrames is! List) {
      throw const FormatException('Snapshot script returned no frames.');
    }
    return DomSnapshot(
      frames: List.unmodifiable([
        for (final frame in rawFrames)
          if (frame is Map) DomSnapshotFrame.fromJson(frame),
      ]),
    );
  }

  final List<DomSnapshotFrame> frames;

  int get frameCount => frames.length;

  /// 全部帧 HTML 的拼接（与抓取层交解析器的拼接规约一致：
  /// 帧顺序即文档顺序，'\n' 连接），供夹具测试直接喂解析器。
  String get combinedHtml => frames.map((frame) => frame.html).join('\n');

  Map<String, Object?> toExportJson() => {
    'format': 'melos-dom-snapshot-1',
    'frameCount': frameCount,
    'frames': [for (final frame in frames) frame.toJson()],
  };

  String toExportJsonString() => jsonEncode(toExportJson());
}
