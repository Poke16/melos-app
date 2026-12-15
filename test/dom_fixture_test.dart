import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/course_schedule_parser.dart';
import 'package:melos_app/models/dom_snapshot.dart';
import 'package:melos_app/models/portal_content_parser.dart';
import 'package:melos_app/models/week_grid.dart';

/// 第 7 轮：DOM 夹具回归框架。
///
/// 读 test/fixtures/dom/*.json（格式见该目录 README）：把夹具里
/// 脱敏快照的帧 HTML 拼接后喂给真实解析器，按 expectations
/// 断言条数下限。当前目录里只有 synthetic 样本（人工模拟页，
/// 只验证流水线）；真实夹具待一次真登录运行用「ページ構造を
/// 書き出す」导出后填充——填充时不需要改本文件，放进 JSON 并
/// 写好 expectations 即可自动纳入回归。
void main() {
  final fixtureDir = Directory('test/fixtures/dom');
  final fixtureFiles = fixtureDir
      .listSync()
      .whereType<File>()
      .where((file) => file.path.endsWith('.json'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  test('夹具目录存在且至少有 synthetic 样本', () {
    expect(fixtureDir.existsSync(), isTrue);
    expect(fixtureFiles, isNotEmpty);
  });

  for (final file in fixtureFiles) {
    test('夹具回归：${file.path}', () {
      final decoded =
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final snapshotJson = decoded['snapshot'];
      expect(
        snapshotJson,
        isA<Map>(),
        reason: '夹具缺少 snapshot 段：${file.path}',
      );
      final snapshot = DomSnapshot.fromScriptResult(snapshotJson);
      expect(snapshot.frameCount, greaterThan(0));
      final html = snapshot.combinedHtml;
      final expectations =
          (decoded['expectations'] as Map?)?.cast<String, dynamic>() ??
          const <String, dynamic>{};

      final noticesMin = expectations['noticesMin'];
      if (noticesMin is int) {
        final notices = const PortalNoticeParser().parse(html);
        expect(
          notices.length,
          greaterThanOrEqualTo(noticesMin),
          reason: '通知解析条数低于夹具期望：${file.path}',
        );
      }
      final scheduleMin = expectations['scheduleMin'];
      if (scheduleMin is int) {
        final term = switch (expectations['scheduleTerm']) {
          'first' => AcademicTerm.first,
          _ => AcademicTerm.second,
        };
        final schedule = const CourseScheduleParser().parseSchedule(
          html,
          term: term,
        );
        expect(
          schedule.courses.length,
          greaterThanOrEqualTo(scheduleMin),
          reason: '课表解析条数低于夹具期望：${file.path}',
        );
      }
    });
  }
}
