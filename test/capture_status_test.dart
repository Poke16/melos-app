import 'package:flutter_test/flutter_test.dart';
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
  });
}
