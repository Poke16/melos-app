import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/schedule_change.dart';
import 'package:melos_app/services/change_alert_notifier.dart';
import 'package:melos_app/services/change_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final change = ScheduleChange(
    id: 'kyuko|2026-12-14|1|数学|cancelled',
    kind: ScheduleChangeKind.cancelled,
    courseName: '数学',
    date: DateTime(2026, 12, 14),
    period: 1,
  );

  Future<void> expectRoundTrip(ChangeStore store) async {
    expect(await store.readBaseline(), isNull);
    expect(await store.readNotifiedIds(), isEmpty);
    expect(await store.readPendingChanges(), isEmpty);

    final baseline = <String, Object?>{
      'version': 1,
      'fetchedAt': '2026-12-14T08:00:00.000',
      'data': <String, Object?>{
        'term': 'second',
        'kyuko': <Object?>[],
        'courses': <Object?>[],
      },
    };
    await store.writeBaseline(baseline);
    expect(await store.readBaseline(), baseline);

    await store.writeNotifiedIds({'a', 'b'});
    expect(await store.readNotifiedIds(), {'a', 'b'});

    await store.writePendingChanges([change.toJson()]);
    final pending = await store.readPendingChanges();
    expect(pending.length, 1);
    expect(pending[0]['id'], change.id);

    await store.clear();
    expect(await store.readBaseline(), isNull);
    expect(await store.readNotifiedIds(), isEmpty);
    expect(await store.readPendingChanges(), isEmpty);
  }

  group('MemoryChangeStore', () {
    test('基線・通知済み ID・未確認の変更を往復でき、消去できる', () async {
      await expectRoundTrip(MemoryChangeStore());
    });
  });

  group('SharedPreferencesChangeStore', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('基線・通知済み ID・未確認の変更を往復でき、消去できる', () async {
      final store = SharedPreferencesChangeStore(
        prefs: SharedPreferences.getInstance(),
      );
      await expectRoundTrip(store);
    });

    test('壊れた JSON は破棄して空として扱う', () async {
      SharedPreferences.setMockInitialValues({
        'change_diff_baseline_v1': 'not-json{{{',
        'change_diff_pending_v1': 'not-json{{{',
      });
      final store = SharedPreferencesChangeStore(
        prefs: SharedPreferences.getInstance(),
      );
      expect(await store.readBaseline(), isNull);
      expect(await store.readPendingChanges(), isEmpty);
    });
  });

  group('MemoryChangeAlertNotifier', () {
    test('送った変更と文言を記録する', () async {
      final notifier = MemoryChangeAlertNotifier();
      await notifier.notifyChange(change, '数学 — 休講になりました', '12/14 1限');
      expect(notifier.notified, [change]);
      expect(notifier.titles, ['数学 — 休講になりました']);
      expect(notifier.bodies, ['12/14 1限']);
    });
  });
}
