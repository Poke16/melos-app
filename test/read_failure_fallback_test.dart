// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/main.dart';
import 'package:melos_app/models/portal_content_parser.dart';
import 'package:melos_app/models/portal_nav.dart';
import 'package:melos_app/models/week_grid.dart';
import 'package:melos_app/services/portal_auth.dart';

void main() {
  const staleTime = '12/14 08:00';
  const staleJa = 'これは$staleTimeのデータです。更新に失敗しました。';

  Widget app({
    List<CourseEntry>? courses,
    List<PortalNotice>? notices,
    String? noticesError,
    PortalContent? functionContent,
    String? functionError,
    String? scheduleError,
    PortalFunction? selectedFunction,
  }) {
    return MaterialApp(
      home: MelosApp(
        credentialStore: MemoryCredentialStore.withSavedCredentials(),
        rememberPasswordStore: RememberPasswordStore(MemorySecureValueStore()),
        now: DateTime(2026, 12, 14, 8, 0),
        enableStartupSilentLogin: false,
        initialCourses: courses,
        initialNotices: notices,
        initialNoticesError: noticesError,
        initialFunctionContent: functionContent,
        initialFunctionError: functionError,
        initialScheduleError: scheduleError,
        initialSelectedFunction: selectedFunction,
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

  const sampleNotices = [
    PortalNotice(title: '休講のお知らせ', date: '12/14', summary: '1限が休講です。'),
    PortalNotice(title: '補講のお知らせ', date: '12/15', summary: '補講があります。'),
  ];
  const sampleContent = PortalContent(
    headings: ['履修登録状況'],
    paragraphs: ['登録済みの科目を確認できます。'],
    tables: [],
  );

  group('通知页', () {
    testWidgets('有缓存+错误：显示横幅与旧数据', (tester) async {
      await tester.pumpWidget(
        app(notices: sampleNotices, noticesError: '読み取れませんでした。'),
      );
      await tester.pumpAndSettle();
      await tapNav(tester, 'お知らせ');
      expect(find.text(staleJa, skipOffstage: true), findsOneWidget);
      expect(find.text('休講のお知らせ', skipOffstage: true), findsOneWidget);
      expect(find.text('補講のお知らせ', skipOffstage: true), findsOneWidget);
    });

    testWidgets('无缓存+错误：显示错误态、无横幅', (tester) async {
      await tester.pumpWidget(app(noticesError: '読み取れませんでした。'));
      await tester.pumpAndSettle();
      await tapNav(tester, 'お知らせ');
      expect(find.text(staleJa, skipOffstage: true), findsNothing);
      expect(find.text('読み取れませんでした。', skipOffstage: true), findsOneWidget);
      expect(find.text('休講のお知らせ', skipOffstage: true), findsNothing);
    });

    testWidgets('无错误：不显示横幅', (tester) async {
      await tester.pumpWidget(app(notices: sampleNotices));
      await tester.pumpAndSettle();
      await tapNav(tester, 'お知らせ');
      expect(find.text(staleJa, skipOffstage: true), findsNothing);
      expect(find.text('休講のお知らせ', skipOffstage: true), findsOneWidget);
    });
  });

  group('课表页', () {
    const mondayCourses = [
      CourseEntry(
        name: '经济学',
        teacher: '田中先生',
        weekday: DateTime.monday,
        period: 1,
        room: 'A101',
        term: AcademicTerm.second,
      ),
    ];

    testWidgets('有缓存+错误：显示横幅与旧课表', (tester) async {
      await tester.pumpWidget(
        app(courses: mondayCourses, scheduleError: '読み取れませんでした。'),
      );
      await tester.pumpAndSettle();
      await tapNav(tester, '時間割');
      expect(find.text(staleJa, skipOffstage: true), findsOneWidget);
      expect(find.text('经济学', skipOffstage: true), findsOneWidget);
    });

    testWidgets('无缓存+错误：显示错误态、无横幅', (tester) async {
      await tester.pumpWidget(app(scheduleError: '読み取れませんでした。'));
      await tester.pumpAndSettle();
      await tapNav(tester, '時間割');
      expect(find.text(staleJa, skipOffstage: true), findsNothing);
      expect(find.text('読み取れませんでした。', skipOffstage: true), findsOneWidget);
    });

    testWidgets('单页失败不连带通知页', (tester) async {
      await tester.pumpWidget(
        app(
          courses: mondayCourses,
          notices: sampleNotices,
          scheduleError: '読み取れませんでした。',
        ),
      );
      await tester.pumpAndSettle();
      await tapNav(tester, 'お知らせ');
      expect(find.text(staleJa, skipOffstage: true), findsNothing);
      expect(find.text('休講のお知らせ', skipOffstage: true), findsOneWidget);
    });
  });

  group('功能内容页', () {
    testWidgets('有缓存+错误：显示横幅与旧内容', (tester) async {
      await tester.pumpWidget(
        app(
          functionContent: sampleContent,
          functionError: '読み取れませんでした。',
          selectedFunction: portalFunctions.firstWhere(
            (f) => f.name == '履修登録状況照会',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapNav(tester, 'すべて');
      expect(find.text(staleJa, skipOffstage: true), findsOneWidget);
      expect(find.text('履修登録状況', skipOffstage: true), findsOneWidget);
      expect(find.text('登録済みの科目を確認できます。', skipOffstage: true), findsOneWidget);
    });

    testWidgets('无缓存+错误：显示错误态、无横幅', (tester) async {
      await tester.pumpWidget(
        app(
          functionError: '読み取れませんでした。',
          selectedFunction: portalFunctions.firstWhere(
            (f) => f.name == '履修登録状況照会',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapNav(tester, 'すべて');
      expect(find.text(staleJa, skipOffstage: true), findsNothing);
      expect(find.text('読み取れませんでした。', skipOffstage: true), findsOneWidget);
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

class MemoryPortalSessionCleaner implements PortalSessionCleaner {
  bool wasCleared = false;

  @override
  Future<void> clear() async {
    wasCleared = true;
  }
}
