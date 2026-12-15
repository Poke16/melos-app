// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/main.dart';
import 'package:melos_app/models/capture_diagnostics.dart';
import 'package:melos_app/models/capture_status.dart';
import 'package:melos_app/services/portal_auth.dart';

/// 第 6 轮：抓取可观测性的渲染层断言。
/// ① 课表未取得时，首页「次の授業」卡片不许断言「今日は授業がありません」；
/// ② 课表/通知页的空态附近要留下上次抓取的成败、条数与失败原因小字。
void main() {
  final failedAt = DateTime(2026, 12, 15, 16, 5);

  Widget app({
    CaptureStatus? scheduleStatus,
    CaptureStatus? noticesStatus,
  }) {
    return MaterialApp(
      home: MelosApp(
        credentialStore: MemoryCredentialStore.withSavedCredentials(),
        rememberPasswordStore: RememberPasswordStore(MemorySecureValueStore()),
        // 2026-12-15 是周二，当天有课（1限・2限）。
        now: DateTime(2026, 12, 15, 10, 0),
        enableStartupSilentLogin: false,
        initialScheduleCaptureStatus: scheduleStatus,
        initialNoticesCaptureStatus: noticesStatus,
      ),
    );
  }

  Future<void> tapNav(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder nextCourseCard() => find.byKey(const ValueKey('nextCourseCard'));

  group('首页下一节课卡片', () {
    testWidgets('课表未取得：显示未读取，不许断言今天没课', (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: nextCourseCard(),
          matching: find.text('時間割はまだ読み込まれていません'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: nextCourseCard(),
          matching: find.text('今日は授業がありません'),
        ),
        findsNothing,
      );
    });
  });

  group('抓取状态小字', () {
    testWidgets('课表页：失败原因原样显示', (tester) async {
      await tester.pumpWidget(
        app(
          scheduleStatus: CaptureStatus(
            phase: CapturePhase.failed,
            failureReason: 'navigation_not_arrived+target_table_timeout',
            updatedAt: failedAt,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapNav(tester, '時間割');
      expect(
        find.text(
          '前回の読み取り：失敗（navigation_not_arrived+target_table_timeout）・12/15 16:05',
          skipOffstage: true,
        ),
        findsOneWidget,
      );
      // 空态仍是「无可显示信息」，与失败小字并存，不互相覆盖。
      expect(
        find.text('表示できるポータル情報はありません。', skipOffstage: true),
        findsOneWidget,
      );
    });

    testWidgets('课表页：成功显示条数与时刻', (tester) async {
      await tester.pumpWidget(
        app(
          scheduleStatus: CaptureStatus(
            phase: CapturePhase.succeeded,
            itemCount: 9,
            updatedAt: failedAt,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapNav(tester, '時間割');
      expect(
        find.text('前回の読み取り：成功（9件）・12/15 16:05', skipOffstage: true),
        findsOneWidget,
      );
    });

    testWidgets('课表页：从未抓取时不显示状态小字', (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tapNav(tester, '時間割');
      expect(find.textContaining('前回の読み取り', skipOffstage: true), findsNothing);
    });

    testWidgets('通知页：失败原因原样显示', (tester) async {
      await tester.pumpWidget(
        app(
          noticesStatus: CaptureStatus(
            phase: CapturePhase.failed,
            failureReason: 'target_table_timeout',
            updatedAt: failedAt,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapNav(tester, 'お知らせ');
      expect(
        find.text(
          '前回の読み取り：失敗（target_table_timeout）・12/15 16:05',
          skipOffstage: true,
        ),
        findsOneWidget,
      );
      expect(
        find.text('お知らせはまだ読み込まれていません。', skipOffstage: true),
        findsOneWidget,
      );
    });

    testWidgets('通知页：进行中显示读取中', (tester) async {
      await tester.pumpWidget(
        app(
          noticesStatus: CaptureStatus(
            phase: CapturePhase.running,
            updatedAt: failedAt,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapNav(tester, 'お知らせ');
      expect(find.text('読み取り中…', skipOffstage: true), findsOneWidget);
    });
  });

  group('第 7 轮四态小字', () {
    CaptureDiagnostics diagnostics({
      int hitContainerCount = 1,
      ParsedEmptyKind? emptyKind,
    }) {
      return CaptureDiagnostics(
        finishReason: 'hit',
        elapsedMs: 300,
        totalHtmlBytes: 12000,
        accessibleFrameCount: 2,
        crossOriginFrameCount: 0,
        hitContainerCount: hitContainerCount,
        rawRowCount: 9,
        onLoginPage: false,
        pageTerm: 'second',
        frames: const [],
        rawParsedCount: 0,
        filteredCount: 0,
        emptyKind: emptyKind,
      );
    }

    CaptureStatus failedWith(
      CaptureOutcome outcome, {
      ParsedEmptyKind? emptyKind,
      int hitContainerCount = 1,
    }) {
      return CaptureStatus(
        phase: CapturePhase.failed,
        failureReason: 'classified',
        updatedAt: failedAt,
        outcome: outcome,
        diagnostics: diagnostics(
          hitContainerCount: hitContainerCount,
          emptyKind: emptyKind,
        ),
      );
    }

    testWidgets('课表页：pageNotCaptured 显示页面未取得文案', (tester) async {
      await tester.pumpWidget(
        app(scheduleStatus: failedWith(CaptureOutcome.pageNotCaptured)),
      );
      await tester.pumpAndSettle();
      await tapNav(tester, '時間割');
      expect(
        find.text(
          '前回の読み取り：ページを取得できませんでした・12/15 16:05',
          skipOffstage: true,
        ),
        findsOneWidget,
      );
    });

    testWidgets('课表页：structureMissing 显示目标表未找到文案', (tester) async {
      await tester.pumpWidget(
        app(
          scheduleStatus: failedWith(
            CaptureOutcome.structureMissing,
            hitContainerCount: 0,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapNav(tester, '時間割');
      expect(
        find.text(
          '前回の読み取り：対象の表が見つかりませんでした・12/15 16:05',
          skipOffstage: true,
        ),
        findsOneWidget,
      );
    });

    testWidgets('通知页：parsedEmpty 显示表在但读不出文案', (tester) async {
      await tester.pumpWidget(
        app(
          noticesStatus: failedWith(
            CaptureOutcome.parsedEmpty,
            emptyKind: ParsedEmptyKind.parserProducedNothing,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapNav(tester, 'お知らせ');
      expect(
        find.text(
          '前回の読み取り：表はありましたがデータを読み取れませんでした・12/15 16:05',
          skipOffstage: true,
        ),
        findsOneWidget,
      );
    });

    testWidgets('课表页：filteredOut 显示条件不合文案', (tester) async {
      await tester.pumpWidget(
        app(
          scheduleStatus: failedWith(
            CaptureOutcome.parsedEmpty,
            emptyKind: ParsedEmptyKind.filteredOut,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapNav(tester, '時間割');
      expect(
        find.text(
          '前回の読み取り：条件に合うデータがありませんでした・12/15 16:05',
          skipOffstage: true,
        ),
        findsOneWidget,
      );
    });

    testWidgets('主页卡片：未取得时副标题带出四态小字', (tester) async {
      await tester.pumpWidget(
        app(
          scheduleStatus: failedWith(
            CaptureOutcome.structureMissing,
            hitContainerCount: 0,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: nextCourseCard(),
          matching: find.textContaining('対象の表が見つかりませんでした'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: nextCourseCard(),
          matching: find.text('時間割はまだ読み込まれていません'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('マイページにページ構造書き出しの入口がある', (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tapNav(tester, 'マイページ');
      expect(
        find.text('ページ構造を書き出す', skipOffstage: true),
        findsOneWidget,
      );
    });
  });
}

class MemoryCredentialStore implements CredentialStore {
  MemoryCredentialStore({this.saved});

  factory MemoryCredentialStore.withSavedCredentials() => MemoryCredentialStore(
    saved: const PortalCredentials(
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
