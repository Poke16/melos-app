import 'dart:async';

// SDK 3.50.3 把 flutter/material.dart 标为弃用并建议改用第三方 material_ui；本项目按 2026-12-12 决定继续用 Flutter 原生 UI，不引入第三方 UI 套件，故忽略此条。
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models/bus_schedule.dart';
import 'models/capture_diagnostics.dart';
import 'models/capture_status.dart';
import 'models/page_cache.dart';
import 'models/course_schedule_parser.dart';
import 'models/portal_nav.dart';
import 'models/portal_content_parser.dart';
import 'models/week_grid.dart';
import 'models/today_courses.dart';
import 'models/kyuko_hoko.dart';
import 'models/schedule_change.dart';
import 'services/background_task_scheduler.dart';
import 'services/change_alert_notifier.dart';
import 'services/change_store.dart';
import 'services/portal_auth.dart';
import 'services/portal_session_keeper.dart';
import 'widgets/portal_web_view.dart';

void main() {
  runApp(const MelosApp());
}

enum AppLanguage { japanese, chinese, english }

/// 画面文案の3言語テーブル。
class AppCopy {
  const AppCopy({
    required this.navigation,
    required this.pageTitles,
    required this.todayClasses,
    required this.unreadNotices,
    required this.language,
    required this.weekdays,
    required this.periodTimes,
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
    required this.nextCourseTitle,
    required this.periodLabel,
    required this.noMoreCoursesToday,
    required this.noCoursesToday,
    required this.nextCourseNotLoaded,
    required this.captureRunning,
    required this.captureSucceeded,
    required this.captureFailed,
    required this.captureOutcomePageNotCaptured,
    required this.captureOutcomeStructureMissing,
    required this.captureOutcomeParsedEmpty,
    required this.captureOutcomeFilteredEmpty,
    required this.exportStructure,
    required this.portalData,
    required this.loginTitle,
    required this.studentId,
    required this.password,
    required this.rememberPassword,
    required this.login,
    required this.authenticationChecking,
    required this.authenticationLoadFailed,
    required this.loginRequired,
    required this.authenticated,
    required this.unauthenticated,
    required this.readNotices,
    required this.noticesEmpty,
    required this.noticesParseFailed,
    required this.portalContentParseFailed,
    required this.staleDataNotice,
    required this.changeAlertTitle,
    required this.changeCancelled,
    required this.changeMakeup,
    required this.changeRoomChanged,
    required this.changeRoomDetail,
    required this.changeDataTime,
    required this.changeUnconfirmed,
    required this.changeUnconfirmedDetail,
    required this.changeDismiss,
    required this.portalContentEmpty,
    required this.back,
    required this.viewTimetable,
    required this.noNotices,
    required this.requiredField,
    required this.bus,
    required this.busNext,
    required this.busFromStation,
    required this.busFromUniversity,
    required this.busWeekday,
    required this.busMakeUp,
    required this.busHoliday,
    required this.busNoService,
    required this.busSpecial,
    required this.busViaGym,
    required this.busCountdown,
    required this.busNoBusToday,
    required this.busNextServiceDay,
    required this.busSource,
    required this.busEffectiveDate,
    required this.busOfflineNote,
    required this.busSpecialNote,
  });

  final List<String> navigation;
  final List<String> pageTitles;
  final String todayClasses;
  final String unreadNotices;
  final String language;
  final List<String> weekdays;
  final List<String> periodTimes;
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
  final String nextCourseTitle;
  final String periodLabel;
  final String noMoreCoursesToday;
  final String noCoursesToday;
  final String nextCourseNotLoaded;
  final String captureRunning;
  final String captureSucceeded;
  final String captureFailed;
  final String captureOutcomePageNotCaptured;
  final String captureOutcomeStructureMissing;
  final String captureOutcomeParsedEmpty;
  final String captureOutcomeFilteredEmpty;
  final String exportStructure;
  final String portalData;
  final String loginTitle;
  final String studentId;
  final String password;
  final String rememberPassword;
  final String login;
  final String authenticationChecking;
  final String authenticationLoadFailed;
  final String loginRequired;
  final String authenticated;
  final String unauthenticated;
  final String readNotices;
  final String noticesEmpty;
  final String noticesParseFailed;
  final String portalContentParseFailed;
  final String staleDataNotice;
  final String changeAlertTitle;
  final String changeCancelled;
  final String changeMakeup;
  final String changeRoomChanged;
  final String changeRoomDetail;
  final String changeDataTime;
  final String changeUnconfirmed;
  final String changeUnconfirmedDetail;
  final String changeDismiss;
  final String portalContentEmpty;
  final String back;
  final String viewTimetable;
  final String noNotices;
  final String requiredField;
  final String bus;
  final String busNext;
  final String busFromStation;
  final String busFromUniversity;
  final String busWeekday;
  final String busMakeUp;
  final String busHoliday;
  final String busNoService;
  final String busSpecial;
  final String busViaGym;
  final String busCountdown;
  final String busNoBusToday;
  final String busNextServiceDay;
  final String busSource;
  final String busEffectiveDate;
  final String busOfflineNote;
  final String busSpecialNote;

  static const AppCopy japanese = AppCopy(
    navigation: ['ホーム', '時間割', 'バス', 'お知らせ', 'すべて', 'マイページ'],
    pageTitles: ['ホーム', '時間割', 'バス', 'お知らせ', 'すべて', 'マイページ'],
    todayClasses: '今日の授業',
    unreadNotices: 'お知らせ',
    language: '言語',
    weekdays: ['時限', '月', '火', '水', '木', '金', '土'],
    periodTimes: [
      '09:30–11:00',
      '11:10–12:40',
      '13:20–14:50',
      '15:00–16:30',
      '16:40–18:10',
    ],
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
    nextCourseTitle: '次の授業',
    periodLabel: '{n}限',
    noMoreCoursesToday: '今日の授業は終了しました',
    noCoursesToday: '今日は授業がありません',
    nextCourseNotLoaded: '時間割はまだ読み込まれていません',
    captureRunning: '読み取り中…',
    captureSucceeded: '前回の読み取り：成功（{count}件）',
    captureFailed: '前回の読み取り：失敗（{reason}）',
    captureOutcomePageNotCaptured: '前回の読み取り：ページを取得できませんでした',
    captureOutcomeStructureMissing: '前回の読み取り：対象の表が見つかりませんでした',
    captureOutcomeParsedEmpty: '前回の読み取り：表はありましたがデータを読み取れませんでした',
    captureOutcomeFilteredEmpty: '前回の読み取り：条件に合うデータがありませんでした',
    exportStructure: 'ページ構造を書き出す',
    portalData: 'ポータルから読み取ったデータ（端末内のみ）',
    loginTitle: 'MELOS にログイン',
    studentId: '学籍番号',
    password: 'パスワード',
    rememberPassword: 'パスワードを保存する',
    login: 'ログイン',
    authenticationChecking: '認証情報を確認しています…',
    authenticationLoadFailed: '認証情報を確認できませんでした。再試行してください。',
    loginRequired: 'ログインするとポータルの情報を表示できます。',
    authenticated: 'ログイン済み',
    unauthenticated: '未ログイン',
    readNotices: 'ポータルのお知らせを読み込む',
    noticesEmpty: 'お知らせはまだ読み込まれていません。',
    noticesParseFailed: 'お知らせを読み取れませんでした。',
    portalContentParseFailed: 'ページを読み取れませんでした。',
    staleDataNotice: 'これは{time}のデータです。更新に失敗しました。',
    changeAlertTitle: '変更のお知らせ',
    changeCancelled: '休講になりました',
    changeMakeup: '補講があります',
    changeRoomChanged: '教室が変更されました',
    changeRoomDetail: '教室：{before} → {after}',
    changeDataTime: 'データ更新：{time}',
    changeUnconfirmed: '今回の更新を確認できませんでした',
    changeUnconfirmedDetail: '休講・補講や教室の変更があるか確認できていません。',
    changeDismiss: '確認した',
    portalContentEmpty: '表示できるポータル情報はありません。',
    back: '戻る',
    viewTimetable: '時間割を見る',
    noNotices: 'お知らせはありません。',
    requiredField: '入力してください。',
    bus: 'バス',
    busNext: '次のバス',
    busFromStation: '田県神社前駅発',
    busFromUniversity: '大学発',
    busWeekday: '平日ダイヤ',
    busMakeUp: '補講ダイヤ',
    busHoliday: '休日ダイヤ',
    busNoService: '運休',
    busSpecial: '特別ダイヤ',
    busViaGym: '体育館経由',
    busCountdown: '発車まで',
    busNoBusToday: '本日の運行は終了しました',
    busNextServiceDay: '次の運行日',
    busSource: '出典：名古屋経済大学公式サイト',
    busEffectiveDate: 'ダイヤ改正 {date}',
    busOfflineNote: 'この時刻表は端末内の静的データです。通信しなくても表示できます。',
    busSpecialNote: '特別ダイヤの日は、公式の時刻表に対応する列がありません。公式カレンダーを確認してください。',
  );

  static const AppCopy chinese = AppCopy(
    navigation: ['首页', '课表', '校车', '通知', '全部', '我的'],
    pageTitles: ['首页', '课表', '校车', '通知', '全部', '我的'],
    todayClasses: '今日课程',
    unreadNotices: '通知',
    language: '语言',
    weekdays: ['节次', '周一', '周二', '周三', '周四', '周五', '周六'],
    periodTimes: [
      '09:30–11:00',
      '11:10–12:40',
      '13:20–14:50',
      '15:00–16:30',
      '16:40–18:10',
    ],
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
    nextCourseTitle: '下一节课',
    periodLabel: '第 {n} 节',
    noMoreCoursesToday: '今天的课程已结束',
    noCoursesToday: '今天没有课程',
    nextCourseNotLoaded: '尚未读取课表，暂时无法判断',
    captureRunning: '正在读取…',
    captureSucceeded: '上次读取：成功（{count} 条）',
    captureFailed: '上次读取：失败（{reason}）',
    captureOutcomePageNotCaptured: '上次读取：未能获取页面',
    captureOutcomeStructureMissing: '上次读取：未找到目标表格',
    captureOutcomeParsedEmpty: '上次读取：表格存在但未能读出数据',
    captureOutcomeFilteredEmpty: '上次读取：没有符合条件的数据',
    exportStructure: '导出页面结构',
    portalData: '从门户读取的数据（仅保留在本机内存）',
    loginTitle: '登录 MELOS',
    studentId: '学号',
    password: '密码',
    rememberPassword: '记住密码',
    login: '登录',
    authenticationChecking: '正在检查登录信息…',
    authenticationLoadFailed: '无法读取登录信息，请重试。',
    loginRequired: '登录后即可查看门户信息。',
    authenticated: '已登录',
    unauthenticated: '未登录',
    readNotices: '读取门户通知',
    noticesEmpty: '尚未读取通知。',
    noticesParseFailed: '无法读取通知。',
    portalContentParseFailed: '无法读取门户页面。',
    staleDataNotice: '这是 {time} 的数据，刷新失败。',
    changeAlertTitle: '变动提醒',
    changeCancelled: '已休讲',
    changeMakeup: '新增补讲',
    changeRoomChanged: '教室已变更',
    changeRoomDetail: '教室：{before} → {after}',
    changeDataTime: '数据更新于 {time}',
    changeUnconfirmed: '本次更新未能确认',
    changeUnconfirmedDetail: '无法确认是否有休讲、补讲或教室变更。',
    changeDismiss: '知道了',
    portalContentEmpty: '没有可显示的门户信息。',
    back: '返回',
    viewTimetable: '查看课表',
    noNotices: '没有通知。',
    requiredField: '请填写此项。',
    bus: '校车',
    busNext: '下一班车',
    busFromStation: '田県神社前站出发',
    busFromUniversity: '大学出发',
    busWeekday: '平日时刻',
    busMakeUp: '补讲时刻',
    busHoliday: '休日时刻',
    busNoService: '停运',
    busSpecial: '特别时刻',
    busViaGym: '经体育馆',
    busCountdown: '距发车',
    busNoBusToday: '今日已无班车',
    busNextServiceDay: '下一个服务日',
    busSource: '来源：名古屋经济大学官网',
    busEffectiveDate: '时刻表修订 {date}',
    busOfflineNote: '本时刻表为本机静态数据，断网也可查看。',
    busSpecialNote: '特别运行日的时刻表未在官方时刻表中公布，请查看官网运行日历。',
  );

  static const AppCopy english = AppCopy(
    navigation: ['Home', 'Timetable', 'Bus', 'Notices', 'All', 'My Page'],
    pageTitles: ['Home', 'Timetable', 'Bus', 'Notices', 'All', 'My Page'],
    todayClasses: "Today's classes",
    unreadNotices: 'Notices',
    language: 'Language',
    weekdays: ['Period', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'],
    periodTimes: [
      '09:30–11:00',
      '11:10–12:40',
      '13:20–14:50',
      '15:00–16:30',
      '16:40–18:10',
    ],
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
    nextCourseTitle: 'Next class',
    periodLabel: 'Period {n}',
    noMoreCoursesToday: 'No more classes today',
    noCoursesToday: 'No classes today',
    nextCourseNotLoaded: 'Timetable has not been loaded yet',
    captureRunning: 'Reading…',
    captureSucceeded: 'Last read: succeeded ({count} items)',
    captureFailed: 'Last read: failed ({reason})',
    captureOutcomePageNotCaptured: 'Last read: could not fetch the page',
    captureOutcomeStructureMissing: 'Last read: target table not found',
    captureOutcomeParsedEmpty:
        'Last read: table found but no data could be read',
    captureOutcomeFilteredEmpty: 'Last read: no data matched the conditions',
    exportStructure: 'Export page structure',
    portalData: 'Read from the portal (kept in device memory only)',
    loginTitle: 'Sign in to MELOS',
    studentId: 'Student ID',
    password: 'Password',
    rememberPassword: 'Remember password',
    login: 'Sign in',
    authenticationChecking: 'Checking saved credentials…',
    authenticationLoadFailed: 'Could not read credentials. Try again.',
    loginRequired: 'Sign in to view portal information.',
    authenticated: 'Signed in',
    unauthenticated: 'Not signed in',
    readNotices: 'Read portal notices',
    noticesEmpty: 'Notices have not been loaded yet.',
    noticesParseFailed: 'Could not read notices.',
    portalContentParseFailed: 'Could not read the portal page.',
    staleDataNotice: 'This is data from {time}. Refresh failed.',
    changeAlertTitle: 'Schedule changes',
    changeCancelled: 'Cancelled',
    changeMakeup: 'Make-up class added',
    changeRoomChanged: 'Room changed',
    changeRoomDetail: 'Room: {before} → {after}',
    changeDataTime: 'Data updated {time}',
    changeUnconfirmed: 'Could not confirm the latest update',
    changeUnconfirmedDetail: 'We could not confirm whether there are cancellations, make-up classes, or room changes.',
    changeDismiss: 'Got it',
    portalContentEmpty: 'No portal information to display.',
    back: 'Back',
    viewTimetable: 'View timetable',
    noNotices: 'There are no notices.',
    requiredField: 'This field is required.',
    bus: 'Bus',
    busNext: 'Next bus',
    busFromStation: 'From Tagata-jinja-mae Sta.',
    busFromUniversity: 'From University',
    busWeekday: 'Weekday',
    busMakeUp: 'Make-up class',
    busHoliday: 'Holiday',
    busNoService: 'No service',
    busSpecial: 'Special',
    busViaGym: 'Via gym',
    busCountdown: 'Departs in',
    busNoBusToday: 'No more buses today',
    busNextServiceDay: 'Next service day',
    busSource: 'Source: Nagoya University of Economics official site',
    busEffectiveDate: 'Timetable revised {date}',
    busOfflineNote:
        'This timetable is static data on your device and works offline.',
    busSpecialNote:
        'No published timetable column exists for special service days. Check the official calendar.',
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

/// 古いデータであることを示すバナー用の時刻表示（M/d HH:mm）。
/// 変更カードの日付表示（M/d）。年は出さない（直近の変更が対象のため）。
String formatChangeDate(DateTime date) {
  return '${date.month}/${date.day}';
}

/// 変更の種類の表示文言（文言表から）。
String changeKindLabel(ScheduleChangeKind kind, AppCopy copy) {
  switch (kind) {
    case ScheduleChangeKind.cancelled:
      return copy.changeCancelled;
    case ScheduleChangeKind.makeup:
      return copy.changeMakeup;
    case ScheduleChangeKind.roomChanged:
      return copy.changeRoomChanged;
  }
}

/// 同じ日かどうかを判定する（時刻は無視する）。
bool _isSameDay(DateTime a, DateTime b) {
  return a.year == b.year && a.month == b.month && a.day == b.day;
}

String formatStaleTime(DateTime time) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '${time.month}/${time.day} $hour:$minute';
}

/// 抓取状态的小字文案（原生页面的空态/错误态下方显示）。
/// 未抓过返回 null（不渲染）。第 7 轮起，带四态判定结果的失败
/// 按四态显示纯信息文案（断点在哪一段一眼可见，文案无括号）；
/// 没有四态结果的旧路径失败（导航级/中断等）仍带出原因代码，
/// 与 [portal] 诊断日志同口径，便于真机对照定位断点。
String? captureStatusText(CaptureStatus status, AppCopy copy) {
  switch (status.phase) {
    case CapturePhase.notStarted:
      return null;
    case CapturePhase.running:
      return copy.captureRunning;
    case CapturePhase.succeeded:
      final base = copy.captureSucceeded.replaceFirst(
        '{count}',
        '${status.itemCount ?? 0}',
      );
      final at = status.updatedAt;
      return at == null ? base : '$base・${formatStaleTime(at)}';
    case CapturePhase.failed:
      final outcomeText = _captureOutcomeText(status, copy);
      if (outcomeText != null) {
        final at = status.updatedAt;
        return at == null
            ? outcomeText
            : '$outcomeText・${formatStaleTime(at)}';
      }
      final base = copy.captureFailed.replaceFirst(
        '{reason}',
        status.failureReason ?? 'unknown',
      );
      final at = status.updatedAt;
      return at == null ? base : '$base・${formatStaleTime(at)}';
  }
}

/// 四态失败对应的小字文案；没有四态结果时返回 null（走原因
/// 代码文案）。parsedEmpty 再按细分区分「被过滤掉」与「解析
/// 本身没产出」。
String? _captureOutcomeText(CaptureStatus status, AppCopy copy) {
  switch (status.outcome) {
    case CaptureOutcome.pageNotCaptured:
      return copy.captureOutcomePageNotCaptured;
    case CaptureOutcome.structureMissing:
      return copy.captureOutcomeStructureMissing;
    case CaptureOutcome.parsedEmpty:
      return status.diagnostics?.emptyKind == ParsedEmptyKind.filteredOut
          ? copy.captureOutcomeFilteredEmpty
          : copy.captureOutcomeParsedEmpty;
    case CaptureOutcome.success:
    case null:
      return null;
  }
}

class _CaptureStatusLine extends StatelessWidget {
  const _CaptureStatusLine({required this.status, required this.copy});

  final CaptureStatus status;
  final AppCopy copy;

  @override
  Widget build(BuildContext context) {
    final text = captureStatusText(status, copy);
    if (text == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: status.phase == CapturePhase.failed
              ? theme.colorScheme.error
              : theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _StaleDataBanner extends StatelessWidget {
  const _StaleDataBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.tertiaryContainer,
      child: ListTile(
        leading: Icon(Icons.history, color: scheme.onTertiaryContainer),
        title: Text(text),
      ),
    );
  }
}

class MelosApp extends StatefulWidget {
  const MelosApp({
    super.key,
    this.credentialStore = const SecureCredentialStore(),
    this.sessionCleaner = const WebViewPortalSessionCleaner(),
    @visibleForTesting this.initialCourses,
    @visibleForTesting this.enableStartupSilentLogin = true,
    @visibleForTesting this.enableSessionKeeper = true,
    @visibleForTesting
    this.rememberPasswordStore = const RememberPasswordStore(),
    @visibleForTesting this.now,
    @visibleForTesting this.initialNotices,
    @visibleForTesting this.initialNoticesError,
    @visibleForTesting this.initialScheduleCaptureStatus,
    @visibleForTesting this.initialNoticesCaptureStatus,
    @visibleForTesting this.initialFunctionContent,
    @visibleForTesting this.initialFunctionError,
    @visibleForTesting this.initialScheduleError,
    @visibleForTesting this.initialSelectedFunction,
    @visibleForTesting this.initialCancelledPeriods,
    @visibleForTesting this.initialPendingChanges,
    @visibleForTesting this.initialChangeCheckAt,
    @visibleForTesting this.initialChangeCheckComplete,
    @visibleForTesting this.initialChangeStore,
    @visibleForTesting this.initialChangeNotifier,
  });

  final CredentialStore credentialStore;
  final PortalSessionCleaner sessionCleaner;
  final List<CourseEntry>? initialCourses;
  final bool enableStartupSilentLogin;
  final bool enableSessionKeeper;
  final RememberPasswordStore rememberPasswordStore;
  final DateTime? now;
  final List<PortalNotice>? initialNotices;
  final String? initialNoticesError;
  final CaptureStatus? initialScheduleCaptureStatus;
  final CaptureStatus? initialNoticesCaptureStatus;
  final PortalContent? initialFunctionContent;
  final String? initialFunctionError;
  final String? initialScheduleError;
  final PortalFunction? initialSelectedFunction;
  final Set<int>? initialCancelledPeriods;
  final List<ScheduleChange>? initialPendingChanges;
  final DateTime? initialChangeCheckAt;
  final bool? initialChangeCheckComplete;
  final ChangeStore? initialChangeStore;
  final ChangeAlertNotifier? initialChangeNotifier;

  @override
  State<MelosApp> createState() => _MelosAppState();
}

class _MelosAppState extends State<MelosApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  AppLanguage _language = AppLanguage.japanese;
  int _selectedTab = 0;
  bool _credentialsLoaded = false;
  bool _hasCredentials = false;
  bool _rememberPassword = true;
  PortalCredentials? _inMemoryCredentials;
  String? _credentialsError;
  List<CourseEntry>? _portalCourses;
  final Map<AcademicTerm, PageCache<List<CourseEntry>>> _scheduleCache = {};
  String? _scheduleError;
  PageCache<List<PortalNotice>>? _noticesCache;
  String? _noticesError;

  /// 抓取链路的可观测状态（第 6 轮）：每次读取课表/通知的成败、
  /// 条数与失败原因，渲染到原生页面的空态小字里。此前抓取失败
  /// 只剩 WebView 页内一闪而过的 snackbar，原生侧与「未读取」
  /// 无法区分，真机实测只能看到空列表、定位不了断点。
  CaptureStatus _scheduleStatus = const CaptureStatus.notStarted();
  CaptureStatus _noticesStatus = const CaptureStatus.notStarted();
  PortalFunction? _selectedFunction;
  PageCache<PortalContent>? _functionCache;
  String? _functionError;
  // 当日休讲的节次。休讲数据的来源下一轮接入，在此之前为空。
  Set<int> _cancelledPeriods = {};
  PageCache<ScheduleSnapshot>? _changeBaseline;
  Set<String> _changeNotifiedIds = <String>{};
  List<ScheduleChange> _pendingChanges = <ScheduleChange>[];
  DateTime? _lastChangeCheckAt;
  bool _lastChangeCheckComplete = true;
  bool _changeStoreReady = false;
  late final ChangeStore _changeStore;
  List<KyukoEntry> _latestKyuko = <KyukoEntry>[];
  bool _latestKyukoComplete = true;

  /// 休講・補講参照をこのセッションで一度でも取得できたかどうか。
  /// 未取得の間は「0 件」と区別し、差分チェックを不完全扱いにして
  /// 基線を空の休講リストで上書きしない（[resolveKyukoComplete]）。
  bool _latestKyukoFetched = false;
  late final ChangeAlertNotifier _changeNotifier;

  /// Keeps one headless WebView alive in the shared portal
  /// environment so the WebView2 browser process — and the portal
  /// session cookie it holds in memory — survives the gaps between
  /// the app's transient login/feature WebViews (round 5; see
  /// portal_session_keeper.dart). Windows-only in effect: elsewhere
  /// the keeper's factory resolves to null and nothing runs.
  final PortalSessionKeeper _sessionKeeper = PortalSessionKeeper();

  /// 后台任务调度器与在跑条目记账（第 9 轮整合设计）。
  /// 后台会话（静默登录续期/课表抓取/通知抓取）各自有独立的
  /// headless WebView 与文档，但共用同一浏览器进程与门户
  /// 服务端会话；结构导出虽是可见页，用的也是同一服务端
  /// 会话。三类任务经 [BackgroundTaskScheduler] 共用一个执行
  /// 槽位：续期（silentLogin，不可抢占）> 导出（manualExport，
  /// 不可抢占）> 抓取（backgroundFetch，可被抢占）。抓取被
  /// 抢占时保持数据、不记失败（见 _runFetchTask）；会话过期
  /// 时抓取抛 SessionExpiredException 退出槽位，外层续期后
  /// 重试一次（见调度器的 scheduleWithSessionRetry）。
  final BackgroundTaskScheduler _taskScheduler =
      BackgroundTaskScheduler();
  OverlayEntry? _activeBackgroundEntry;

  /// 被抢占取消的抓取目标（'schedule' / 'notices'）：导出
  /// 任务结束后补发一次（整合设计⑤）。
  final Set<String> _fetchesCancelledByPreemption = <String>{};

  DateTime get _now => widget.now ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    if (widget.enableSessionKeeper) {
      unawaited(_sessionKeeper.start());
    }
    _portalCourses = widget.initialCourses;
    for (final term in AcademicTerm.values) {
      final courses = widget.initialCourses
          ?.where((course) => course.term == term)
          .toList();
      if (courses != null) {
        _scheduleCache[term] = PageCache.now(courses, fetchedAt: _now);
      }
    }
    if (widget.initialNotices != null) {
      _noticesCache = PageCache.now(widget.initialNotices!, fetchedAt: _now);
    }
    _noticesError = widget.initialNoticesError;
    if (widget.initialScheduleCaptureStatus != null) {
      _scheduleStatus = widget.initialScheduleCaptureStatus!;
    }
    if (widget.initialNoticesCaptureStatus != null) {
      _noticesStatus = widget.initialNoticesCaptureStatus!;
    }
    if (widget.initialFunctionContent != null) {
      _functionCache = PageCache.now(
        widget.initialFunctionContent!,
        fetchedAt: _now,
      );
    }
    _functionError = widget.initialFunctionError;
    _scheduleError = widget.initialScheduleError;
    _selectedFunction = widget.initialSelectedFunction;
    _cancelledPeriods = {...?widget.initialCancelledPeriods};
    _changeStore =
        widget.initialChangeStore ?? SharedPreferencesChangeStore();
    _changeNotifier =
        widget.initialChangeNotifier ?? LocalChangeAlertNotifier();
    if (widget.initialPendingChanges != null) {
      _pendingChanges =
          List<ScheduleChange>.from(widget.initialPendingChanges!);
    }
    _lastChangeCheckAt = widget.initialChangeCheckAt;
    if (widget.initialChangeCheckComplete != null) {
      _lastChangeCheckComplete = widget.initialChangeCheckComplete!;
    }
    unawaited(_hydrateChangeStore());
    _loadCredentials();
  }

  @override
  void dispose() {
    unawaited(_sessionKeeper.stop());
    super.dispose();
  }

  Future<void> _loadCredentials() async {
    try {
      final rememberPassword = await widget.rememberPasswordStore.read();
      final saved = await widget.credentialStore.read();
      if (!mounted) return;
      if (saved != null && !rememberPassword) {
        await widget.credentialStore.delete();
      }
      setState(() {
        _rememberPassword = rememberPassword;
        _hasCredentials = saved != null && rememberPassword;
        _credentialsLoaded = true;
        _credentialsError = null;
      });
      if (saved != null &&
          rememberPassword &&
          widget.enableStartupSilentLogin) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _hasCredentials) {
            unawaited(_runSilentLoginSession());
          }
        });
      }
    } on PlatformException {
      if (!mounted) return;
      setState(() {
        _credentialsLoaded = true;
        _credentialsError = AppCopy.of(_language).authenticationLoadFailed;
      });
    } on MissingPluginException {
      if (!mounted) return;
      setState(() {
        _credentialsLoaded = true;
        _credentialsError = AppCopy.of(_language).authenticationLoadFailed;
      });
    } on FormatException {
      if (!mounted) return;
      setState(() {
        _credentialsLoaded = true;
        _credentialsError = AppCopy.of(_language).authenticationLoadFailed;
      });
    } on Exception {
      // 上記以外の保存層の失敗でも「確認中」のまま固まらせず、
      // 再試行できる復旧画面へ落とす。
      if (!mounted) return;
      setState(() {
        _credentialsLoaded = true;
        _credentialsError = AppCopy.of(_language).authenticationLoadFailed;
      });
    }
  }

  /// 変更ストアを水合する（基線・通知済み ID・未確認の変更を読み込む）。
  ///
  /// 水合が終わるまで差分チェックは走らない。読み込みに失敗しても
  /// 例外を投げず、差分チェックは次回の更新から始める。
  Future<void> _hydrateChangeStore() async {
    try {
      final baselineJson = await _changeStore.readBaseline();
      final restored = baselineJson == null
          ? null
          : PageCache.tryDecode(
              baselineJson,
              (raw) => ScheduleSnapshot.fromJson(raw),
            );
      final notifiedIds = await _changeStore.readNotifiedIds();
      final pendingJson = await _changeStore.readPendingChanges();
      final pending = pendingJson
          .map((item) => ScheduleChange.tryFromJson(item))
          .whereType<ScheduleChange>()
          .toList();
      if (!mounted) return;
      setState(() {
        _changeBaseline = restored;
        _changeNotifiedIds = notifiedIds;
        if (widget.initialPendingChanges == null) {
          _pendingChanges = pending;
        }
        _changeStoreReady = true;
        // 基線の当日休講を、第四輪の接入点へ補種する。
        final now = _now;
        final snapshot = restored?.data;
        if (snapshot != null && snapshot.term == academicTermForDate(now)) {
          for (final entry in snapshot.kyuko) {
            if (entry.kind == KyukoKind.cancelled &&
                _isSameDay(entry.date, now)) {
              _cancelledPeriods.add(entry.period);
            }
          }
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _changeStoreReady = true;
      });
    }
  }

  /// 最新の休講・補講情報と課程を基線と比べ、変更を検出する。
  ///
  /// 水合が終わる前・課程がまだ一度も読めていない場合は何もしない。
  /// 取得・解析が不完全な場合は差分を取らず、基線も更新しない。
  Future<void> _runChangeCheck() async {
    if (!_changeStoreReady) return;
    final courses = _portalCourses;
    if (courses == null) return;
    if (!mounted) return;
    final now = _now;
    final result = diffScheduleChanges(
      baseline: _changeBaseline,
      latestKyuko: _latestKyuko,
      latestCourses: courses,
      now: now,
      kyukoComplete: resolveKyukoComplete(
        fetched: _latestKyukoFetched,
        parseComplete: _latestKyukoComplete,
      ),
      coursesComplete: _scheduleError == null,
      alreadyNotifiedIds: _changeNotifiedIds,
    );
    final fresh = result.changes;
    final newBaseline = result.newBaseline;
    final newBaselineCache = newBaseline == null
        ? null
        : PageCache.now(newBaseline, fetchedAt: now);
    if (result.isIncomplete) {
      setState(() {
        _lastChangeCheckAt = now;
        _lastChangeCheckComplete = false;
      });
      return;
    }
    setState(() {
      if (fresh.isNotEmpty) {
        _pendingChanges = [..._pendingChanges, ...fresh];
        _changeNotifiedIds = {
          ..._changeNotifiedIds,
          ...fresh.map((change) => change.id),
        };
        for (final change in fresh) {
          if (change.kind == ScheduleChangeKind.cancelled &&
              _isSameDay(change.date, now)) {
            _cancelledPeriods.add(change.period);
          }
        }
      }
      // 今回取得できた当日の休講は、基線回（変更通知なし）でも
      // 次回授業カードのスキップ対象へ反映する。水合時の基線シードと
      // 同じ口径にそろえる（以前は新規変更として検出された場合だけ
      // 反映され、初回基線に含まれる当日休講が次回起動まで効かなかった）。
      for (final entry in _latestKyuko) {
        if (entry.kind == KyukoKind.cancelled && _isSameDay(entry.date, now)) {
          _cancelledPeriods.add(entry.period);
        }
      }
      if (newBaselineCache != null) {
        _changeBaseline = newBaselineCache;
      }
      _lastChangeCheckAt = now;
      _lastChangeCheckComplete = true;
    });
    if (fresh.isNotEmpty) {
      final copy = AppCopy.of(_language);
      for (final change in fresh) {
        final title =
            '${change.courseName} — ${changeKindLabel(change.kind, copy)}';
        final date = formatChangeDate(change.date);
        final period =
            copy.periodLabel.replaceFirst('{n}', '${change.period}');
        var body = '$date $period';
        if (change.kind == ScheduleChangeKind.roomChanged) {
          final detail = copy.changeRoomDetail
              .replaceFirst('{before}', change.roomBefore ?? '')
              .replaceFirst('{after}', change.roomAfter ?? '');
          body = '$body $detail';
        }
        unawaited(_changeNotifier.notifyChange(change, title, body));
      }
    }
    try {
      if (newBaselineCache != null) {
        await _changeStore.writeBaseline(
          newBaselineCache.toJson((value) => value.toJson()),
        );
      }
      if (fresh.isNotEmpty) {
        await _changeStore.writeNotifiedIds(_changeNotifiedIds);
        await _changeStore.writePendingChanges(
          _pendingChanges.map((change) => change.toJson()).toList(),
        );
      }
    } catch (_) {
      // 永続化の失敗は無視する。
    }
  }


  /// 课表抓取产物的判定与入库（第 7 轮四态化）。
  ///
  /// 断点顺序：页面没抓到（登录页/字节 0）→ 解析 → 学期过滤 →
  /// 四态落账。学期过滤是第 7 轮显式化的一级：提取脚本回传页面
  /// 当前已选学期，若与要抓的学期明确不同，解析出的条目属于
  /// 另一学期，拒绝入库并记为 parsedEmpty/filteredOut——第 6 轮
  /// 这一步藏在探针的学期门闸里，拆门闸后一度可能把错学期数据
  /// 当本学期入库，现在改为可观测的显式过滤（判定不能时不拦，
  /// 与旧口径一致）。
  void _readSchedule(CaptureExtraction extraction, AcademicTerm term) {
    final copy = AppCopy.of(_language);
    var diagnostics = extraction.diagnostics;
    if (diagnostics.totalHtmlBytes == 0 ||
        diagnostics.onLoginPage ||
        diagnostics.hasSessionTimeout) {
      setState(() {
        _scheduleError = copy.scheduleParseFailed;
        _scheduleStatus = _scheduleStatus.failed(
          reason: diagnostics.onLoginPage
              ? 'login_page'
              : diagnostics.hasSessionTimeout
              ? 'session_expired'
              : 'capture_empty',
          at: _now,
          outcome: CaptureOutcome.pageNotCaptured,
          diagnostics: diagnostics,
        );
      });
      unawaited(_runChangeCheck());
      return;
    }
    try {
      final schedule = CourseScheduleParser().parseSchedule(
        extraction.html,
        term: term,
      );
      final rawCount = schedule.courses.length;
      final wantedTerm = term == AcademicTerm.first ? 'first' : 'second';
      final termMismatch =
          diagnostics.pageTerm != null && diagnostics.pageTerm != wantedTerm;
      final filteredCount = termMismatch ? 0 : rawCount;
      final outcome = classifyCaptureOutcome(
        diagnostics: diagnostics,
        parsedCount: rawCount,
        rawParsedCount: rawCount,
        filteredCount: filteredCount,
      );
      diagnostics = diagnostics.copyWith(
        rawParsedCount: rawCount,
        filteredCount: filteredCount,
        emptyKind: outcome == CaptureOutcome.parsedEmpty
            ? classifyParsedEmptyKind(
                rawParsedCount: rawCount,
                filteredCount: filteredCount,
              )
            : null,
      );
      if (outcome == CaptureOutcome.success) {
        final updatedCache =
            Map<AcademicTerm, PageCache<List<CourseEntry>>>.of(_scheduleCache)
              ..[term] = PageCache.now(schedule.courses, fetchedAt: _now);
        setState(() {
          _scheduleCache
            ..clear()
            ..addAll(updatedCache);
          _portalCourses = _scheduleCache.values
              .expand((cache) => cache.data)
              .toList();
          _scheduleError = null;
          _scheduleStatus = _scheduleStatus.succeeded(
            count: filteredCount,
            at: _now,
            diagnostics: diagnostics,
          );
        });
      } else {
        setState(() {
          _scheduleError = termMismatch ? null : copy.scheduleParseFailed;
          _scheduleStatus = _scheduleStatus.failed(
            reason: termMismatch
                ? 'term_mismatch'
                : outcome == CaptureOutcome.structureMissing
                ? 'structure_missing'
                : 'parsed_empty',
            at: _now,
            outcome: outcome,
            diagnostics: diagnostics,
          );
        });
      }
      unawaited(_runChangeCheck());
    } on ScheduleParseException catch (error) {
      final outcome = classifyCaptureOutcome(
        diagnostics: diagnostics,
        parsedCount: null,
        rawParsedCount: 0,
        filteredCount: 0,
      );
      diagnostics = diagnostics.copyWith(
        rawParsedCount: 0,
        filteredCount: 0,
        emptyKind: outcome == CaptureOutcome.parsedEmpty
            ? ParsedEmptyKind.parserProducedNothing
            : null,
      );
      setState(() {
        _scheduleError = copy.scheduleParseFailed;
        _scheduleStatus = _scheduleStatus.failed(
          reason: 'parse_failed: ${error.message}',
          at: _now,
          outcome: outcome,
          diagnostics: diagnostics,
        );
      });
      unawaited(_runChangeCheck());
    }
  }

  Future<void> _readFunctionContent(
    PortalFunction function,
    String html,
  ) async {
    try {
      final content = const PortalContentParser().parse(html);
      if (!mounted) return;
      setState(() {
        _selectedFunction = function;
        _functionCache = PageCache.now(content, fetchedAt: _now);
        _functionError = null;
      });
    if (function.name == '休講補講参照') {
      final kyuko = parseKyukoHoko(html, now: _now);
      _latestKyuko = kyuko.entries;
      _latestKyukoComplete = kyuko.isComplete;
      _latestKyukoFetched = true;
      await _runChangeCheck();
    }
    } on PortalContentParseException catch (error) {
      if (!mounted) return;
      setState(() {
        _selectedFunction = function;
        _functionError =
            '${AppCopy.of(_language).portalContentParseFailed}'
            '（parse_failed: ${error.message}）';
      });
    if (function.name == '休講補講参照') {
      final kyuko = parseKyukoHoko(html, now: _now);
      _latestKyuko = kyuko.entries;
      _latestKyukoComplete = kyuko.isComplete;
      _latestKyukoFetched = true;
      await _runChangeCheck();
    }
    }
  }

  /// 通知抓取产物的判定与入库（第 7 轮四态化，口径同课表，
  /// 通知无学期过滤，filteredCount 恒等于解析条数）。
  Future<void> _readNotices(CaptureExtraction extraction) async {
    var diagnostics = extraction.diagnostics;
    if (diagnostics.totalHtmlBytes == 0 ||
        diagnostics.onLoginPage ||
        diagnostics.hasSessionTimeout) {
      if (!mounted) return;
      setState(() {
        _noticesError = AppCopy.of(_language).portalLoadFailed;
        _noticesStatus = _noticesStatus.failed(
          reason: diagnostics.onLoginPage
              ? 'login_page'
              : diagnostics.hasSessionTimeout
              ? 'session_expired'
              : 'capture_empty',
          at: _now,
          outcome: CaptureOutcome.pageNotCaptured,
          diagnostics: diagnostics,
        );
      });
      return;
    }
    try {
      final notices = const PortalNoticeParser().parse(extraction.html);
      final outcome = classifyCaptureOutcome(
        diagnostics: diagnostics,
        parsedCount: notices.length,
        rawParsedCount: notices.length,
        filteredCount: notices.length,
      );
      diagnostics = diagnostics.copyWith(
        rawParsedCount: notices.length,
        filteredCount: notices.length,
        emptyKind: outcome == CaptureOutcome.parsedEmpty
            ? ParsedEmptyKind.parserProducedNothing
            : null,
      );
      if (!mounted) return;
      if (outcome == CaptureOutcome.success) {
        setState(() {
          _noticesCache = PageCache.now(notices, fetchedAt: _now);
          _noticesError = null;
          _noticesStatus = _noticesStatus.succeeded(
            count: notices.length,
            at: _now,
            diagnostics: diagnostics,
          );
        });
      } else {
        setState(() {
          _noticesError = AppCopy.of(_language).noticesParseFailed;
          _noticesStatus = _noticesStatus.failed(
            reason: outcome == CaptureOutcome.structureMissing
                ? 'structure_missing'
                : 'parsed_empty',
            at: _now,
            outcome: outcome,
            diagnostics: diagnostics,
          );
        });
      }
    } on PortalContentParseException catch (error) {
      final outcome = classifyCaptureOutcome(
        diagnostics: diagnostics,
        parsedCount: null,
        rawParsedCount: 0,
        filteredCount: 0,
      );
      diagnostics = diagnostics.copyWith(
        rawParsedCount: 0,
        filteredCount: 0,
        emptyKind: outcome == CaptureOutcome.parsedEmpty
            ? ParsedEmptyKind.parserProducedNothing
            : null,
      );
      if (!mounted) return;
      setState(() {
        _noticesError = AppCopy.of(_language).noticesParseFailed;
        _noticesStatus = _noticesStatus.failed(
          reason: 'parse_failed: ${error.message}',
          at: _now,
          outcome: outcome,
          diagnostics: diagnostics,
        );
      });
    }
  }

  /// 读取改走后台会话（第 8 轮）：抓取在专用的 headless
  /// WebView 里跑，与可见浏览完全隔离。1.4.8 真机实测中抓取
  /// 寄生在可见门户页路由上，用户关掉页面（或页面被关）时
  /// 路由 pop 守护把进行中的状态落成 interrupted——抓取既慢
  /// （深链＋等待可达数十秒）又暴露在用户操作面里，结构上
  /// 必然被打断。后台会话没有路由可 pop，用户切换原生页、
  /// 打开/关闭可见门户页都碰不到它；终态由抓取流程自己保证
  /// （产物交付/失败上报/会话异常结束时补报，见
  /// portal_web_view 的 _capturePendingTarget）。
  /// 进行中重复点读取直接忽略，不叠加后台会话。
  void _startScheduleRead(AppCopy copy) {
    if (_scheduleStatus.phase == CapturePhase.running) return;
    final previousStatus = _scheduleStatus;
    setState(() {
      _scheduleError = null;
      _scheduleStatus = _scheduleStatus.running(at: _now);
    });
    unawaited(
      _runFetchTask(
        target: 'schedule',
        copy: copy,
        previousStatus: previousStatus,
      ),
    );
  }

  void _startNoticesRead(AppCopy copy) {
    if (_noticesStatus.phase == CapturePhase.running) return;
    final previousStatus = _noticesStatus;
    setState(() {
      _noticesError = null;
      _noticesStatus = _noticesStatus.running(at: _now);
    });
    unawaited(
      _runFetchTask(
        target: 'notices',
        copy: copy,
        previousStatus: previousStatus,
      ),
    );
  }

  /// 一次后台抓取的调度器任务（第 9 轮整合设计）：经调度器
  /// 以 backgroundFetch 优先级（可被抢占）运行 [ _openFetchSession ]，
  /// 会话过期时由调度器在槽位外续期（[_runSilentLoginSession]）
  /// 后重试一次。三类结局在本方法收口：
  /// * 正常/失败：状态已由回调路径（_readSchedule/_readNotices/
  ///   _handleCaptureFailed）落定，本方法无动作；
  /// * 被抢占取消（WebViewTaskCancelledException）：不记失败、
  ///   不清数据，状态恢复到本次读取之前（[previousStatus]），
  ///   目标记入 [_fetchesCancelledByPreemption]，导出结束后
  ///   补发一次；
  /// * 续期后仍过期（SessionExpiredException 上抛）：落失败
  ///   终态 session_still_expired（四态归 pageNotCaptured）。
  Future<void> _runFetchTask({
    required String target,
    required AppCopy copy,
    required CaptureStatus previousStatus,
  }) async {
    var cancelledByPreemption = false;
    try {
      await _taskScheduler.scheduleWithSessionRetry<void>(
        priority: BackgroundTaskPriority.backgroundFetch,
        preemptible: true,
        dedupeKey: 'fetch_$target',
        ensureSession: _runSilentLoginSession,
        action: (token) => _openFetchSession(target, copy, token),
      );
    } on WebViewTaskCancelledException {
      cancelledByPreemption = true;
    } on SessionExpiredException {
      _handleCaptureFailed(target, 'session_still_expired');
    } on Exception {
      // 抓取失败已由回调路径落状态，这里只防未处理异常
      // 外泄到按钮回调。
    }
    if (cancelledByPreemption && mounted) {
      setState(() {
        if (target == 'schedule') {
          _scheduleStatus = previousStatus;
        } else {
          _noticesStatus = previousStatus;
        }
      });
      _fetchesCancelledByPreemption.add(target);
    }
  }

  /// 打开一次抓取后台会话并等它结束（调度器 action 本体）。
  ///
  /// 结局经回调收口成本方法的返回值/异常：
  /// * 提取产物先查会话过期信号（onLoginPage/hasSessionTimeout，
  ///   整合设计③的双识别在提取脚本侧已合并）：命中则不进
  ///   _readSchedule，记下 SessionExpiredException 待会话结束
  ///   后抛出——action 内不续期、不重入调度（防死锁红线），
  ///   续期重试由调度器在槽位外完成；
  /// * 产物正常交付 → 返回（状态已由 _readSchedule 等落定）；
  /// * 页面失败上报 → 经包装后的 onCaptureFailed 落状态后
  ///   返回（被抢占时页面补报的 capture_session_ended 在此
  ///   被吞掉，取消语义由令牌在下方统一裁决）；
  /// * 令牌被抢占取消且产物未交付 → 抛
  ///   WebViewTaskCancelledException（UI 层不记失败）。
  Future<void> _openFetchSession(
    String target,
    AppCopy copy,
    WebViewCancellationToken token,
  ) async {
    final function = target == 'schedule'
        ? portalFunctions.firstWhere((item) => item.name == '履修登録状況照会')
        : portalFunctions.firstWhere((item) => item.name == '新着掲示');
    final settled = Completer<void>();
    Object? pendingError;
    var delivered = false;
    bool isExpiry(CaptureExtraction extraction) =>
        extraction.diagnostics.onLoginPage ||
        extraction.diagnostics.hasSessionTimeout;
    _openPortal(
      copy,
      function: function,
      backgroundSession: true,
      taskToken: token,
      sessionSettled: settled,
      onScheduleHtml: target == 'schedule'
          ? (extraction, term) {
              if (isExpiry(extraction)) {
                pendingError = const SessionExpiredException();
                return;
              }
              delivered = true;
              _readSchedule(extraction, term);
            }
          : null,
      onNoticesHtml: target == 'notices'
          ? (extraction) async {
              if (isExpiry(extraction)) {
                pendingError = const SessionExpiredException();
                return;
              }
              delivered = true;
              await _readNotices(extraction);
            }
          : null,
      onCaptureFailed: (failedTarget, reason) {
        if (token.isCancelled &&
            token.cancelReason == CancelReason.preempted) {
          return;
        }
        _handleCaptureFailed(failedTarget, reason);
      },
    );
    await settled.future;
    if (!delivered &&
        token.isCancelled &&
        token.cancelReason == CancelReason.preempted) {
      throw const WebViewTaskCancelledException(CancelReason.preempted);
    }
    final error = pendingError;
    if (error != null) throw error;
  }

  /// 静默登录续期会话（调度器 silentLogin 优先级、不可
  /// 抢占、dedupe 合并）：启动时跑一次；抓取检出会话过期时
  /// 由 scheduleWithSessionRetry 在槽位外调它续期。续期
  /// 会话自身就是一个后台门户页（页内完成静默登录后自关），
  /// 本方法等它结束即返回，成败由后续抓取/页面状态体现。
  Future<void> _runSilentLoginSession() async {
    try {
      await _taskScheduler.schedule<void>(
        priority: BackgroundTaskPriority.silentLogin,
        preemptible: false,
        dedupeKey: 'silentLogin',
        action: (token) async {
          final settled = Completer<void>();
          _openPortal(
            AppCopy.of(_language),
            closeOnAuthentication: true,
            backgroundSession: true,
            taskToken: token,
            sessionSettled: settled,
          );
          await settled.future;
        },
      );
    } on Exception {
      // 续期失败不外抛：调用方（启动流程/抓取重试）各自有
      // 失败落点。
    }
  }

  PortalFunction _functionByName(String name) =>
      portalFunctions.firstWhere((item) => item.name == name);

  /// 「ページ構造を書き出す」（第 8 轮改法）：入口保持在
  /// マイページ与原生お知らせ/時間割页、文案不变；打开的
  /// 门户页先把目标功能页加载进 main-frame 并等内容就绪再
  /// 快照，不再只拍首页外壳（第 7 轮的导出就这样导错过一次）。
  /// マイページ入口一次导两个目标，原生页入口导本页目标。
  /// 第 9 轮：导出经调度器以 manualExport 优先级运行，在跑
  /// 的抓取被取消令牌抢占（见 _runExportTask），不让导出与
  /// 抓取在同一服务端会话里并行。
  void _openStructureExport(AppCopy copy, List<String> functionNames) {
    unawaited(_runExportTask(copy, functionNames));
  }

  /// 结构导出任务（第 9 轮整合设计）：经调度器以
  /// manualExport 优先级（不可抢占）运行——在跑的抓取
  /// （backgroundFetch、可抢占）会被调度器取消令牌，页面
  /// 随即 abort 等待、stopLoading 并结束会话，抓取侧以
  /// WebViewTaskCancelledException 收尾（不记失败、保持
  /// 数据，见 _runFetchTask）。导出页是可见页，任务在路由
  /// 关闭时才算结束；导出期间到达的抓取/续期按优先级排队。
  /// 导出结束后，把被抢占取消的抓取补发一次（整合设计⑤）。
  Future<void> _runExportTask(
    AppCopy copy,
    List<String> functionNames,
  ) async {
    try {
      await _taskScheduler.schedule<void>(
        priority: BackgroundTaskPriority.manualExport,
        preemptible: false,
        dedupeKey: 'manualExport',
        action: (token) async {
          final closed = Completer<void>();
          _openPortal(
            copy,
            structureExport: true,
            exportFunctions: [
              for (final name in functionNames) _functionByName(name),
            ],
            taskToken: token,
            onRoutePushed: (routeFuture) {
              unawaited(
                routeFuture.whenComplete(() {
                  if (!closed.isCompleted) closed.complete();
                }),
              );
            },
          );
          await closed.future;
        },
      );
    } on Exception {
      // 导出任务异常不外抛：入口是按钮回调，失败已由页面
      // 内消息呈现。
    }
    if (!mounted) return;
    final pending = Set<String>.of(_fetchesCancelledByPreemption);
    _fetchesCancelledByPreemption.clear();
    if (pending.isEmpty) return;
    final currentCopy = AppCopy.of(_language);
    for (final target in pending) {
      if (target == 'schedule') {
        _startScheduleRead(currentCopy);
      } else if (target == 'notices') {
        _startNoticesRead(currentCopy);
      }
    }
  }

  /// WebView 侧抓取失败的上报入口（portal_web_view 的 onCaptureFailed）。
  /// 解析阶段的失败由 _readSchedule / _readNotices 自己记，
  /// 这里只接导航/提取阶段的失败——这一级连产物都没拿到，
  /// 四态归为 pageNotCaptured（第 7 轮），原因代码保留在
  /// failureReason 里供日志对照。
  void _handleCaptureFailed(String target, String reason) {
    if (!mounted) return;
    setState(() {
      switch (target) {
        case 'schedule':
          _scheduleStatus = _scheduleStatus.failed(
            reason: reason,
            at: _now,
            outcome: CaptureOutcome.pageNotCaptured,
          );
        case 'notices':
          _noticesStatus = _noticesStatus.failed(
            reason: reason,
            at: _now,
            outcome: CaptureOutcome.pageNotCaptured,
          );
        case 'function':
          _functionError =
              '${AppCopy.of(_language).portalContentParseFailed}（$reason）';
      }
    });
  }

  void _openFunction(AppCopy copy, PortalFunction fn) {
    if (fn.isReadOnly) {
      setState(() {
        _selectedFunction = fn;
        _functionCache = null;
        _functionError = null;
      });
    }
    _openPortal(copy, function: fn);
  }

  void _openNotice(AppCopy copy, PortalNotice notice) {
    final function = portalFunctions.firstWhere((item) => item.name == '新着掲示');
    _openPortal(copy, function: function, initialChildTitle: notice.title);
  }

  void _openPortal(
    AppCopy copy, {
    PortalFunction? function,
    PortalCredentials? initialCredentials,
    bool closeOnAuthentication = false,
    bool backgroundSession = false,
    String? initialChildTitle,
    bool structureExport = false,
    List<PortalFunction>? exportFunctions,
    WebViewCancellationToken? taskToken,
    Completer<void>? sessionSettled,
    void Function(CaptureExtraction extraction, AcademicTerm term)?
    onScheduleHtml,
    Future<void> Function(CaptureExtraction extraction)? onNoticesHtml,
    void Function(String target, String reason)? onCaptureFailed,
    void Function(Future<void> routeFuture)? onRoutePushed,
  }) {
    final navigator = _navigatorKey.currentState;
    if (navigator == null) {
      throw StateError('The app navigator is not ready.');
    }
    final contentFunction =
        function != null &&
            function.isReadOnly &&
            function.name != '履修登録状況照会' &&
            function.name != '新着掲示'
        ? function
        : null;
    OverlayEntry? backgroundSessionEntry;
    final page = PortalWebViewPage(
      credentials: widget.credentialStore,
      title: function?.name ?? copy.openPortal,
      externalSiteLabel: copy.externalSite,
      navigationFallbackMessage: copy.navigationFallback,
      loadFailedMessage: copy.portalLoadFailed,
      loginFailedMessage: copy.loginFailed,
      silentLoginFailedMessage: copy.silentLoginFailed,
      readScheduleLabel: copy.readSchedule,
      onScheduleHtml: onScheduleHtml ?? _readSchedule,
      enableStructureExport: structureExport,
      exportTargets: exportFunctions ?? const [],
      onCaptureFailed: onCaptureFailed ?? _handleCaptureFailed,
      onNoticesHtml:
          onNoticesHtml ??
          (function?.name == '新着掲示' ? _readNotices : null),
      taskToken: taskToken,
      onFunctionHtml: contentFunction != null
          ? (html) => _readFunctionContent(contentFunction, html)
          : null,
      initialCredentials: initialCredentials,
      closeOnAuthentication: closeOnAuthentication,
      backgroundSession: backgroundSession,
      rememberPassword: _rememberPassword,
      onCredentialsAuthenticated: (credentials) {
        _inMemoryCredentials = credentials;
      },
      onSessionExpired: () {
        if (!mounted) return;
        setState(() {
          _hasCredentials = false;
          _inMemoryCredentials = null;
        });
      },
      initialChildTitle: initialChildTitle,
      onBackgroundSessionFinished: () {
        if (backgroundSessionEntry?.mounted == true) {
          backgroundSessionEntry!
            ..remove()
            ..dispose();
        }
        if (identical(_activeBackgroundEntry, backgroundSessionEntry)) {
          _activeBackgroundEntry = null;
        }
        // 调度器 action 的等待点（第 9 轮整合设计）：会话以
        // 任何方式结束（正常完成/失败/被取消/进程退出）都
        // 完成它，action 据令牌与回调记录裁决结局，槽位
        // 随之释放，绝不楔死。
        if (sessionSettled != null && !sessionSettled.isCompleted) {
          sessionSettled.complete();
        }
      },
      onAuthenticated: () async {
        if (!mounted) return;
        setState(() {
          _hasCredentials = true;
          _selectedTab = 0;
          _credentialsError = null;
        });
      },
      initialFunction: function,
    );
    if (backgroundSession) {
      // 串行化在调度器层（第 9 轮整合设计）：本方法只被
      // 调度器 action（抓取/续期）或不占槽位的旧路径调用，
      // 条目直接插入；会话结束经 onBackgroundSessionFinished
      // 完成 sessionSettled，action 收尾后槽位才释放。
      final entry = OverlayEntry(builder: (_) => Offstage(child: page));
      backgroundSessionEntry = entry;
      _activeBackgroundEntry = entry;
      navigator.overlay!.insert(entry);
    } else {
      final routeFuture = navigator.push(
        MaterialPageRoute<void>(builder: (_) => page),
      );
      onRoutePushed?.call(routeFuture);
    }
    // 第 6 轮曾在这里挂「路由 pop 时把进行中状态落为
    // interrupted」的中断守护，第 8 轮删除：课表/通知抓取已
    // 改走后台会话（没有路由可 pop），守护仅剩的触发面反而
    // 是误伤——后台抓取进行中用户打开又关掉任意可见门户页，
    // 都会把无辜的进行中状态打成 interrupted。终态改由抓取
    // 流程自己保证（见 _startScheduleRead 的说明）。
  }

  Future<void> _clearCredentials() async {
    await clearPortalCredentials(
      credentials: widget.credentialStore,
      session: widget.sessionCleaner,
    );
    if (!mounted) return;
    setState(() {
      _hasCredentials = false;
      _inMemoryCredentials = null;
      _selectedTab = 0;
      _scheduleCache.clear();
      _portalCourses = null;
      _scheduleError = null;
      _scheduleStatus = const CaptureStatus.notStarted();
      _noticesCache = null;
      _noticesError = null;
      _noticesStatus = const CaptureStatus.notStarted();
      _selectedFunction = null;
      _functionCache = null;
      _functionError = null;
      _changeBaseline = null;
      _changeNotifiedIds = <String>{};
      _pendingChanges = <ScheduleChange>[];
      _lastChangeCheckAt = null;
      _lastChangeCheckComplete = true;
      _latestKyuko = <KyukoEntry>[];
      _latestKyukoComplete = true;
      _latestKyukoFetched = false;
      _cancelledPeriods = <int>{};
    });
    try {
      await _changeStore.clear();
    } catch (_) {
      // 変更ストアの消去失敗は無視する。
    }
  }

  Future<void> _submitCredentials(PortalCredentials credentials) async {
    if (!_rememberPassword) {
      await widget.credentialStore.delete();
    }
    _openPortal(
      AppCopy.of(_language),
      initialCredentials: credentials,
      closeOnAuthentication: true,
    );
  }

  Future<void> _setRememberPassword(bool value) async {
    await widget.rememberPasswordStore.write(value);
    if (!value) {
      await widget.credentialStore.delete();
    } else if (_inMemoryCredentials != null) {
      await widget.credentialStore.write(_inMemoryCredentials!);
    }
    if (!mounted) return;
    setState(() {
      _rememberPassword = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final copy = AppCopy.of(_language);
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF0052D9));
    return MaterialApp(
      navigatorKey: _navigatorKey,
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
      home: !_credentialsLoaded
          ? _StatusPage(message: copy.authenticationChecking)
          : _credentialsError != null
          ? _CredentialRecoveryPage(
              copy: copy,
              error: _credentialsError!,
              onRetry: _loadCredentials,
            )
          : !_hasCredentials
          ? _LoginPage(
              copy: copy,
              onSubmit: _submitCredentials,
              rememberPassword: _rememberPassword,
              onRememberPasswordChanged: _setRememberPassword,
            )
          : Scaffold(
              appBar: AppBar(
                leading: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Image.asset(
                    'assets/images/emblem.png',
                    fit: BoxFit.contain,
                  ),
                ),
                title: Text(
                  _selectedTab == 4 && _selectedFunction != null
                      ? _selectedFunction!.name
                      : copy.pageTitles[_selectedTab],
                ),
              ),
              body: IndexedStack(
                index: _selectedTab,
                children: [
                  _HomePage(
                    copy: copy,
                    courses: _portalCourses,
                    now: widget.now,
                    cancelledPeriods: _cancelledPeriods,
    pendingChanges: _pendingChanges,
    changeCheckAt: _lastChangeCheckAt,
    changeCheckComplete: _lastChangeCheckComplete,
    onDismissChange: (change) async {
      final remaining =
          _pendingChanges.where((c) => c.id != change.id).toList();
      setState(() {
        _pendingChanges = remaining;
      });
      try {
        await _changeStore.writePendingChanges(
          remaining.map((c) => c.toJson()).toList(),
        );
      } catch (_) {
        // 永続化の失敗は無視する（表示上は既に閉じた）。
      }
    },
                    notices: _noticesCache?.data,
                    scheduleCaptureStatus: _scheduleStatus,
                    onShowNotices: () => setState(() => _selectedTab = 3),
                    onShowTimetable: () => setState(() => _selectedTab = 1),
                    onReadSchedule: () => _startScheduleRead(copy),
                  ),
                  _TimetablePage(
                    copy: copy,
                    courses: _portalCourses,
                    scheduleError: _scheduleError,
                    captureStatus: _scheduleStatus,
                    scheduleFetchedAt: {
                      for (final entry in _scheduleCache.entries)
                        entry.key: entry.value.fetchedAt,
                    },
                    onReadSchedule: () => _startScheduleRead(copy),
                    onExportStructure: () =>
                        _openStructureExport(copy, ['履修登録状況照会']),
                    now: widget.now,
                  ),
                  BusPage(copy: copy, now: widget.now),
                  _NoticesPage(
                    copy: copy,
                    notices: _noticesCache?.data,
                    error: _noticesError,
                    captureStatus: _noticesStatus,
                    staleFetchedAt: _noticesCache?.fetchedAt,
                    onReadNotices: () => _startNoticesRead(copy),
                    onOpenNotice: (notice) => _openNotice(copy, notice),
                    onExportStructure: () =>
                        _openStructureExport(copy, ['新着掲示']),
                  ),
                  _AllFunctionsPage(
                    copy: copy,
                    selectedFunction: _selectedFunction,
                    content: _functionCache?.data,
                    error: _functionError,
                    staleFetchedAt: _functionCache?.fetchedAt,
                    onBack: () {
                      setState(() {
                        _selectedFunction = null;
                        _functionCache = null;
                        _functionError = null;
                      });
                    },
                    onOpenFunction: (function) => _openFunction(copy, function),
                  ),
                  _MyPage(
                    copy: copy,
                    isAuthenticated: _hasCredentials,
                    selectedLanguage: _language,
                    onOpenPortal: () => _openPortal(copy),
                    onExportStructure: () => _openStructureExport(copy, [
                      '新着掲示',
                      '履修登録状況照会',
                    ]),
                    onClearCredentials: _clearCredentials,
                    rememberPassword: _rememberPassword,
                    onRememberPasswordChanged: _setRememberPassword,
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
                    icon: const Icon(Icons.directions_bus_outlined),
                    selectedIcon: const Icon(Icons.directions_bus),
                    label: copy.navigation[2],
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.notifications_outlined),
                    selectedIcon: const Icon(Icons.notifications),
                    label: copy.navigation[3],
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.grid_view_outlined),
                    selectedIcon: const Icon(Icons.grid_view),
                    label: copy.navigation[4],
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.person_outlined),
                    selectedIcon: const Icon(Icons.person),
                    label: copy.navigation[5],
                  ),
                ],
              ),
            ),
    );
  }
}

/// 首页「下一节课」卡片：显示下一节课的时间、科目、老师。
/// 教室只在解析出可靠值时才显示（课表网格不含教室信息时为 null，不显示）。
/// 没有下一节课时显示明确的空状态文案（今天已无课 / 今天没有课）。
/// 変更の提示カード（ホームの最上部）。
///
/// 未確認の変更を一件ずつ並べ、逐条閉じることができる。
/// 脚注にデータの更新時刻を表示する。
class _ChangeAlertCard extends StatelessWidget {
  const _ChangeAlertCard({
    required this.copy,
    required this.changes,
    required this.changeCheckAt,
    required this.onDismissChange,
  });

  final AppCopy copy;
  final List<ScheduleChange> changes;
  final DateTime? changeCheckAt;
  final void Function(ScheduleChange)? onDismissChange;

  IconData _icon(ScheduleChangeKind kind) {
    switch (kind) {
      case ScheduleChangeKind.cancelled:
        return Icons.event_busy_outlined;
      case ScheduleChangeKind.makeup:
        return Icons.add_circle_outline;
      case ScheduleChangeKind.roomChanged:
        return Icons.meeting_room_outlined;
    }
  }

  String _subtitle(ScheduleChange change) {
    final date = formatChangeDate(change.date);
    final period = copy.periodLabel.replaceAll('{n}', '${change.period}');
    final time = copy.periodTimes[change.period - 1];
    final lines = <String>[
      '$date $period $time',
      changeKindLabel(change.kind, copy),
    ];
    if (change.kind == ScheduleChangeKind.roomChanged) {
      lines.add(
        copy.changeRoomDetail
            .replaceFirst('{before}', change.roomBefore ?? '')
            .replaceFirst('{after}', change.roomAfter ?? ''),
      );
    }
    return lines.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final checkAt = changeCheckAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(copy.changeAlertTitle, style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Card(
          key: const ValueKey('changeAlertCard'),
          child: Column(
            children: [
              for (final change in changes)
                ListTile(
                  leading: Icon(_icon(change.kind)),
                  title: Text(
                    change.courseName,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(_subtitle(change)),
                  isThreeLine:
                      change.kind == ScheduleChangeKind.roomChanged,
                  trailing: IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: copy.changeDismiss,
                    onPressed: onDismissChange == null
                        ? null
                        : () => onDismissChange!(change),
                  ),
                ),
              if (checkAt != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      copy.changeDataTime.replaceFirst(
                        '{time}',
                        formatStaleTime(checkAt),
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 今回の更新を確認できなかったことを示すカード。
///
/// 取得・解析が不完全な場合に表示し、「提醒なし＝変化なし」だと
/// 誤解されないようにする。
class _ChangeUnconfirmedCard extends StatelessWidget {
  const _ChangeUnconfirmedCard({required this.copy});

  final AppCopy copy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const ValueKey('changeUnconfirmedCard'),
      child: ListTile(
        leading: const Icon(Icons.help_outline),
        title: Text(
          copy.changeUnconfirmed,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(copy.changeUnconfirmedDetail),
        isThreeLine: true,
      ),
    );
  }
}


class _NextCourseCard extends StatelessWidget {
  const _NextCourseCard({
    required this.copy,
    required this.next,
    required this.hasCoursesToday,
    required this.coursesLoaded,
    required this.onShowTimetable,
    this.captureStatus = const CaptureStatus.notStarted(),
  });

  final AppCopy copy;
  final TodayCourseItem? next;
  final bool hasCoursesToday;

  /// 课表是否已成功读取过。未取得时 next 恒为 null，但那是
  /// 「不知道有没有课」，绝不能断言「今日は授業がありません」
  /// （第 6 轮：1.4.6 真机在有课的周二误报过此文案）。
  final bool coursesLoaded;
  final VoidCallback onShowTimetable;

  /// 课表抓取状态（第 7 轮接入）：未取得时卡片副标题带出四态
  /// 小字，让「为什么还没课表」在主页就可见，不必点进课表页。
  final CaptureStatus captureStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = next;
    final Widget tile;
    if (item == null && !coursesLoaded) {
      final statusText = captureStatusText(captureStatus, copy);
      tile = ListTile(
        leading: const Icon(Icons.cloud_download_outlined),
        title: Text(copy.nextCourseNotLoaded),
        subtitle: statusText == null ? null : Text(statusText),
        onTap: onShowTimetable,
      );
    } else if (item == null) {
      tile = ListTile(
        leading: const Icon(Icons.event_busy_outlined),
        title: Text(
          hasCoursesToday ? copy.noMoreCoursesToday : copy.noCoursesToday,
        ),
        onTap: onShowTimetable,
      );
    } else {
      final course = item.course;
      final room = course.room;
      tile = ListTile(
        leading: const Icon(Icons.schedule_outlined),
        title: Text(
          course.name,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(
          [
            '${copy.periodLabel.replaceAll('{n}', '${course.period}')} ${copy.periodTimes[course.period - 1]}',
            if (room != null && room.isNotEmpty) room,
            if (course.teacher != null) course.teacher!,
          ].join('\n'),
        ),
        isThreeLine: course.teacher != null,
        onTap: onShowTimetable,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(copy.nextCourseTitle, style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Card(key: const ValueKey('nextCourseCard'), child: tile),
      ],
    );
  }
}

class _HomePage extends StatelessWidget {
  const _HomePage({
    required this.copy,
    required this.courses,
    this.now,
    this.cancelledPeriods = const {},
    this.pendingChanges = const [],
    this.changeCheckAt,
    this.changeCheckComplete = true,
    this.onDismissChange,
    required this.notices,
    required this.onShowNotices,
    required this.onShowTimetable,
    required this.onReadSchedule,
    this.scheduleCaptureStatus = const CaptureStatus.notStarted(),
  });

  final AppCopy copy;
  final List<CourseEntry>? courses;
  final CaptureStatus scheduleCaptureStatus;
  final DateTime? now;
  final Set<int> cancelledPeriods;
  final List<ScheduleChange> pendingChanges;
  final DateTime? changeCheckAt;
  final bool changeCheckComplete;
  final void Function(ScheduleChange)? onDismissChange;
  final List<PortalNotice>? notices;
  final VoidCallback onShowNotices;
  final VoidCallback onShowTimetable;
  final VoidCallback onReadSchedule;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = this.now ?? DateTime.now();
    final todayCourses = courses
        ?.where((course) => course.weekday == now.weekday)
        .toList();
    final next = nextCourse(
      courses ?? const [],
      now,
      cancelledPeriods: cancelledPeriods,
    );
    final hasCoursesToday = todayCourses != null && todayCourses.isNotEmpty;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (pendingChanges.isNotEmpty) ...[
          _ChangeAlertCard(
            copy: copy,
            changes: pendingChanges,
            changeCheckAt: changeCheckAt,
            onDismissChange: onDismissChange,
          ),
          const SizedBox(height: 16),
        ],
        if (!changeCheckComplete && changeCheckAt != null) ...[
          _ChangeUnconfirmedCard(copy: copy),
          const SizedBox(height: 16),
        ],
        _NextCourseCard(
          copy: copy,
          next: next,
          hasCoursesToday: hasCoursesToday,
          coursesLoaded: courses != null,
          captureStatus: scheduleCaptureStatus,
          onShowTimetable: onShowTimetable,
        ),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: Icon(Icons.notifications_outlined, color: scheme.primary),
            title: Text(copy.unreadNotices),
            subtitle: Text(
              notices == null ? copy.noticesEmpty : '${notices!.length}',
            ),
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
        if (todayCourses == null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.calendar_today_outlined),
              title: Text(copy.readSchedule),
              trailing: const Icon(Icons.chevron_right),
              onTap: onReadSchedule,
            ),
          )
        else if (todayCourses.isEmpty)
          Card(
            child: ListTile(
              leading: const Icon(Icons.event_busy_outlined),
              title: Text(copy.scheduleEmpty),
              trailing: const Icon(Icons.chevron_right),
              onTap: onShowTimetable,
            ),
          )
        else
          for (final course in todayCourses)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                title: Text(
                  course.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  [
                    copy.periodTimes[course.period - 1],
                    if (course.room != null) course.room!,
                    if (course.teacher != null) course.teacher!,
                  ].join('\n'),
                ),
                isThreeLine: course.teacher != null,
                onTap: onShowTimetable,
              ),
            ),
        if (todayCourses != null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onShowTimetable,
              child: Text(copy.viewTimetable),
            ),
          ),
      ],
    );
  }
}

class _TimetablePage extends StatefulWidget {
  const _TimetablePage({
    required this.copy,
    required this.courses,
    required this.scheduleError,
    required this.onReadSchedule,
    required this.onExportStructure,
    required this.scheduleFetchedAt,
    this.captureStatus = const CaptureStatus.notStarted(),
    this.now,
  });

  final AppCopy copy;
  final List<CourseEntry>? courses;
  final String? scheduleError;
  final VoidCallback onReadSchedule;
  final VoidCallback onExportStructure;
  final Map<AcademicTerm, DateTime> scheduleFetchedAt;
  final CaptureStatus captureStatus;
  final DateTime? now;

  @override
  State<_TimetablePage> createState() => _TimetablePageState();
}

class _TimetablePageState extends State<_TimetablePage> {
  late AcademicTerm _term;

  @override
  void initState() {
    super.initState();
    _term = academicTermForDate(widget.now ?? DateTime.now());
  }

  @override
  Widget build(BuildContext context) {
    final copy = widget.copy;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final termCourses = (widget.courses ?? const <CourseEntry>[]).where(
      (course) => course.term == _term,
    );
    final grid = buildWeekGrid(termCourses.toList());
    final now = widget.now ?? DateTime.now();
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
          copy.portalData,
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
        _CaptureStatusLine(status: widget.captureStatus, copy: copy),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: widget.onExportStructure,
            child: Text(copy.exportStructure),
          ),
        ),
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
        if (widget.scheduleError != null &&
            termCourses.isNotEmpty &&
            widget.scheduleFetchedAt[_term] != null)
          _StaleDataBanner(
            text: copy.staleDataNotice.replaceAll(
              '{time}',
              formatStaleTime(widget.scheduleFetchedAt[_term]!),
            ),
          ),
        if (widget.scheduleError != null &&
            (widget.courses == null || termCourses.isEmpty))
          Card(
            child: ListTile(
              leading: Icon(Icons.error_outline, color: scheme.error),
              title: Text(widget.scheduleError!),
            ),
          )
        else if (widget.courses == null || termCourses.isEmpty)
          Card(
            child: ListTile(
              leading: const Icon(Icons.event_busy_outlined),
              title: Text(
                widget.courses == null
                    ? copy.portalContentEmpty
                    : copy.scheduleEmpty,
              ),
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
            widget.copy.periodTimes[period],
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
            if (courses[index].room case final room?) ...[
              Text(
                room,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (courses[index].teacher case final teacher?) ...[
              const SizedBox(height: 2),
              Text(
                teacher,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// バス页面：学校校车（田県神社前駅 ↔ 大学）时刻表 + 下一趟车倒计时。
///
/// 时刻表是官网 PDF（2025-09-27 改正）的静态数据，见
/// [BusSchedule]。倒计时按本机时钟每秒刷新；断网也能显示。
/// [now] はテスト用に現在時刻を注入するためのもので、
/// 指定しなければ [DateTime.now] を使う。
class BusPage extends StatefulWidget {
  const BusPage({super.key, required this.copy, this.now});

  final AppCopy copy;
  final DateTime? now;

  @override
  State<BusPage> createState() => _BusPageState();
}

class _BusPageState extends State<BusPage> {
  BusDirection _direction = BusDirection.fromStation;
  BusDayType _viewType = BusDayType.weekday;
  Timer? _timer;
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    _now = widget.now ?? DateTime.now();
    final todayType = BusSchedule.dayTypeFor(_now);
    _viewType = switch (todayType) {
      BusDayType.weekday ||
      BusDayType.makeUp ||
      BusDayType.holiday => todayType,
      _ => BusDayType.weekday,
    };
    if (widget.now == null) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _now = DateTime.now());
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _dayTypeLabel(BusDayType type) => switch (type) {
    BusDayType.weekday => widget.copy.busWeekday,
    BusDayType.makeUp => widget.copy.busMakeUp,
    BusDayType.holiday => widget.copy.busHoliday,
    BusDayType.noService => widget.copy.busNoService,
    BusDayType.special => widget.copy.busSpecial,
  };

  @override
  Widget build(BuildContext context) {
    final copy = widget.copy;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final today = DateTime(_now.year, _now.month, _now.day);
    final todayType = BusSchedule.dayTypeFor(today);
    final next = BusSchedule.nextDeparture(_now, _direction);
    final viewingToday = _viewType == todayType;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<BusDirection>(
          segments: [
            ButtonSegment(
              value: BusDirection.fromStation,
              label: Text(copy.busFromStation),
              icon: const Icon(Icons.train_outlined),
            ),
            ButtonSegment(
              value: BusDirection.fromUniversity,
              label: Text(copy.busFromUniversity),
              icon: const Icon(Icons.school_outlined),
            ),
          ],
          selected: {_direction},
          onSelectionChanged: (selected) =>
              setState(() => _direction = selected.first),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(copy.busNext, style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                if (todayType == BusDayType.noService)
                  Text('${_dayTypeLabel(todayType)}：${copy.busNoBusToday}'),
                if (todayType == BusDayType.special) Text(copy.busSpecialNote),
                if (next == null)
                  Text(copy.busNoBusToday)
                else ...[
                  Text(
                    next.hhmm,
                    style: theme.textTheme.displaySmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '${_dayTypeLabel(next.dayType)} · ${_dateLabel(next.date)}${next.viaGym ? ' · ${copy.busViaGym}' : ''}',
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${copy.busCountdown} ${BusSchedule.formatCountdown(BusSchedule.countdownTo(_now, next))}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          children: [
            for (final type in [
              BusDayType.weekday,
              BusDayType.makeUp,
              BusDayType.holiday,
            ])
              ChoiceChip(
                label: Text(_dayTypeLabel(type)),
                selected: _viewType == type,
                onSelected: (_) => setState(() => _viewType = type),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              for (final departure in BusSchedule.departuresFor(
                _viewType,
                _direction,
                today,
              ))
                _DepartureRow(
                  departure: departure,
                  isNext: next == departure,
                  isPast: viewingToday && !departure.time.isAfter(_now),
                  nextLabel: copy.busNext,
                  viaGymLabel: copy.busViaGym,
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          '${copy.busSource} · ${copy.busEffectiveDate.replaceAll('{date}', BusSchedule.effectiveDate)}',
          style: theme.textTheme.bodySmall,
        ),
        Text(
          '${BusSchedule.sourcePageUrl}（${BusSchedule.calendarPeriod}）',
          style: theme.textTheme.bodySmall,
        ),
        Text(copy.busOfflineNote, style: theme.textTheme.bodySmall),
      ],
    );
  }

  String _dateLabel(DateTime date) {
    final weekday = widget.copy.weekdays[date.weekday];
    return '${date.month}/${date.day}（$weekday）';
  }
}

class _DepartureRow extends StatelessWidget {
  const _DepartureRow({
    required this.departure,
    required this.isNext,
    required this.isPast,
    required this.nextLabel,
    required this.viaGymLabel,
  });

  final BusDeparture departure;
  final bool isNext;
  final bool isPast;
  final String nextLabel;
  final String viaGymLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final row = ListTile(
      title: Text(
        departure.hhmm,
        style: TextStyle(
          fontWeight: isNext ? FontWeight.bold : FontWeight.normal,
          color: isNext ? scheme.primary : null,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (departure.viaGym) Text(viaGymLabel),
          if (isNext) ...[
            const SizedBox(width: 8),
            Chip(label: Text(nextLabel)),
          ],
        ],
      ),
    );
    if (!isPast) return row;
    return Opacity(opacity: 0.45, child: row);
  }
}

class _NoticesPage extends StatelessWidget {
  const _NoticesPage({
    required this.copy,
    required this.notices,
    required this.error,
    required this.onReadNotices,
    required this.onOpenNotice,
    required this.onExportStructure,
    required this.staleFetchedAt,
    this.captureStatus = const CaptureStatus.notStarted(),
  });

  final AppCopy copy;
  final List<PortalNotice>? notices;
  final String? error;
  final VoidCallback onReadNotices;
  final ValueChanged<PortalNotice> onOpenNotice;
  final VoidCallback onExportStructure;
  final DateTime? staleFetchedAt;
  final CaptureStatus captureStatus;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        OutlinedButton.icon(
          onPressed: onReadNotices,
          icon: const Icon(Icons.refresh),
          label: Text(copy.readNotices),
        ),
        const SizedBox(height: 12),
        _CaptureStatusLine(status: captureStatus, copy: copy),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: onExportStructure,
            child: Text(copy.exportStructure),
          ),
        ),
        if (error != null &&
            notices != null &&
            notices!.isNotEmpty &&
            staleFetchedAt != null)
          _StaleDataBanner(
            text: copy.staleDataNotice.replaceAll(
              '{time}',
              formatStaleTime(staleFetchedAt!),
            ),
          ),
        if (error != null && (notices == null || notices!.isEmpty))
          Card(
            child: ListTile(
              leading: Icon(Icons.error_outline, color: scheme.error),
              title: Text(error!),
            ),
          )
        else if (notices == null || notices!.isEmpty)
          Card(
            child: ListTile(
              leading: const Icon(Icons.notifications_none),
              title: Text(notices == null ? copy.noticesEmpty : copy.noNotices),
            ),
          )
        else
          for (final notice in notices!)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                title: Text(notice.title),
                subtitle: Text('${notice.date}\n${notice.summary}'),
                isThreeLine: true,
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onOpenNotice(notice),
              ),
            ),
      ],
    );
  }
}

class _PortalContentPage extends StatelessWidget {
  const _PortalContentPage({
    required this.copy,
    required this.content,
    required this.error,
    required this.onBack,
    required this.staleFetchedAt,
  });

  final AppCopy copy;
  final PortalContent? content;
  final String? error;
  final VoidCallback onBack;
  final DateTime? staleFetchedAt;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final value = content;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back),
            label: Text(copy.back),
          ),
        ),
        if (error != null && value != null && staleFetchedAt != null)
          _StaleDataBanner(
            text: copy.staleDataNotice.replaceAll(
              '{time}',
              formatStaleTime(staleFetchedAt!),
            ),
          ),
        if (error != null && value == null)
          Card(
            child: ListTile(
              leading: Icon(Icons.error_outline, color: scheme.error),
              title: Text(error!),
            ),
          )
        else if (value == null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(copy.portalContentEmpty),
            ),
          )
        else ...[
          for (final heading in value.headings)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                heading,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          for (final paragraph in value.paragraphs)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(paragraph),
            ),
          for (final table in value.tables) ...[
            if (table.headers.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  table.headers.join(' · '),
                  style: theme.textTheme.titleSmall,
                ),
              ),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var index = 0; index < table.rows.length; index++) ...[
                    if (index > 0) const Divider(height: 1),
                    ListTile(
                      title: Text(table.rows[index].first),
                      subtitle: table.rows[index].length > 1
                          ? Text(table.rows[index].skip(1).join('\n'))
                          : null,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ],
    );
  }
}

class _LoginPage extends StatefulWidget {
  const _LoginPage({
    required this.copy,
    required this.onSubmit,
    required this.rememberPassword,
    required this.onRememberPasswordChanged,
  });

  final AppCopy copy;
  final bool rememberPassword;
  final ValueChanged<bool> onRememberPasswordChanged;
  final ValueChanged<PortalCredentials> onSubmit;

  @override
  State<_LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<_LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _studentId = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _studentId.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final copy = widget.copy;
    return Scaffold(
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsets.all(12),
          child: Image.asset('assets/images/emblem.png', fit: BoxFit.contain),
        ),
        title: Text(copy.loginTitle),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(24),
              shrinkWrap: true,
              children: [
                Text(copy.loginRequired),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _studentId,
                  decoration: InputDecoration(labelText: copy.studentId),
                  textInputAction: TextInputAction.next,
                  validator: (value) => value == null || value.trim().isEmpty
                      ? copy.requiredField
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  decoration: InputDecoration(labelText: copy.password),
                  obscureText: true,
                  textInputAction: TextInputAction.done,
                  validator: (value) => value == null || value.isEmpty
                      ? copy.requiredField
                      : null,
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 16),
                SwitchListTile(
                  title: Text(widget.copy.rememberPassword),
                  value: widget.rememberPassword,
                  onChanged: widget.onRememberPasswordChanged,
                ),
                FilledButton(onPressed: _submit, child: Text(copy.login)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    widget.onSubmit(
      PortalCredentials(
        username: _studentId.text.trim(),
        password: _password.text,
      ),
    );
  }
}

class _StatusPage extends StatelessWidget {
  const _StatusPage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 12),
          Text(message),
        ],
      ),
    ),
  );
}

class _CredentialRecoveryPage extends StatelessWidget {
  const _CredentialRecoveryPage({
    required this.copy,
    required this.error,
    required this.onRetry,
  });

  final AppCopy copy;
  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(error, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: Text(copy.login)),
          ],
        ),
      ),
    ),
  );
}

class _AllFunctionsPage extends StatelessWidget {
  const _AllFunctionsPage({
    required this.copy,
    required this.selectedFunction,
    required this.content,
    required this.error,
    required this.onBack,
    required this.onOpenFunction,
    required this.staleFetchedAt,
  });

  final AppCopy copy;
  final PortalFunction? selectedFunction;
  final PortalContent? content;
  final String? error;
  final VoidCallback onBack;
  final ValueChanged<PortalFunction> onOpenFunction;
  final DateTime? staleFetchedAt;

  @override
  Widget build(BuildContext context) {
    if (selectedFunction != null) {
      return _PortalContentPage(
        copy: copy,
        content: content,
        error: error,
        staleFetchedAt: staleFetchedAt,
        onBack: onBack,
      );
    }
    final theme = Theme.of(context);
    final groups = <String, List<PortalFunction>>{};
    for (final function in [...portalFunctions, ...externalPortalFunctions]) {
      groups.putIfAbsent(function.sectionName, () => []).add(function);
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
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
    required this.isAuthenticated,
    required this.selectedLanguage,
    required this.onOpenPortal,
    required this.onExportStructure,
    required this.onClearCredentials,
    required this.rememberPassword,
    required this.onRememberPasswordChanged,
    required this.onLanguageChanged,
  });

  final AppCopy copy;
  final bool isAuthenticated;
  final AppLanguage selectedLanguage;
  final VoidCallback onOpenPortal;
  final VoidCallback onExportStructure;
  final Future<void> Function() onClearCredentials;
  final bool rememberPassword;
  final ValueChanged<bool> onRememberPasswordChanged;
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
        Card(
          child: ListTile(
            leading: Icon(
              isAuthenticated ? Icons.verified_user_outlined : Icons.person_off,
              color: isAuthenticated ? scheme.primary : scheme.onSurfaceVariant,
            ),
            title: Text(
              isAuthenticated ? copy.authenticated : copy.unauthenticated,
            ),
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
              SwitchListTile(
                title: Text(copy.rememberPassword),
                value: rememberPassword,
                onChanged: onRememberPasswordChanged,
              ),
              ListTile(
                leading: const Icon(Icons.account_balance_outlined),
                title: Text(copy.openPortal),
                trailing: const Icon(Icons.chevron_right),
                onTap: onOpenPortal,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.code_outlined),
                title: Text(copy.exportStructure),
                trailing: const Icon(Icons.chevron_right),
                onTap: onExportStructure,
              ),
              if (isAuthenticated) ...[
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
            ],
          ),
        ),
      ],
    );
  }
}
