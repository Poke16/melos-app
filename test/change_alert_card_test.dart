// flutter/material.dart の非推奨 info を抑制する（lib/main.dart の注記を参照）。
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/main.dart';
import 'package:melos_app/models/schedule_change.dart';
import 'package:melos_app/services/change_store.dart';
import 'package:melos_app/services/portal_auth.dart';

// MemoryCredentialStore は test/widget_test.dart のテスト替身と同じもの。
class MemoryCredentialStore implements CredentialStore {
  MemoryCredentialStore(this.saved);

  factory MemoryCredentialStore.withSavedCredentials() =>
      MemoryCredentialStore(
        const PortalCredentials(
          username: 'fictional-student',
          password: 'fictional-password',
        ),
      );

  PortalCredentials? saved;

  @override
  Future<PortalCredentials?> read() async => saved;

  @override
  Future<void> write(PortalCredentials credentials) async {
    saved = credentials;
  }

  @override
  Future<void> delete() async {
    saved = null;
  }
}

void main() {
  final now = DateTime(2026, 12, 14, 8, 0);
  final cancelled = ScheduleChange(
    id: 'kyuko|2026-12-14|1|数学|cancelled',
    kind: ScheduleChangeKind.cancelled,
    courseName: '数学',
    date: DateTime(2026, 12, 14),
    period: 1,
  );
  final roomChanged = ScheduleChange(
    id: 'room|1|1|英語|A101>A102',
    kind: ScheduleChangeKind.roomChanged,
    courseName: '英語',
    date: DateTime(2026, 12, 14),
    period: 1,
    roomBefore: 'A101',
    roomAfter: 'A102',
  );

  Widget app({
    List<ScheduleChange>? pendingChanges,
    DateTime? changeCheckAt,
    bool? changeCheckComplete,
  }) {
    return MaterialApp(
      home: MelosApp(
        credentialStore: MemoryCredentialStore.withSavedCredentials(),
        rememberPasswordStore: RememberPasswordStore(
          MemorySecureValueStore(),
        ),
        now: now,
        enableStartupSilentLogin: false,
        initialPendingChanges: pendingChanges,
        initialChangeCheckAt: changeCheckAt,
        initialChangeCheckComplete: changeCheckComplete,
        initialChangeStore: MemoryChangeStore(),
      ),
    );
  }

  Finder changeCard() => find.byKey(const ValueKey('changeAlertCard'));

  Finder inChangeCard(String text) =>
      find.descendant(of: changeCard(), matching: find.text(text));

  Finder inChangeCardContaining(String text) => find.descendant(
    of: changeCard(),
    matching: find.textContaining(text),
  );

  group('变动提醒卡片', () {
    testWidgets('有待确认变动时显示卡片', (tester) async {
      await tester.pumpWidget(
        app(pendingChanges: [cancelled, roomChanged], changeCheckAt: now),
      );
      await tester.pumpAndSettle();
      expect(changeCard(), findsOneWidget);
      expect(find.text('変更のお知らせ'), findsOneWidget);
      expect(inChangeCard('数学'), findsOneWidget);
      expect(inChangeCard('英語'), findsOneWidget);
      expect(
        inChangeCardContaining('12/14 1限 09:30–11:00'),
        findsNWidgets(2),
      );
      expect(inChangeCardContaining('休講になりました'), findsOneWidget);
      expect(inChangeCardContaining('教室が変更されました'), findsOneWidget);
      expect(inChangeCardContaining('教室：A101 → A102'), findsOneWidget);
      expect(
        inChangeCardContaining('データ更新：12/14 08:00'),
        findsOneWidget,
      );
    });

    testWidgets('关闭：逐条关闭后该条消失、其余保留', (tester) async {
      await tester.pumpWidget(
        app(pendingChanges: [cancelled, roomChanged], changeCheckAt: now),
      );
      await tester.pumpAndSettle();
      expect(changeCard(), findsOneWidget);
      await tester.tap(find.byTooltip('確認した').first);
      await tester.pumpAndSettle();
      expect(changeCard(), findsOneWidget);
      expect(inChangeCard('数学'), findsNothing);
      expect(inChangeCard('英語'), findsOneWidget);
      await tester.tap(find.byTooltip('確認した').first);
      await tester.pumpAndSettle();
      expect(changeCard(), findsNothing);
    });

    testWidgets('未能确认：检查不完整时显示未确认卡', (tester) async {
      await tester.pumpWidget(
        app(changeCheckAt: now, changeCheckComplete: false),
      );
      await tester.pumpAndSettle();
      final unconfirmed = find.byKey(
        const ValueKey('changeUnconfirmedCard'),
      );
      expect(unconfirmed, findsOneWidget);
      expect(
        find.descendant(
          of: unconfirmed,
          matching: find.text('今回の更新を確認できませんでした'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: unconfirmed,
          matching: find.textContaining(
            '休講・補講や教室の変更があるか確認できていません。',
          ),
        ),
        findsOneWidget,
      );
      expect(changeCard(), findsNothing);
    });

    testWidgets('无变动：检查完整且无变动时不显示任何卡', (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(changeCard(), findsNothing);
      expect(
        find.byKey(const ValueKey('changeUnconfirmedCard')),
        findsNothing,
      );
    });

    testWidgets('变动与未确认并存：有变动且检查不完整时两张卡都显示', (tester) async {
      await tester.pumpWidget(
        app(
          pendingChanges: [cancelled],
          changeCheckAt: now,
          changeCheckComplete: false,
        ),
      );
      await tester.pumpAndSettle();
      expect(changeCard(), findsOneWidget);
      expect(
        find.byKey(const ValueKey('changeUnconfirmedCard')),
        findsOneWidget,
      );
    });
  });
}
