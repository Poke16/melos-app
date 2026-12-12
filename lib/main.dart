// SDK 3.50.3 把 flutter/material.dart 标为弃用并建议改用第三方 material_ui；本项目按 2026-12-12 决定继续用 Flutter 原生 UI，不引入第三方 UI 套件，故忽略此条。
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models/course_schedule_parser.dart';
import 'models/portal_nav.dart';
import 'models/week_grid.dart';
import 'services/portal_auth.dart';
import 'widgets/portal_web_view.dart';

void main() {
  runApp(const MelosApp());
}

enum AppLanguage { japanese, chinese, english }

/// 画面文案の3言語テーブル。サンプルデータはすべて架空。
class AppCopy {
  const AppCopy({
    required this.navigation,
    required this.pageTitles,
    required this.todayClasses,
    required this.sampleData,
    required this.reminder,
    required this.unreadNotices,
    required this.inDevelopment,
    required this.language,
    required this.weekdays,
    required this.firstTerm,
    required this.secondTerm,
    required this.openPortal,
    required this.externalSite,
    required this.noPermission,
    required this.navigationFallback,
    required this.portalLoadFailed,
    required this.clearCredentials,
    required this.credentialsCleared,
    required this.clearFailed,
    required this.loginFailed,
    required this.silentLoginFailed,
    required this.readSchedule,
    required this.scheduleParseFailed,
    required this.scheduleEmpty,
    required this.portalData,
  });

  final List<String> navigation;
  final List<String> pageTitles;
  final String todayClasses;
  final String sampleData;
  final String reminder;
  final String unreadNotices;
  final String inDevelopment;
  final String language;
  final List<String> weekdays;
  final String firstTerm;
  final String secondTerm;
  final String openPortal;
  final String externalSite;
  final String noPermission;
  final String navigationFallback;
  final String portalLoadFailed;
  final String clearCredentials;
  final String credentialsCleared;
  final String clearFailed;
  final String loginFailed;
  final String silentLoginFailed;
  final String readSchedule;
  final String scheduleParseFailed;
  final String scheduleEmpty;
  final String portalData;

  static const AppCopy japanese = AppCopy(
    navigation: ['ホーム', '時間割', 'お知らせ', 'すべて', 'マイページ'],
    pageTitles: ['ホーム', '時間割', 'お知らせ', 'すべて', 'マイページ'],
    todayClasses: '今日の授業',
    sampleData: '開発中・架空のサンプルデータ',
    reminder: '【サンプル】午後の授業は教室変更です。',
    unreadNotices: '未読のお知らせ',
    inDevelopment: 'このページは開発中です。',
    language: '言語',
    weekdays: ['時限', '月', '火', '水', '木', '金', '土'],
    firstTerm: '前期',
    secondTerm: '後期',
    openPortal: 'ポータルを開く',
    externalSite: '外部サイト',
    noPermission: '権限がありません',
    navigationFallback: 'メニュー画面を開きました。「{function}」を選択してください。',
    portalLoadFailed: 'ポータルを読み込めませんでした。通信状態をご確認ください。',
    clearCredentials: 'ログアウトして認証情報を消去',
    credentialsCleared: '端末内の認証情報とポータルセッションを削除しました。',
    clearFailed: '削除できませんでした。時間をおいて再度お試しください。',
    loginFailed: 'ログインできませんでした。ポータルで入力内容を確認して、手動で再試行してください。',
    silentLoginFailed: '自動ログインに失敗したため、再試行を停止しました。ポータルで手動ログインしてください。',
    readSchedule: 'ポータルの時間割を読み取る',
    scheduleParseFailed: '時間割を読み取れませんでした。表示内容を確認して再試行してください。',
    scheduleEmpty: 'この学期の授業はありません。',
    portalData: 'ポータルから読み取ったデータ（端末内のみ）',
  );

  static const AppCopy chinese = AppCopy(
    navigation: ['首页', '课表', '通知', '全部', '我的'],
    pageTitles: ['首页', '课表', '通知', '全部', '我的'],
    todayClasses: '今日课程',
    sampleData: '开发中 · 虚构示例数据',
    reminder: '【示例】下午课程更换教室。',
    unreadNotices: '未读通知',
    inDevelopment: '此页面正在开发中。',
    language: '语言',
    weekdays: ['节次', '周一', '周二', '周三', '周四', '周五', '周六'],
    firstTerm: '前学期',
    secondTerm: '后学期',
    openPortal: '校园门户',
    externalSite: '外部网站',
    noPermission: '无访问权限',
    navigationFallback: '已打开栏目页，请点击“{function}”。',
    portalLoadFailed: '无法加载校园门户，请检查网络连接。',
    clearCredentials: '退出并清除凭据',
    credentialsCleared: '已清除本机凭据和门户会话。',
    clearFailed: '清除失败，请稍后重试。',
    loginFailed: '登录失败，请在门户中确认输入后手动重试。',
    silentLoginFailed: '静默登录失败，已停止自动重试。请在门户中手动登录。',
    readSchedule: '读取门户课表',
    scheduleParseFailed: '无法读取课表，请确认页面内容后重试。',
    scheduleEmpty: '本学期没有课程。',
    portalData: '从门户读取的数据（仅保留在本机内存）',
  );

  static const AppCopy english = AppCopy(
    navigation: ['Home', 'Timetable', 'Notices', 'All', 'My Page'],
    pageTitles: ['Home', 'Timetable', 'Notices', 'All', 'My Page'],
    todayClasses: "Today's classes",
    sampleData: 'In development · fictional sample data',
    reminder: "[Sample] This afternoon's class has a room change.",
    unreadNotices: 'Unread notices',
    inDevelopment: 'This page is under development.',
    language: 'Language',
    weekdays: ['Period', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'],
    firstTerm: 'First semester',
    secondTerm: 'Second semester',
    openPortal: 'Campus portal',
    externalSite: 'External site',
    noPermission: 'Not available with this account',
    navigationFallback: 'Opened the section. Select “{function}” to continue.',
    portalLoadFailed: 'Could not load the portal. Check your connection.',
    clearCredentials: 'Sign out and clear credentials',
    credentialsCleared: 'Credentials and portal session were cleared.',
    clearFailed: 'Could not clear credentials. Please try again.',
    loginFailed: 'Login failed. Check the portal and retry manually.',
    silentLoginFailed:
        'Silent login failed. Automatic retries stopped; sign in manually.',
    readSchedule: 'Read timetable from portal',
    scheduleParseFailed:
        'Could not read the timetable. Check the page and retry.',
    scheduleEmpty: 'There are no classes for this semester.',
    portalData: 'Read from the portal (kept in device memory only)',
  );

  static AppCopy of(AppLanguage language) {
    switch (language) {
      case AppLanguage.japanese:
        return japanese;
      case AppLanguage.chinese:
        return chinese;
      case AppLanguage.english:
        return english;
    }
  }
}

class MelosApp extends StatefulWidget {
  const MelosApp({
    super.key,
    this.credentialStore = const SecureCredentialStore(),
    this.sessionCleaner = const WebViewPortalSessionCleaner(),
  });

  final CredentialStore credentialStore;
  final PortalSessionCleaner sessionCleaner;

  @override
  State<MelosApp> createState() => _MelosAppState();
}

class _MelosAppState extends State<MelosApp> {
  AppLanguage _language = AppLanguage.japanese;
  int _selectedTab = 0;
  List<CourseEntry>? _portalCourses;
  String? _scheduleError;

  void _readSchedule(String html) {
    final copy = AppCopy.of(_language);
    try {
      final courses = CourseScheduleParser().parse(html);
      setState(() {
        _portalCourses = courses;
        _scheduleError = null;
      });
    } on ScheduleParseException {
      setState(() {
        _portalCourses = const [];
        _scheduleError = copy.scheduleParseFailed;
      });
    }
  }

  void _startScheduleRead(BuildContext context, AppCopy copy) {
    setState(() {
      _portalCourses = null;
      _scheduleError = null;
    });
    final function = portalFunctions.firstWhere(
      (item) => item.name == '履修登録状況照会',
    );
    _openPortal(context, copy, function: function);
  }

  void _openPortal(
    BuildContext context,
    AppCopy copy, {
    PortalFunction? function,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PortalWebViewPage(
          credentials: widget.credentialStore,
          title: function?.name ?? copy.openPortal,
          externalSiteLabel: copy.externalSite,
          navigationFallbackMessage: copy.navigationFallback,
          loadFailedMessage: copy.portalLoadFailed,
          loginFailedMessage: copy.loginFailed,
          silentLoginFailedMessage: copy.silentLoginFailed,
          readScheduleLabel: copy.readSchedule,
          onScheduleHtml: _readSchedule,
          initialFunction: function,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final copy = AppCopy.of(_language);
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF0052D9));
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: scheme.surfaceContainerLow,
        cardTheme: CardThemeData(
          elevation: 0,
          color: scheme.surfaceContainerLowest,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: scheme.outlineVariant),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: scheme.surfaceContainerLowest,
          indicatorColor: scheme.primaryContainer,
        ),
        appBarTheme: AppBarThemeData(
          backgroundColor: scheme.surfaceContainerLowest,
          foregroundColor: scheme.onSurface,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
      ),
      home: Scaffold(
        appBar: AppBar(
          leading: Padding(
            padding: const EdgeInsets.all(12),
            child: Image.asset('assets/images/emblem.png', fit: BoxFit.contain),
          ),
          title: Text(copy.pageTitles[_selectedTab]),
        ),
        body: IndexedStack(
          index: _selectedTab,
          children: [
            _HomePage(
              copy: copy,
              onShowNotices: () => setState(() => _selectedTab = 2),
            ),
            _TimetablePage(
              copy: copy,
              courses: _portalCourses,
              scheduleError: _scheduleError,
              onReadSchedule: () => _startScheduleRead(context, copy),
            ),
            _PlaceholderPage(copy: copy),
            _AllFunctionsPage(
              copy: copy,
              onOpenFunction: (function) =>
                  _openPortal(context, copy, function: function),
            ),
            _MyPage(
              copy: copy,
              selectedLanguage: _language,
              onOpenPortal: () => _openPortal(context, copy),
              onClearCredentials: () => clearPortalCredentials(
                credentials: widget.credentialStore,
                session: widget.sessionCleaner,
              ),
              onLanguageChanged: (language) {
                setState(() => _language = language);
              },
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _selectedTab,
          onDestinationSelected: (index) {
            setState(() => _selectedTab = index);
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home),
              label: copy.navigation[0],
            ),
            NavigationDestination(
              icon: const Icon(Icons.calendar_month_outlined),
              selectedIcon: const Icon(Icons.calendar_month),
              label: copy.navigation[1],
            ),
            NavigationDestination(
              icon: Badge(
                label: const Text('3'),
                child: const Icon(Icons.notifications_outlined),
              ),
              selectedIcon: Badge(
                label: const Text('3'),
                child: const Icon(Icons.notifications),
              ),
              label: copy.navigation[2],
            ),
            NavigationDestination(
              icon: const Icon(Icons.grid_view_outlined),
              selectedIcon: const Icon(Icons.grid_view),
              label: copy.navigation[3],
            ),
            NavigationDestination(
              icon: const Icon(Icons.person_outlined),
              selectedIcon: const Icon(Icons.person),
              label: copy.navigation[4],
            ),
          ],
        ),
      ),
    );
  }
}

class _HomePage extends StatelessWidget {
  const _HomePage({required this.copy, required this.onShowNotices});

  final AppCopy copy;
  final VoidCallback onShowNotices;

  static const _lessons = [
    _SampleLesson(
      name: '架空サンプル科目 A',
      time: '09:30–11:00',
      room: '架空教室 101',
      teacher: '架空の担当教員',
    ),
    _SampleLesson(
      name: '架空サンプル科目 B',
      time: '13:20–14:50',
      room: '架空教室 202',
      teacher: '架空の担当教員',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          copy.sampleData,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF8E1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFF0D98C)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.campaign_outlined, color: scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(copy.reminder, style: theme.textTheme.bodyMedium),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: Badge(
              label: const Text('3'),
              child: Icon(Icons.notifications_outlined, color: scheme.primary),
            ),
            title: Text(copy.unreadNotices),
            trailing: const Icon(Icons.chevron_right),
            onTap: onShowNotices,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          copy.todayClasses,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        for (final lesson in _lessons) ...[
          _LessonCard(lesson: lesson),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _SampleLesson {
  const _SampleLesson({
    required this.name,
    required this.time,
    required this.room,
    required this.teacher,
  });

  final String name;
  final String time;
  final String room;
  final String teacher;
}

class _LessonCard extends StatelessWidget {
  const _LessonCard({required this.lesson});

  final _SampleLesson lesson;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 4,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      lesson.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${lesson.room} · ${lesson.teacher}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Center(
                child: Chip(
                  label: Text(lesson.time),
                  backgroundColor: scheme.primaryContainer,
                  labelStyle: TextStyle(color: scheme.onPrimaryContainer),
                  side: BorderSide.none,
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TimetablePage extends StatefulWidget {
  const _TimetablePage({
    required this.copy,
    required this.courses,
    required this.scheduleError,
    required this.onReadSchedule,
  });

  final AppCopy copy;
  final List<CourseEntry>? courses;
  final String? scheduleError;
  final VoidCallback onReadSchedule;

  @override
  State<_TimetablePage> createState() => _TimetablePageState();
}

class _TimetablePageState extends State<_TimetablePage> {
  AcademicTerm _term = AcademicTerm.first;

  static const _periodTimes = [
    '09:30–11:00',
    '11:10–12:40',
    '13:20–14:50',
    '15:00–16:30',
    '16:40–18:10',
  ];

  static const _sampleCourses = <CourseEntry>[
    CourseEntry(
      weekday: 1,
      period: 1,
      name: '架空地域政策学',
      room: '架空教室 101',
      teacher: '架空担当教員 A',
    ),
    CourseEntry(
      weekday: 1,
      period: 1,
      name: '架空統計入門',
      room: '架空教室 202',
      teacher: '架空担当教員 B',
    ),
    CourseEntry(
      weekday: 3,
      period: 2,
      name: '架空データ分析演習',
      room: '架空教室 303',
      teacher: '架空担当教員 C',
    ),
    CourseEntry(
      weekday: 6,
      period: 4,
      name: '架空土曜演習',
      room: '架空教室 404',
      teacher: '架空担当教員 D',
    ),
    CourseEntry(
      weekday: 5,
      period: 2,
      name: '架空地域における持続可能な観光計画のための政策分析演習',
      room: '架空教室 707',
      teacher: '架空担当教員 G',
    ),
    CourseEntry(
      weekday: 1,
      period: 1,
      name: '架空プロジェクト実践',
      room: '架空教室 505',
      teacher: '架空担当教員 E',
      term: AcademicTerm.second,
    ),
    CourseEntry(
      weekday: 4,
      period: 3,
      name: '架空地域調査法',
      room: '架空教室 606',
      teacher: '架空担当教員 F',
      term: AcademicTerm.second,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final copy = widget.copy;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final allCourses = widget.courses ?? _sampleCourses;
    final termCourses = allCourses.where((course) => course.term == _term);
    final grid = buildWeekGrid(termCourses.toList());
    final now = DateTime.now();
    final monday = now.subtract(Duration(days: now.weekday - 1));
    final todayIndex = now.weekday - 1;
    final weekDates = List<DateTime>.generate(
      6,
      (index) => monday.add(Duration(days: index)),
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          widget.courses == null ? copy.sampleData : copy.portalData,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: widget.onReadSchedule,
          icon: const Icon(Icons.refresh),
          label: Text(copy.readSchedule),
        ),
        const SizedBox(height: 12),
        SegmentedButton<AcademicTerm>(
          segments: [
            ButtonSegment<AcademicTerm>(
              value: AcademicTerm.first,
              label: Text(copy.firstTerm),
            ),
            ButtonSegment<AcademicTerm>(
              value: AcademicTerm.second,
              label: Text(copy.secondTerm),
            ),
          ],
          selected: {_term},
          onSelectionChanged: (selection) {
            setState(() => _term = selection.first);
          },
        ),
        const SizedBox(height: 12),
        if (widget.scheduleError case final error?)
          Card(
            child: ListTile(
              leading: Icon(Icons.error_outline, color: scheme.error),
              title: Text(error),
            ),
          )
        else if (widget.courses != null && termCourses.isEmpty)
          Card(
            child: ListTile(
              leading: const Icon(Icons.event_busy_outlined),
              title: Text(copy.scheduleEmpty),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth < 560
                  ? 560.0
                  : constraints.maxWidth;
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: width,
                  child: Table(
                    columnWidths: const {
                      0: FixedColumnWidth(56),
                      1: FlexColumnWidth(),
                      2: FlexColumnWidth(),
                      3: FlexColumnWidth(),
                      4: FlexColumnWidth(),
                      5: FlexColumnWidth(),
                      6: FlexColumnWidth(),
                    },
                    border: TableBorder.all(
                      color: scheme.outlineVariant,
                      width: 1,
                    ),
                    children: [
                      TableRow(
                        children: [
                          _timeHeaderCell(copy.weekdays[0]),
                          for (int day = 0; day < 6; day++)
                            _dayHeaderCell(
                              copy.weekdays[day + 1],
                              weekDates[day],
                              day == todayIndex,
                            ),
                        ],
                      ),
                      for (int period = 0; period < kPeriods; period++)
                        TableRow(
                          children: [
                            _periodCell(period),
                            for (int day = 0; day < kWeekdays; day++)
                              _gridCell(grid[period][day], day == todayIndex),
                          ],
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _timeHeaderCell(String label) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(8),
      alignment: Alignment.center,
      child: Text(
        label,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _dayHeaderCell(String weekday, DateTime date, bool isToday) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      color: isToday ? scheme.primary : null,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Text(
            weekday,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: isToday ? scheme.onPrimary : scheme.onSurface,
            ),
          ),
          Text(
            date.day.toString(),
            style: theme.textTheme.bodySmall?.copyWith(
              color: isToday ? scheme.onPrimary : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _periodCell(int period) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(8),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            (period + 1).toString(),
            style: theme.textTheme.titleMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _periodTimes[period],
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _gridCell(List<CourseEntry> courses, bool isToday) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (courses.isEmpty) {
      return Container(
        constraints: const BoxConstraints(minHeight: 88),
        color: isToday ? const Color(0xFFE4EDFB) : scheme.surfaceContainerLow,
      );
    }
    return Container(
      constraints: const BoxConstraints(minHeight: 88),
      margin: const EdgeInsets.all(2),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xFFECF2FE),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int index = 0; index < courses.length; index++) ...[
            if (index > 0) const Divider(height: 8),
            Text(
              courses[index].name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              courses[index].room,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PlaceholderPage extends StatelessWidget {
  const _PlaceholderPage({required this.copy});

  final AppCopy copy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.construction_outlined,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              copy.inDevelopment,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _AllFunctionsPage extends StatelessWidget {
  const _AllFunctionsPage({required this.copy, required this.onOpenFunction});

  final AppCopy copy;
  final ValueChanged<PortalFunction> onOpenFunction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groups = <String, List<PortalFunction>>{};
    for (final function in [...portalFunctions, ...externalPortalFunctions]) {
      groups.putIfAbsent(function.sectionName, () => []).add(function);
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          copy.sampleData,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        for (final group in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              group.key,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var index = 0; index < group.value.length; index++) ...[
                  if (index > 0) const Divider(height: 1),
                  _functionTile(group.value[index]),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }

  Widget _functionTile(PortalFunction function) {
    final unavailable = function.access == AccessType.noPermission;
    final subtitle = switch (function.access) {
      AccessType.external => copy.externalSite,
      AccessType.noPermission => copy.noPermission,
      AccessType.jsClick => null,
    };
    return ListTile(
      title: Text(function.name),
      subtitle: subtitle == null ? null : Text(subtitle),
      enabled: !unavailable,
      trailing: unavailable ? null : const Icon(Icons.chevron_right),
      onTap: unavailable ? null : () => onOpenFunction(function),
    );
  }
}

class _MyPage extends StatelessWidget {
  const _MyPage({
    required this.copy,
    required this.selectedLanguage,
    required this.onOpenPortal,
    required this.onClearCredentials,
    required this.onLanguageChanged,
  });

  final AppCopy copy;
  final AppLanguage selectedLanguage;
  final VoidCallback onOpenPortal;
  final Future<void> Function() onClearCredentials;
  final ValueChanged<AppLanguage> onLanguageChanged;

  String _label(AppLanguage language) {
    switch (language) {
      case AppLanguage.japanese:
        return '日本語';
      case AppLanguage.chinese:
        return '中文';
      case AppLanguage.english:
        return 'English';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          copy.inDevelopment,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          copy.language,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (int i = 0; i < AppLanguage.values.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                ListTile(
                  title: Text(_label(AppLanguage.values[i])),
                  trailing: AppLanguage.values[i] == selectedLanguage
                      ? Icon(Icons.check, color: scheme.primary)
                      : null,
                  onTap: () => onLanguageChanged(AppLanguage.values[i]),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.account_balance_outlined),
                title: Text(copy.openPortal),
                trailing: const Icon(Icons.chevron_right),
                onTap: onOpenPortal,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.logout),
                title: Text(copy.clearCredentials),
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    await onClearCredentials();
                    if (!context.mounted) return;
                    messenger.showSnackBar(
                      SnackBar(content: Text(copy.credentialsCleared)),
                    );
                  } on PlatformException {
                    if (!context.mounted) return;
                    messenger.showSnackBar(
                      SnackBar(content: Text(copy.clearFailed)),
                    );
                  } on StateError {
                    if (!context.mounted) return;
                    messenger.showSnackBar(
                      SnackBar(content: Text(copy.clearFailed)),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
