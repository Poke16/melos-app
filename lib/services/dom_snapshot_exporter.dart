import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/dom_snapshot.dart';

/// 把页面结构快照保存成本地 JSON 文件（第 7 轮）。
///
/// 默认存到应用文档目录，文件名带时间戳；保存后由 UI 把完整
/// 路径展示给用户取出（也可整段 JSON 复制）。目录提供者可注入，
/// 供单测用临时目录验证导出流程。
class DomSnapshotExporter {
  const DomSnapshotExporter({this.directoryProvider});

  /// 目标目录提供者；null 时用应用文档目录。
  final Future<Directory> Function()? directoryProvider;

  /// [label] 为文件名后缀（如 notices / schedule）：第 8 轮起
  /// 一次导出可含多个目标功能页，同秒保存多份时靠 label 区分，
  /// 不再互相覆盖。
  Future<File> save(
    DomSnapshot snapshot, {
    DateTime? now,
    String? label,
  }) async {
    final provider = directoryProvider ?? getApplicationDocumentsDirectory;
    final directory = await provider();
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    final stamp = (now ?? DateTime.now())
        .toIso8601String()
        .replaceAll(RegExp(r'[:.]'), '-')
        .split('T')
        .join('-')
        .replaceAll(RegExp(r'-\d{3}.*$'), '');
    final suffix = label == null ? '' : '-$label';
    final file = File(
      '${directory.path}/melos-dom-snapshot-$stamp$suffix.json',
    );
    await file.writeAsString(snapshot.toExportJsonString(), flush: true);
    return file;
  }
}
