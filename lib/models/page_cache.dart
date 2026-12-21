/// バージョン付きページキャッシュ。
///
/// 取得済みデータを「いつ取得したか」と一緒に保持する。バージョンが
/// [currentVersion] と異なるスナップショットは構造が古いものとして破棄し、
/// 壊れたスナップショットも例外を投げずに破棄する。
/// キャッシュ自体はセッション内メモリに置き、永続化はしない。
/// [tryDecode] は将来の永続化層が保存済みスナップショットを
/// 安全に復元するための入口でもある。
class PageCache<T> {
  /// 現在のキャッシュ構造バージョン。
  static const int currentVersion = 1;

  const PageCache({
    required this.version,
    required this.fetchedAt,
    required this.data,
  });

  /// 現在のバージョンで新しいキャッシュを作る。
  factory PageCache.now(T data, {DateTime? fetchedAt}) => PageCache(
    version: currentVersion,
    fetchedAt: fetchedAt ?? DateTime.now(),
    data: data,
  );

  /// キャッシュ構造のバージョン。
  final int version;

  /// データを取得した日時。
  final DateTime fetchedAt;

  /// 取得済みのデータ。
  final T data;

  /// 構造バージョンが現行と一致するかどうか。
  bool get isCurrentVersion => version == currentVersion;

  /// スナップショットへ変換する。
  Map<String, dynamic> toJson(Object? Function(T value) encodeData) => {
    'version': version,
    'fetchedAt': fetchedAt.toIso8601String(),
    'data': encodeData(data),
  };

  /// スナップショットから復元する。バージョン不一致・欠損・型違い・
  /// 日時解析失敗・デコード失敗のいずれでも null を返し、例外は投げない。
  static PageCache<T>? tryDecode<T>(
    Object? json,
    T Function(Object? raw) decodeData,
  ) {
    try {
      if (json is! Map<String, dynamic>) return null;
      if (json['version'] != currentVersion) return null;
      final fetchedAtRaw = json['fetchedAt'];
      if (fetchedAtRaw is! String) return null;
      final fetchedAt = DateTime.tryParse(fetchedAtRaw);
      if (fetchedAt == null) return null;
      if (!json.containsKey('data')) return null;
      return PageCache(
        version: currentVersion,
        fetchedAt: fetchedAt,
        data: decodeData(json['data']),
      );
    } catch (_) {
      return null;
    }
  }
}
