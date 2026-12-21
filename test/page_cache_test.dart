import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/page_cache.dart';

void main() {
  group('PageCache', () {
    test('now() 生成当前版本且带取得时间', () {
      final at = DateTime(2026, 12, 14, 8, 30);
      final cache = PageCache.now(['a'], fetchedAt: at);
      expect(cache.version, PageCache.currentVersion);
      expect(cache.isCurrentVersion, isTrue);
      expect(cache.fetchedAt, at);
      expect(cache.data, ['a']);
    });

    test('同一版本可往返编解码', () {
      final cache = PageCache.now([
        'x',
        'y',
      ], fetchedAt: DateTime(2026, 12, 14, 9, 0));
      final restored = PageCache.tryDecode<List<String>>(
        cache.toJson((data) => data),
        (raw) => (raw as List).cast<String>(),
      );
      expect(restored, isNotNull);
      expect(restored!.data, ['x', 'y']);
      expect(restored.fetchedAt, DateTime(2026, 12, 14, 9, 0));
    });

    test('旧版本快照被丢弃', () {
      final old = {
        'version': 0,
        'fetchedAt': '2026-12-14T09:00:00.000',
        'data': ['x'],
      };
      expect(
        PageCache.tryDecode<List<String>>(
          old,
          (raw) => (raw as List).cast<String>(),
        ),
        isNull,
      );
      final future = {
        'version': 99,
        'fetchedAt': '2026-12-14T09:00:00.000',
        'data': ['x'],
      };
      expect(
        PageCache.tryDecode<List<String>>(
          future,
          (raw) => (raw as List).cast<String>(),
        ),
        isNull,
      );
    });

    test('缺失字段与损坏内容被丢弃、不抛错', () {
      const bad = [
        {},
        {'version': 1},
        {'version': 1, 'fetchedAt': 'not-a-date', 'data': []},
        {'version': 1, 'fetchedAt': '2026-12-14T09:00:00.000'},
        {'version': 'one', 'fetchedAt': '2026-12-14T09:00:00.000', 'data': []},
        'not-a-map',
        null,
        42,
      ];
      for (final snapshot in bad) {
        expect(
          PageCache.tryDecode<List<String>>(
            snapshot,
            (raw) => (raw as List).cast<String>(),
          ),
          isNull,
          reason: 'snapshot: $snapshot',
        );
      }
    });

    test('数据解码失败被丢弃', () {
      final snapshot = {
        'version': 1,
        'fetchedAt': '2026-12-14T09:00:00.000',
        'data': 'not-a-list',
      };
      expect(
        PageCache.tryDecode<List<String>>(
          snapshot,
          (raw) => (raw as List).cast<String>(),
        ),
        isNull,
      );
    });
  });
}
