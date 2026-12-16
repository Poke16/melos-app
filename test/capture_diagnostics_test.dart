import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/capture_diagnostics.dart';

/// 第 7 轮：抓取四态判定与帧诊断定型。
/// 四态是本轮的核心——第 6 轮「空态反推断点」的漏洞靠它堵上：
/// 每个组合都要有明确归属，不许再出现「分不清卡在哪一段」。
void main() {
  CaptureDiagnostics diagnostics({
    int totalHtmlBytes = 12000,
    int hitContainerCount = 1,
    bool onLoginPage = false,
    String finishReason = 'hit',
  }) {
    return CaptureDiagnostics(
      finishReason: finishReason,
      elapsedMs: 320,
      totalHtmlBytes: totalHtmlBytes,
      accessibleFrameCount: 2,
      crossOriginFrameCount: 1,
      hitContainerCount: hitContainerCount,
      rawRowCount: 9,
      onLoginPage: onLoginPage,
      pageTerm: 'second',
      frames: const [],
    );
  }

  group('classifyCaptureOutcome', () {
    test('无诊断（脚本失败/无回传）→ pageNotCaptured', () {
      expect(
        classifyCaptureOutcome(
          diagnostics: null,
          parsedCount: null,
          rawParsedCount: 0,
          filteredCount: 0,
        ),
        CaptureOutcome.pageNotCaptured,
      );
    });

    test('总字节 0 → pageNotCaptured', () {
      expect(
        classifyCaptureOutcome(
          diagnostics: diagnostics(totalHtmlBytes: 0),
          parsedCount: 0,
          rawParsedCount: 0,
          filteredCount: 0,
        ),
        CaptureOutcome.pageNotCaptured,
      );
    });

    test('落在登录页 → pageNotCaptured（哪怕字节数不为 0）', () {
      expect(
        classifyCaptureOutcome(
          diagnostics: diagnostics(onLoginPage: true),
          parsedCount: 0,
          rawParsedCount: 0,
          filteredCount: 0,
        ),
        CaptureOutcome.pageNotCaptured,
      );
    });

    test('过滤后有数据 → success（哪怕探针形状没命中，解析器为准）', () {
      expect(
        classifyCaptureOutcome(
          diagnostics: diagnostics(hitContainerCount: 0),
          parsedCount: 9,
          rawParsedCount: 9,
          filteredCount: 9,
        ),
        CaptureOutcome.success,
      );
    });

    test('抓到了但容器零命中且最终 0 条 → structureMissing', () {
      expect(
        classifyCaptureOutcome(
          diagnostics: diagnostics(hitContainerCount: 0, finishReason: 'timeout'),
          parsedCount: 0,
          rawParsedCount: 0,
          filteredCount: 0,
        ),
        CaptureOutcome.structureMissing,
      );
    });

    test('解析器抛异常且容器零命中 → structureMissing', () {
      expect(
        classifyCaptureOutcome(
          diagnostics: diagnostics(hitContainerCount: 0),
          parsedCount: null,
          rawParsedCount: 0,
          filteredCount: 0,
        ),
        CaptureOutcome.structureMissing,
      );
    });

    test('命中容器但解析 0 条 → parsedEmpty', () {
      expect(
        classifyCaptureOutcome(
          diagnostics: diagnostics(hitContainerCount: 2),
          parsedCount: 0,
          rawParsedCount: 0,
          filteredCount: 0,
        ),
        CaptureOutcome.parsedEmpty,
      );
    });

    test('命中容器但解析抛异常 → parsedEmpty', () {
      expect(
        classifyCaptureOutcome(
          diagnostics: diagnostics(hitContainerCount: 1),
          parsedCount: null,
          rawParsedCount: 0,
          filteredCount: 0,
        ),
        CaptureOutcome.parsedEmpty,
      );
    });
  });

  group('classifyParsedEmptyKind', () {
    test('原始解析有产出、过滤后 0 条 → filteredOut', () {
      expect(
        classifyParsedEmptyKind(rawParsedCount: 9, filteredCount: 0),
        ParsedEmptyKind.filteredOut,
      );
    });

    test('原始解析就是 0 → parserProducedNothing', () {
      expect(
        classifyParsedEmptyKind(rawParsedCount: 0, filteredCount: 0),
        ParsedEmptyKind.parserProducedNothing,
      );
    });
  });

  group('CaptureDiagnostics.fromScriptResult', () {
    test('脚本回传定型：帧诊断与汇总字段齐全', () {
      final result = CaptureDiagnostics.fromScriptResult({
        'finishReason': 'hit_after_mutation',
        'elapsedMs': 640,
        'totalHtmlBytes': 23456,
        'accessibleFrameCount': 2,
        'crossOriginFrameCount': 1,
        'hitContainerCount': 1,
        'rawRowCount': 11,
        'onLoginPage': false,
        'pageTerm': 'second',
        'pageUrl': 'https://example.jp/campusportal.do',
        'pageTitle': '架空ポータル',
        'frames': [
          {
            'path': 'top',
            'url': 'https://example.jp/campusportal.do',
            'crossOrigin': false,
            'htmlBytes': 3000,
            'tableCount': 1,
            'hitCount': 0,
            'rowCount': 0,
          },
          {
            'path': 'top/iframe[0]',
            'url': 'https://example.jp/portal.do',
            'crossOrigin': false,
            'htmlBytes': 20456,
            'tableCount': 3,
            'hitCount': 1,
            'rowCount': 11,
          },
          {
            'path': 'top/iframe[1]',
            'url': 'https://other.jp/ad',
            'crossOrigin': true,
            'htmlBytes': 0,
            'tableCount': 0,
            'hitCount': 0,
            'rowCount': 0,
          },
        ],
      });
      expect(result.finishReason, 'hit_after_mutation');
      expect(result.elapsedMs, 640);
      expect(result.totalHtmlBytes, 23456);
      expect(result.accessibleFrameCount, 2);
      expect(result.crossOriginFrameCount, 1);
      expect(result.hitContainerCount, 1);
      expect(result.rawRowCount, 11);
      expect(result.pageTerm, 'second');
      // 第 9 轮：顶层文档 URL/标题随诊断留存，深链落点可核对。
      expect(result.pageUrl, 'https://example.jp/campusportal.do');
      expect(result.pageTitle, '架空ポータル');
      expect(result.summary, contains('page=https://example.jp/campusportal.do'));
      expect(result.summary, contains('title=架空ポータル'));
      expect(result.frames, hasLength(3));
      expect(result.frames[1].path, 'top/iframe[0]');
      expect(result.frames[1].hitCount, 1);
      expect(result.frames[2].crossOrigin, isTrue);
      expect(result.summary, contains('finish=hit_after_mutation'));
      expect(result.summary, contains('hits=1'));
    });

    test('copyWith 补齐解析侧计数，不动脚本侧字段', () {
      final base = diagnostics();
      final filled = base.copyWith(
        rawParsedCount: 9,
        filteredCount: 0,
        emptyKind: ParsedEmptyKind.filteredOut,
      );
      expect(filled.rawParsedCount, 9);
      expect(filled.filteredCount, 0);
      expect(filled.emptyKind, ParsedEmptyKind.filteredOut);
      expect(filled.finishReason, base.finishReason);
      expect(filled.hitContainerCount, base.hitContainerCount);
    });
  });
}
