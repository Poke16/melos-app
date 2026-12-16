import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/capture_diagnostics.dart';
import 'package:melos_app/models/course_schedule_parser.dart';
import 'package:melos_app/models/dom_snapshot.dart';
import 'package:melos_app/models/portal_content_parser.dart';
import 'package:melos_app/models/week_grid.dart';

/// 第 8 轮：main-frame 两阶段夹具回归 + 就绪等待结果定型。
///
/// 夹具按 2026-12-16 真机导出的真实门户首页快照的结构特征
/// 人工构造（见 test/fixtures/dom/README.md，不是快照原文）：
/// 第一阶段是 portlet 外壳 + #main-frame 空 iframe（真实导出
/// 当时的形态），第二阶段是 iframe 里已加载进履修登録状況照会。
/// 断言的要害：未加载时抓到的只是外壳——两个解析器都必须
/// 失败、四态必须落 structureMissing，绝不能误判 success；
/// 加载后必须能从 iframe 帧文档里解析出课表。
void main() {
  DomSnapshot loadFixture(String name) {
    final file = File('test/fixtures/dom/$name');
    final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    return DomSnapshot.fromScriptResult(decoded['snapshot']);
  }

  group('第一阶段：外壳 + 空 iframe（未加载）', () {
    final snapshot = loadFixture('portal-home-shell-unloaded.json');

    test('帧结构与真实快照一致：2 帧、iframe 空白', () {
      expect(snapshot.frameCount, 2);
      expect(snapshot.frames[1].framePath, 'top/iframe[0]');
      expect(snapshot.frames[1].url, 'nullblank');
      expect(snapshot.frames[1].tableCount, 0);
      expect(snapshot.frames[0].tableCount, 4);
    });

    test('通知解析器对外壳必然失败（不产出假数据）', () {
      expect(
        () => const PortalNoticeParser().parse(snapshot.combinedHtml),
        throwsA(isA<PortalContentParseException>()),
      );
    });

    test('课表解析器对外壳必然失败（不产出假数据）', () {
      expect(
        () => const CourseScheduleParser().parseSchedule(
          snapshot.combinedHtml,
          term: AcademicTerm.second,
        ),
        throwsA(isA<ScheduleParseException>()),
      );
    });

    test('四态判定：字节非 0 但零命中 → structureMissing，不是 success', () {
      final diagnostics = CaptureDiagnostics(
        finishReason: 'timeout',
        elapsedMs: 5000,
        totalHtmlBytes: snapshot.combinedHtml.length,
        accessibleFrameCount: 2,
        crossOriginFrameCount: 0,
        hitContainerCount: 0,
        rawRowCount: 0,
        onLoginPage: false,
        pageTerm: null,
        frames: const [],
        mainFrameReady: false,
      );
      final outcome = classifyCaptureOutcome(
        diagnostics: diagnostics,
        parsedCount: null,
        rawParsedCount: 0,
        filteredCount: 0,
      );
      expect(outcome, CaptureOutcome.structureMissing);
    });
  });

  group('第二阶段：iframe 已加载功能页', () {
    final snapshot = loadFixture('portal-home-shell-loaded.json');

    test('从 iframe 帧文档能解析出课表（≥3 条）', () {
      final frameHtml = snapshot.frames[1].html;
      final schedule = const CourseScheduleParser().parseSchedule(
        frameHtml,
        term: AcademicTerm.second,
      );
      expect(schedule.courses.length, greaterThanOrEqualTo(3));
    });

    test('拼接 HTML 同样能解析出课表', () {
      final schedule = const CourseScheduleParser().parseSchedule(
        snapshot.combinedHtml,
        term: AcademicTerm.second,
      );
      expect(schedule.courses.length, greaterThanOrEqualTo(3));
    });

    test('四态判定：命中且过滤后有条数 → success', () {
      final diagnostics = CaptureDiagnostics(
        finishReason: 'hit',
        elapsedMs: 300,
        totalHtmlBytes: snapshot.combinedHtml.length,
        accessibleFrameCount: 2,
        crossOriginFrameCount: 0,
        hitContainerCount: 1,
        rawRowCount: 3,
        onLoginPage: false,
        pageTerm: 'second',
        frames: const [],
        mainFrameReady: true,
        mainFrameUrl: 'https://melos-s.nagoya-ku.ac.jp/campusweb/campussquare.do',
      );
      final outcome = classifyCaptureOutcome(
        diagnostics: diagnostics,
        parsedCount: 3,
        rawParsedCount: 3,
        filteredCount: 3,
      );
      expect(outcome, CaptureOutcome.success);
    });
  });

  group('MainFrameReadiness 定型', () {
    test('就绪回传：ready、帧路径、帧诊断齐全', () {
      final readiness = MainFrameReadiness.fromScriptResult({
        'ready': true,
        'finishReason': 'ready',
        'elapsedMs': 800,
        'framePath': 'top/iframe[0]',
        'frameUrl': 'https://melos-s.nagoya-ku.ac.jp/campusweb/campussquare.do',
        'pageTerm': 'second',
        'termAtStart': 'first',
        'frames': [
          {
            'path': 'top/iframe[0]',
            'url':
                'https://melos-s.nagoya-ku.ac.jp/campusweb/campussquare.do',
            'crossOrigin': false,
            'htmlBytes': 4200,
            'tableCount': 1,
            'hitCount': 1,
            'rowCount': 3,
          },
        ],
      });
      expect(readiness.ready, isTrue);
      expect(readiness.finishReason, 'ready');
      expect(readiness.framePath, 'top/iframe[0]');
      // 第 9 轮：等待前后学期随结论留存，切换是否生效可核对。
      expect(readiness.termAtStart, 'first');
      expect(readiness.pageTerm, 'second');
      expect(readiness.frames.single.hitCount, 1);
    });

    test('超时回传：ready=false、帧路径为空', () {
      final readiness = MainFrameReadiness.fromScriptResult({
        'ready': false,
        'finishReason': 'timeout',
        'elapsedMs': 12000,
        'framePath': null,
        'frameUrl': null,
        'frames': [
          {
            'path': 'top/iframe[0]',
            'url': 'nullblank',
            'crossOrigin': false,
            'htmlBytes': 39,
            'tableCount': 0,
            'hitCount': 0,
            'rowCount': 0,
          },
        ],
      });
      expect(readiness.ready, isFalse);
      expect(readiness.framePath, isNull);
      expect(readiness.frames.single.url, 'nullblank');
    });

    test('CaptureDiagnostics.copyWith 能补入 mainFrame 结论且不丢原字段', () {
      const base = CaptureDiagnostics(
        finishReason: 'hit',
        elapsedMs: 300,
        totalHtmlBytes: 12000,
        accessibleFrameCount: 2,
        crossOriginFrameCount: 0,
        hitContainerCount: 1,
        rawRowCount: 3,
        onLoginPage: false,
        pageTerm: 'second',
        frames: [],
      );
      final merged = base.copyWith(
        mainFrameReady: true,
        mainFrameUrl: 'https://example.jp/campussquare.do',
      );
      expect(merged.mainFrameReady, isTrue);
      expect(merged.mainFrameUrl, 'https://example.jp/campussquare.do');
      expect(merged.hitContainerCount, 1);
      expect(merged.summary, contains('mainFrame=true'));
    });
  });
}
