import 'package:tdesign_flutter/tdesign_flutter.dart';

void main() {
  runApp(const MelosApp());
}

enum AppLanguage { japanese, chinese, english }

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

  static const Map<AppLanguage, AppCopy> examples = {
    AppLanguage.japanese: AppCopy(
      navigation: ['ホーム', '時間割', 'お知らせ', 'すべて', 'マイページ'],
      pageTitles: ['ホーム', '時間割', 'お知らせ', 'すべて', 'マイページ'],
      todayClasses: '今日の授業',
      sampleData: '開発中・架空のサンプルデータ',
      reminder: '【サンプル】午後の授業は教室変更です。',
      unreadNotices: '未読のお知らせ',
      inDevelopment: 'このページは開発中です。',
      language: '言語',
      weekdays: ['時限', '月', '火', '水', '木', '金'],
    ),
    AppLanguage.chinese: AppCopy(
      navigation: ['首页', '课表', '通知', '全部', '我的'],
      pageTitles: ['首页', '课表', '通知', '全部', '我的'],
      todayClasses: '今日课程',
      sampleData: '开发中 · 虚构示例数据',
      reminder: '【示例】下午课程更换教室。',
      unreadNotices: '未读通知',
      inDevelopment: '此页面正在开发中。',
      language: '语言',
      weekdays: ['节次', '周一', '周二', '周三', '周四', '周五'],
    ),
    AppLanguage.english: AppCopy(
      navigation: ['Home', 'Timetable', 'Notices', 'All', 'My Page'],
      pageTitles: ['Home', 'Timetable', 'Notices', 'All', 'My Page'],
      todayClasses: "Today's classes",
      sampleData: 'In development · fictional sample data',
      reminder: '[Sample] This afternoon’s class has a room change.',
      unreadNotices: 'Unread notices',
      inDevelopment: 'This page is under development.',
      language: 'Language',
      weekdays: ['Period', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri'],
    ),
  };
}

class MelosApp extends StatefulWidget {
  const MelosApp({super.key});

  @override
  State<MelosApp> createState() => _MelosAppState();
}

class _MelosAppState extends State<MelosApp> {
  AppLanguage _language = AppLanguage.japanese;
  int _selectedTab = 0;

  @override
  Widget build(BuildContext context) {
    final copy = AppCopy.examples[_language]!;

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Column(
          children: [
            TNavBar(
              title: Text(copy.pageTitles[_selectedTab]),
              useDefaultBack: false,
            ),
            Expanded(
              child: IndexedStack(
                index: _selectedTab,
                children: [
                  _HomePage(
                    copy: copy,
                    onShowNotices: () => setState(() => _selectedTab = 2),
                  ),
                  _TimetablePage(copy: copy),
                  _PlaceholderPage(copy: copy),
                  _PlaceholderPage(copy: copy),
                  _MyPage(
                    copy: copy,
                    selectedLanguage: _language,
                    onLanguageChanged: (language) {
                      setState(() => _language = language);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: TTabBar(
          type: TTabBarType.text,
          value: _selectedTab,
          onChanged: (value) => setState(() => _selectedTab = value),
          navigationTabs: List.generate(
            copy.navigation.length,
            (index) => TTabBarItemConfig(tabText: copy.navigation[index]),
          ),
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
      time: '09:00–10:30',
      room: '架空教室 101',
      teacher: '架空の担当教員',
    ),
    _SampleLesson(
      name: '架空サンプル科目 B',
      time: '13:00–14:30',
      room: '架空教室 202',
      teacher: '架空の担当教員',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(copy.sampleData),
        const SizedBox(height: 16),
        TNoticeBar(
          content: copy.reminder,
          prefix: const SizedBox.shrink(),
        ),
        const SizedBox(height: 16),
        TCellGroup(
          variant: TCellGroupVariant.card,
          cells: [
            TCell(
              title: Text(copy.unreadNotices),
              note: const TBadge(label: '3'),
              arrow: true,
              onTap: onShowNotices,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(copy.todayClasses),
        const SizedBox(height: 8),
        TCellGroup(
          variant: TCellGroupVariant.card,
          cells: [
            for (final lesson in _lessons)
              TCell(
                align: TCellAlign.top,
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lesson.name),
                    Text(lesson.time),
                    Text(lesson.room),
                    Text(lesson.teacher),
                  ],
                ),
              ),
          ],
        ),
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

class _TimetablePage extends StatelessWidget {
  const _TimetablePage({required this.copy});

  final AppCopy copy;

  static const _sampleRows = [
    ['1', '架空科目 A', '', '架空科目 B', '', '架空科目 C'],
    ['2', '', '架空科目 D', '', '架空科目 E', ''],
    ['3', '架空科目 F', '', '', '架空科目 G', ''],
    ['4', '', '架空科目 H', '架空科目 I', '', '架空科目 J'],
  ];

  @override
  Widget build(BuildContext context) {
    final headers = copy.weekdays;
    final columns = List<TTableColumn<List<String>>>.generate(
      headers.length,
      (index) => TTableColumn<List<String>>(
        id: 'day-$index',
        header: Text(headers[index]),
        cellBuilder: (_, row, _) => Text(row[index]),
      ),
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(copy.sampleData),
        const SizedBox(height: 16),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: 720,
            child: TTable(columns: columns, data: _sampleRows),
          ),
        ),
      ],
    );
  }
}

class _PlaceholderPage extends StatelessWidget {
  const _PlaceholderPage({required this.copy});

  final AppCopy copy;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text('${copy.inDevelopment}\n${copy.sampleData}'),
      ),
    );
  }
}

class _MyPage extends StatelessWidget {
  const _MyPage({
    required this.copy,
    required this.selectedLanguage,
    required this.onLanguageChanged,
  });

  final AppCopy copy;
  final AppLanguage selectedLanguage;
  final ValueChanged<AppLanguage> onLanguageChanged;

  static const _languageLabels = {
    AppLanguage.japanese: '日本語',
    AppLanguage.chinese: '中文',
    AppLanguage.english: 'English',
  };

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(copy.inDevelopment),
        const SizedBox(height: 16),
        Text(copy.language),
        const SizedBox(height: 8),
        TCellGroup(
          variant: TCellGroupVariant.card,
          cells: [
            for (final language in AppLanguage.values)
              TCell(
                title: Text(_languageLabels[language]!),
                note: language == selectedLanguage
                    ? const Text('✓')
                    : null,
                onTap: () => onLanguageChanged(language),
              ),
          ],
        ),
      ],
    );
  }
}
