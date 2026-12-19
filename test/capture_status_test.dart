import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/capture_diagnostics.dart';
import 'package:melos_app/models/capture_status.dart';

void main() {
  group('CaptureStatus', () {
    test('notStarted has not run and carries nothing', () {
      const status = CaptureStatus.notStarted();
      expect(status.phase, CapturePhase.notStarted);
      expect(status.hasRun, isFalse);
      expect(status.itemCount, isNull);
      expect(status.failureReason, isNull);
      expect(status.updatedAt, isNull);
    });

    test('running keeps the previous count and stamps the time', () {
      final at = DateTime(2026, 12, 15, 16, 5);
      final previous = CaptureStatus(
        phase: CapturePhase.succeeded,
        itemCount: 9,
        updatedAt: DateTime(2026, 12, 15, 15, 0),
      );
      final running = previous.running(at: at);
      expect(running.phase, CapturePhase.running);
      expect(running.itemCount, 9);
      expect(running.updatedAt, at);
      expect(running.hasRun, isTrue);
    });

    test('succeeded records the parsed item count', () {
      final at = DateTime(2026, 12, 15, 16, 5);
      final status = const CaptureStatus.notStarted().succeeded(
        count: 9,
        at: at,
      );
      expect(status.phase, CapturePhase.succeeded);
      expect(status.itemCount, 9);
      expect(status.failureReason, isNull);
      expect(status.updatedAt, at);
    });

    test('failed records the reason code verbatim', () {
      final at = DateTime(2026, 12, 15, 16, 5);
      final status = const CaptureStatus.notStarted().failed(
        reason: 'navigation_not_arrived+target_table_timeout',
        at: at,
      );
      expect(status.phase, CapturePhase.failed);
      expect(
        status.failureReason,
        'navigation_not_arrived+target_table_timeout',
      );
      expect(status.itemCount, isNull);
      expect(status.updatedAt, at);
    });

    group('第 7 轮四态字段', () {
      CaptureDiagnostics sampleDiagnostics() => const CaptureDiagnostics(
        finishReason: 'timeout',
        elapsedMs: 5000,
        totalHtmlBytes: 12000,
        accessibleFrameCount: 2,
        crossOriginFrameCount: 0,
        hitContainerCount: 0,
        rawRowCount: 0,
        onLoginPage: false,
        pageTerm: null,
        frames: [],
      );

      test('failed carries outcome and diagnostics alongside the reason', () {
        final at = DateTime(2026, 12, 16, 10, 0);
        final diagnostics = sampleDiagnostics();
        final status = const CaptureStatus.notStarted().failed(
          reason: 'structure_missing',
          at: at,
          outcome: CaptureOutcome.structureMissing,
          diagnostics: diagnostics,
        );
        expect(status.outcome, CaptureOutcome.structureMissing);
        expect(status.diagnostics, same(diagnostics));
        expect(status.failureReason, 'structure_missing');
      });

      test('succeeded implies the success outcome', () {
        final at = DateTime(2026, 12, 16, 10, 0);
        final status = const CaptureStatus.notStarted().succeeded(
          count: 3,
          at: at,
          diagnostics: CaptureDiagnostics(
            finishReason: 'hit',
            elapsedMs: 210,
            totalHtmlBytes: 9000,
            accessibleFrameCount: 2,
            crossOriginFrameCount: 0,
            hitContainerCount: 1,
            rawRowCount: 4,
            onLoginPage: false,
            pageTerm: 'second',
            frames: [],
            rawParsedCount: 3,
            filteredCount: 3,
          ),
        );
        expect(status.outcome, CaptureOutcome.success);
        expect(status.diagnostics?.filteredCount, 3);
      });

      test('running starts a fresh attempt: outcome/diagnostics cleared', () {
        final at = DateTime(2026, 12, 16, 10, 0);
        final failed = const CaptureStatus.notStarted().failed(
          reason: 'parsed_empty',
          at: at,
          outcome: CaptureOutcome.parsedEmpty,
          diagnostics: CaptureDiagnostics(
            finishReason: 'hit',
            elapsedMs: 210,
            totalHtmlBytes: 9000,
            accessibleFrameCount: 2,
            crossOriginFrameCount: 0,
            hitContainerCount: 1,
            rawRowCount: 4,
            onLoginPage: false,
            pageTerm: 'second',
            frames: [],
          ),
        );
        final running = failed.running(at: at);
        expect(running.phase, CapturePhase.running);
        expect(running.outcome, isNull);
        expect(running.diagnostics, isNull);
      });
    });
  });
}
