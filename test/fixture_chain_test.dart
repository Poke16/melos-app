import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/capture_diagnostics.dart';
import 'package:melos_app/models/course_schedule_parser.dart';
import 'package:melos_app/models/dom_snapshot.dart';
import 'package:melos_app/models/portal_content_parser.dart';
import 'package:melos_app/models/week_grid.dart';

import 'fixture_dom_simulator.dart';

/// 第 9 轮补充⑤：夹具驱动的整链测试——模拟提取 → 真解析器
/// → 四态裁决。第 3 组四态变体用第 8 轮构造夹具/内联变体
/// 现在跑；第 1、2 组真机夹具（portal_timetable_real.json /
/// portal_notices_real.json）等新版导出回传后自动生效，
/// 文件缺失时跳过（不因还没导出而红）。调度环节由
/// background_task_scheduler_test 单独覆盖，就绪等待由
/// js_checks 覆盖，这里验提取之后的链路。
void main() {
  List<FixtureFrameInput> framesOf(DomSnapshot snapshot) {
    return [
      for (final frame in snapshot.frames)
        FixtureFrameInput(
          path: frame.framePath,
          url: frame.url,
          html: frame.html,
        ),
    ];
  }

  DomSnapshot loadFixture(String name) {
    final file = File('test/fixtures/dom/$name');
    final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    return DomSnapshot.fromScriptResult(decoded['snapshot']);
  }

  /// 课表链：模拟提取 → 解析 → 四态裁决，计数口径与 main 的
  /// _readSchedule 完全一致：以目标学期调 parseSchedule 得
  /// rawCount，页面学期（诊断 pageTerm）与目标学期明确不符
  /// 时接纳数归 0（filteredOut）。
  ({
    CaptureOutcome outcome,
    ParsedEmptyKind? emptyKind,
    int wantedCount,
    int pageCount,
  })
  runScheduleChain(List<FixtureFrameInput> frames, AcademicTerm wantedTerm) {
    final payload = FixtureDomSimulator.simulateExtraction(
      frames: frames,
      target: 'schedule',
    );
    final diagnostics = CaptureDiagnostics.fromScriptResult(payload);
    final html = payload['html'] as String;
    int? parsedCount;
    try {
      parsedCount = const CourseScheduleParser()
          .parseSchedule(html, term: wantedTerm)
          .courses
          .length;
    } on ScheduleParseException {
      parsedCount = null;
    }
    final rawCount = parsedCount ?? 0;
    final wantedString = wantedTerm == AcademicTerm.first ? 'first' : 'second';
    final termMismatch =
        diagnostics.pageTerm != null && diagnostics.pageTerm != wantedString;
    final filteredCount = termMismatch ? 0 : rawCount;
    final outcome = classifyCaptureOutcome(
      diagnostics: diagnostics,
      parsedCount: parsedCount,
      rawParsedCount: rawCount,
      filteredCount: filteredCount,
    );
    return (
      outcome: outcome,
      emptyKind: outcome == CaptureOutcome.parsedEmpty
          ? classifyParsedEmptyKind(
              rawParsedCount: rawCount,
              filteredCount: filteredCount,
            )
          : null,
      wantedCount: filteredCount,
      pageCount: rawCount,
    );
  }

  group('第 3 组：四态变体（构造夹具/内联变体）', () {
    test('blank 帧 → 态1 pageNotCaptured', () {
      final result = runScheduleChain(const [
        FixtureFrameInput(path: 'top', url: 'nullblank', html: ''),
        FixtureFrameInput(path: 'top/iframe[0]', url: 'nullblank', html: ''),
      ], AcademicTerm.second);
      expect(result.outcome, CaptureOutcome.pageNotCaptured);
    });

    test('外壳未加载夹具（零命中、字节非 0）→ 态2 structureMissing', () {
      final snapshot = loadFixture('portal-home-shell-unloaded.json');
      final result = runScheduleChain(framesOf(snapshot), AcademicTerm.second);
      expect(result.outcome, CaptureOutcome.structureMissing);
    });

    test('已加载夹具 + 学期不符 → 态3 parsedEmpty/filteredOut', () {
      final snapshot = loadFixture('portal-home-shell-loaded.json');
      final result = runScheduleChain(framesOf(snapshot), AcademicTerm.first);
      expect(result.outcome, CaptureOutcome.parsedEmpty);
      expect(result.emptyKind, ParsedEmptyKind.filteredOut);
      expect(result.pageCount, greaterThanOrEqualTo(3));
      expect(result.wantedCount, 0);
    });

    test('已加载夹具 + 学期相符 → success（整链通）', () {
      final snapshot = loadFixture('portal-home-shell-loaded.json');
      final result = runScheduleChain(framesOf(snapshot), AcademicTerm.second);
      expect(result.outcome, CaptureOutcome.success);
      expect(result.wantedCount, greaterThanOrEqualTo(3));
    });
  });

  group('第 1、2 组：真机夹具（待新版导出回传）', () {
    void realFixtureChain({required String fileName, required String target}) {
      final file = File('test/fixtures/dom/$fileName');
      if (!file.existsSync()) {
        markTestSkipped('等待真机导出 $fileName');
        return;
      }
      final raw = file.readAsStringSync();
      // 脱敏校验：真实夹具不得含 7 位以上连续数字（学号/
      // 电话/证件类），真夹具进来时自动生效。
      expect(
        RegExp(r'\d{7,}').hasMatch(raw),
        isFalse,
        reason: '夹具疑似未脱敏：含 7 位以上连续数字',
      );
      final snapshot = loadFixture(fileName);
      final payload = FixtureDomSimulator.simulateExtraction(
        frames: framesOf(snapshot),
        target: target,
      );
      final html = payload['html'] as String;
      expect(payload['hitContainerCount'], greaterThan(0));
      if (target == 'schedule') {
        final schedule = const CourseScheduleParser().parseSchedule(html);
        expect(schedule.courses, isNotEmpty);
      } else {
        final notices = const PortalNoticeParser().parse(html);
        expect(notices, isNotEmpty);
      }
    }

    test('真机课表夹具：提取 → 解析产出条目', () {
      realFixtureChain(
        fileName: 'portal_timetable_real.json',
        target: 'schedule',
      );
    });

    test('真机通知夹具：提取 → 解析产出条目', () {
      realFixtureChain(fileName: 'portal_notices_real.json', target: 'notices');
    });
  });
}
