import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 差分チェックの永続化ストア。
///
/// 保存するものは三つ：基線快照（JSON 文字列）・通知済み変更 ID（一覧）・
/// 未確認の変更（一覧の JSON 文字列）。
/// 読み取り時に壊れた内容は破棄して空として扱い、クラッシュや誤報を出さない。
abstract class ChangeStore {
  /// 基線快照の JSON を読む。無ければ null。
  Future<Map<String, Object?>?> readBaseline();

  /// 基線快照の JSON を保存する。
  Future<void> writeBaseline(Map<String, Object?> json);

  /// 通知済み変更 ID の集合を読む。
  Future<Set<String>> readNotifiedIds();

  /// 通知済み変更 ID の集合を保存する。
  Future<void> writeNotifiedIds(Set<String> ids);

  /// 未確認の変更の一覧（各項目は JSON の map）を読む。
  Future<List<Map<String, Object?>>> readPendingChanges();

  /// 未確認の変更の一覧を保存する。
  Future<void> writePendingChanges(List<Map<String, Object?>> changes);

  /// 保存した三つをすべて消す（キャッシュのクリア用）。
  Future<void> clear();
}

/// [ChangeStore] の SharedPreferences 実装。
class SharedPreferencesChangeStore implements ChangeStore {
  SharedPreferencesChangeStore({Future<SharedPreferences>? prefs})
      : _prefs = prefs ?? SharedPreferences.getInstance();

  static const String _baselineKey = 'change_diff_baseline_v1';
  static const String _notifiedIdsKey = 'change_diff_notified_ids_v1';
  static const String _pendingChangesKey = 'change_diff_pending_v1';

  final Future<SharedPreferences> _prefs;

  @override
  Future<Map<String, Object?>?> readBaseline() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_baselineKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, Object?>.from(decoded);
    } catch (_) {
      return null;
    }
    return null;
  }

  @override
  Future<void> writeBaseline(Map<String, Object?> json) async {
    final prefs = await _prefs;
    await prefs.setString(_baselineKey, jsonEncode(json));
  }

  @override
  Future<Set<String>> readNotifiedIds() async {
    final prefs = await _prefs;
    return prefs.getStringList(_notifiedIdsKey)?.toSet() ?? <String>{};
  }

  @override
  Future<void> writeNotifiedIds(Set<String> ids) async {
    final prefs = await _prefs;
    await prefs.setStringList(_notifiedIdsKey, ids.toList());
  }

  @override
  Future<List<Map<String, Object?>>> readPendingChanges() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_pendingChangesKey);
    if (raw == null) return <Map<String, Object?>>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((item) => Map<String, Object?>.from(item))
            .toList();
      }
    } catch (_) {
      return <Map<String, Object?>>[];
    }
    return <Map<String, Object?>>[];
  }

  @override
  Future<void> writePendingChanges(
    List<Map<String, Object?>> changes,
  ) async {
    final prefs = await _prefs;
    await prefs.setString(_pendingChangesKey, jsonEncode(changes));
  }

  @override
  Future<void> clear() async {
    final prefs = await _prefs;
    await prefs.remove(_baselineKey);
    await prefs.remove(_notifiedIdsKey);
    await prefs.remove(_pendingChangesKey);
  }
}

/// [ChangeStore] のメモリ実装（テスト用。永続化しない）。
class MemoryChangeStore implements ChangeStore {
  Map<String, Object?>? _baseline;
  Set<String> _notifiedIds = <String>{};
  List<Map<String, Object?>> _pendingChanges = <Map<String, Object?>>[];

  @override
  Future<Map<String, Object?>?> readBaseline() async => _baseline;

  @override
  Future<void> writeBaseline(Map<String, Object?> json) async {
    _baseline = Map<String, Object?>.from(json);
  }

  @override
  Future<Set<String>> readNotifiedIds() async => Set<String>.from(_notifiedIds);

  @override
  Future<void> writeNotifiedIds(Set<String> ids) async {
    _notifiedIds = Set<String>.from(ids);
  }

  @override
  Future<List<Map<String, Object?>>> readPendingChanges() async =>
      _pendingChanges
          .map((change) => Map<String, Object?>.from(change))
          .toList();

  @override
  Future<void> writePendingChanges(
    List<Map<String, Object?>> changes,
  ) async {
    _pendingChanges = changes
        .map((change) => Map<String, Object?>.from(change))
        .toList();
  }

  @override
  Future<void> clear() async {
    _baseline = null;
    _notifiedIds = <String>{};
    _pendingChanges = <Map<String, Object?>>[];
  }
}
