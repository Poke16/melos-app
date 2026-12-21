import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/dom_snapshot.dart';
import 'package:melos_app/services/dom_snapshot_exporter.dart';

/// 第 7 轮：「ページ構造を書き出す」的定型与导出流程。
/// 脱敏规则本身在页内脚本里，由 tool/js_checks 的 jsdom 验证
/// 覆盖；这里验 Dart 侧：脚本回传定型、导出 JSON 形状、落盘。
void main() {
  final scriptResult = {
    'frameCount': 2,
    'frames': [
      {
        'framePath': 'top',
        'url': 'https://example.jp/campusportal.do',
        'tableCount': 1,
        'html': '<html><body><table></table></body></html>',
      },
      {
        'framePath': 'top/iframe[0]',
        'url': 'https://example.jp/portal.do',
        'tableCount': 3,
        'html': '<html><body><p>文文</p></body></html>',
      },
    ],
  };

  group('DomSnapshot.fromScriptResult', () {
    test('回传定型：帧数、路径、表数、HTML 齐全', () {
      final snapshot = DomSnapshot.fromScriptResult(scriptResult);
      expect(snapshot.frameCount, 2);
      expect(snapshot.frames[1].framePath, 'top/iframe[0]');
      expect(snapshot.frames[1].tableCount, 3);
      expect(snapshot.combinedHtml, contains('<table>'));
      expect(snapshot.combinedHtml, contains('文文'));
    });

    test('回传不是 Map 时抛 FormatException', () {
      expect(
        () => DomSnapshot.fromScriptResult(null),
        throwsFormatException,
      );
      expect(
        () => DomSnapshot.fromScriptResult({'frames': 'nope'}),
        throwsFormatException,
      );
    });

    test('导出 JSON：格式标记与帧数一致，可往返解析', () {
      final snapshot = DomSnapshot.fromScriptResult(scriptResult);
      final decoded =
          jsonDecode(snapshot.toExportJsonString()) as Map<String, dynamic>;
      expect(decoded['format'], 'melos-dom-snapshot-1');
      expect(decoded['frameCount'], 2);
      final roundTrip = DomSnapshot.fromScriptResult(decoded);
      expect(roundTrip.frameCount, 2);
      expect(roundTrip.frames.first.html, snapshot.frames.first.html);
    });
  });

  group('DomSnapshotExporter', () {
    test('保存到指定目录：文件名带前缀，内容可解析回快照', () async {
      final directory = await Directory.systemTemp.createTemp(
        'melos_snapshot_test',
      );
      addTearDown(() => directory.delete(recursive: true));
      final exporter = DomSnapshotExporter(
        directoryProvider: () async => directory,
      );
      final snapshot = DomSnapshot.fromScriptResult(scriptResult);
      final file = await exporter.save(
        snapshot,
        now: DateTime(2026, 12, 16, 10, 30),
      );
      expect(await file.exists(), isTrue);
      expect(file.path, contains('melos-dom-snapshot-'));
      final decoded =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      expect(decoded['format'], 'melos-dom-snapshot-1');
      expect(decoded['frameCount'], 2);
    });

    test('第 8 轮：带 label 保存，同秒多目标不互相覆盖', () async {
      final directory = await Directory.systemTemp.createTemp(
        'melos_snapshot_test',
      );
      addTearDown(() => directory.delete(recursive: true));
      final exporter = DomSnapshotExporter(
        directoryProvider: () async => directory,
      );
      final snapshot = DomSnapshot.fromScriptResult(scriptResult);
      final now = DateTime(2026, 12, 16, 10, 30);
      final noticesFile = await exporter.save(
        snapshot,
        now: now,
        label: 'notices',
      );
      final scheduleFile = await exporter.save(
        snapshot,
        now: now,
        label: 'schedule',
      );
      expect(noticesFile.path, endsWith('-notices.json'));
      expect(scheduleFile.path, endsWith('-schedule.json'));
      expect(noticesFile.path, isNot(scheduleFile.path));
      expect(await noticesFile.exists(), isTrue);
      expect(await scheduleFile.exists(), isTrue);
    });
  });
}
