import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models/schedule_change.dart';

/// 変更のローカル通知（サーバー不要）。
///
/// 通知はあくまで補助で、ホームの変更カードが確実な提示面。
/// 文言は呼び出し側（文言表を持つ側）が作り、ここでは送るだけにする。
/// 初期化・権限・送信の失敗はすべて無視し、例外を投げない。
abstract class ChangeAlertNotifier {
  /// 一件の変更について通知を一回送る。
  Future<void> notifyChange(ScheduleChange change, String title, String body);
}

/// [ChangeAlertNotifier] の flutter_local_notifications 実装。
///
/// Android / iOS でのみ動作する。Web やデスクトップでは何もしない。
class LocalChangeAlertNotifier implements ChangeAlertNotifier {
  LocalChangeAlertNotifier({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    try {
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const iosSettings = DarwinInitializationSettings();
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );
      await _plugin.initialize(settings: settings);
      _initialized = true;
      if (defaultTargetPlatform == TargetPlatform.android) {
        await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      } else if (defaultTargetPlatform == TargetPlatform.iOS) {
        await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: true, sound: true);
      }
    } catch (_) {
      // 通知の初期化・権限取得の失敗は無視する。
    }
  }

  @override
  Future<void> notifyChange(
    ScheduleChange change,
    String title,
    String body,
  ) async {
    if (kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    try {
      await _ensureInitialized();
      const androidDetails = AndroidNotificationDetails(
        'schedule_changes',
        '授業の変更',
        channelDescription: '休講・補講・教室変更のお知らせ',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      );
      const iosDetails = DarwinNotificationDetails();
      const details = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );
      await _plugin.show(
        id: change.id.hashCode.abs(),
        title: title,
        body: body,
        notificationDetails: details,
      );
    } catch (_) {
      // 通知の送信失敗は無視する。
    }
  }
}

/// [ChangeAlertNotifier] のメモリ実装（テスト用。送った変更を記録する）。
class MemoryChangeAlertNotifier implements ChangeAlertNotifier {
  final List<ScheduleChange> notified = <ScheduleChange>[];
  final List<String> titles = <String>[];
  final List<String> bodies = <String>[];

  @override
  Future<void> notifyChange(
    ScheduleChange change,
    String title,
    String body,
  ) async {
    notified.add(change);
    titles.add(title);
    bodies.add(body);
  }
}
