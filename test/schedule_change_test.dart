
import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/kyuko_hoko.dart';
import 'package:melos_app/models/page_cache.dart';
import 'package:melos_app/models/schedule_change.dart';
import 'package:melos_app/models/week_grid.dart';

void main() {
  final now = DateTime(2026, 12, 14);
  const myCourses = [
    CourseEntry(
      name: '数学',
      teacher: '佐藤先生',
      weekday: DateTime.monday,
      period: 1,
      room: 'A101',
    ),
    CourseEntry(
      name: '英語',
      teacher: '田中先生',
      weekday: DateTime.monday,
      period: 2,
      room: 'B201',
    ),
  ];

  PageCache<ScheduleSnapshot> baseline({
    List<KyukoEntry> kyuko = const [],
    List<CourseEntry> courses = myCourses,
    AcademicTerm term = AcademicTerm.second,
  }) {
    return PageCache.now(
      ScheduleSnapshot(term: term, kyuko: kyuko, courses: courses),
      fetchedAt: now,
    );
  }

  ScheduleChangeCheck check({
    PageCache<ScheduleSnapshot>? base,
    List<KyukoEntry> kyuko = const [],
    List<CourseEntry> courses = myCourses,
    bool kyukoComplete = true,
    bool coursesComplete = true,
    Set<String> notified = const {},
  }) {
    return diffScheduleChanges(
      baseline: base,
      latestKyuko: kyuko,
      latestCourses: courses,
      now: now,
      kyukoComplete: kyukoComplete,
      coursesComplete: coursesComplete,
      alreadyNotifiedIds: notified,
    );
  }

  group('diffScheduleChanges', () {
    test('基線が無い：基線だけ作り、変更は通知しない', () {
      final result = check();
      expect(result.isBaseline, isTrue);
      expect(result.isIncomplete, isFalse);
      expect(result.changes, isEmpty);
      expect(result.newBaseline, isNotNull);
      expect(result.newBaseline!.courses.length, 2);
    });

    test('学期が変わった：基線だけ作り直し、変更は通知しない', () {
      final result = check(
        base: baseline(term: AcademicTerm.first),
        kyuko: [
          KyukoEntry(
            date: DateTime(2026, 12, 14),
            period: 1,
            courseName: '数学',
            kind: KyukoKind.cancelled,
          ),
        ],
      );
      expect(result.isBaseline, isTrue);
      expect(result.changes, isEmpty);
    });

    test('取得・解析が不完全：差分を取らず基線も更新しない', () {
      final result = check(base: baseline(), kyukoComplete: false);
      expect(result.isIncomplete, isTrue);
      expect(result.isBaseline, isFalse);
      expect(result.changes, isEmpty);
      expect(result.newBaseline, isNull);
      final result2 = check(base: baseline(), coursesComplete: false);
      expect(result2.isIncomplete, isTrue);
      expect(result2.newBaseline, isNull);
    });

    test('新規の休講（自分の科目）：変更を 1 件返す', () {
      final result = check(
        base: baseline(),
        kyuko: [
          KyukoEntry(
            date: DateTime(2026, 12, 14),
            period: 1,
            courseName: '数学',
            kind: KyukoKind.cancelled,
          ),
        ],
      );
      expect(result.isBaseline, isFalse);
      expect(result.isIncomplete, isFalse);
      expect(result.changes.length, 1);
      final change = result.changes[0];
      expect(change.kind, ScheduleChangeKind.cancelled);
      expect(change.courseName, '数学');
      expect(change.date, DateTime(2026, 12, 14));
      expect(change.period, 1);
      expect(change.id, 'kyuko|2026-12-14|1|数学|cancelled');
      expect(result.newBaseline, isNotNull);
    });

    test('自分の時間割に無い科目の休講：変更を返さない', () {
      final result = check(
        base: baseline(),
        kyuko: [
          KyukoEntry(
            date: DateTime(2026, 12, 14),
            period: 3,
            courseName: '物理',
            kind: KyukoKind.cancelled,
          ),
        ],
      );
      expect(result.changes, isEmpty);
      expect(result.newBaseline, isNotNull);
    });

    test('新規の補講（自分の科目）：変更を 1 件返す', () {
      final result = check(
        base: baseline(),
        kyuko: [
          KyukoEntry(
            date: DateTime(2026, 12, 21),
            period: 2,
            courseName: '英語',
            kind: KyukoKind.makeup,
          ),
        ],
      );
      expect(result.changes.length, 1);
      expect(result.changes[0].kind, ScheduleChangeKind.makeup);
      expect(result.changes[0].date, DateTime(2026, 12, 21));
    });

    test('教室変更（両方とも解析できた場合）：変更を 1 件返す', () {
      final changed = [
        CourseEntry(
          name: '数学',
          teacher: '佐藤先生',
          weekday: DateTime.monday,
          period: 1,
          room: 'A102',
        ),
        CourseEntry(
          name: '英語',
          teacher: '田中先生',
          weekday: DateTime.monday,
          period: 2,
          room: 'B201',
        ),
      ];
      final result = check(base: baseline(), courses: changed);
      expect(result.changes.length, 1);
      final change = result.changes[0];
      expect(change.kind, ScheduleChangeKind.roomChanged);
      expect(change.courseName, '数学');
      expect(change.roomBefore, 'A101');
      expect(change.roomAfter, 'A102');
      expect(change.date, DateTime(2026, 12, 14));
    });

    test('教室が片方でも欠けている：比較を飛ばし誤報を出さない', () {
      final noRoom = [
        CourseEntry(
          name: '数学',
          teacher: '佐藤先生',
          weekday: DateTime.monday,
          period: 1,
          room: null,
        ),
        CourseEntry(
          name: '英語',
          teacher: '田中先生',
          weekday: DateTime.monday,
          period: 2,
          room: 'B201',
        ),
      ];
      final result = check(base: baseline(), courses: noRoom);
      expect(result.changes, isEmpty);
      final baseNoRoom = baseline(courses: noRoom);
      final result2 = check(base: baseNoRoom);
      expect(result2.changes, isEmpty);
    });

    test('変化なし：連続で差分を取っても変更は出ない', () {
      final result = check(base: baseline());
      expect(result.changes, isEmpty);
      expect(result.isBaseline, isFalse);
      final result2 = check(
        base: PageCache.now(result.newBaseline!, fetchedAt: now),
      );
      expect(result2.changes, isEmpty);
      expect(result2.isBaseline, isFalse);
    });

    test('去重：通知済みの変更は二度返さない', () {
      final entry = KyukoEntry(
        date: DateTime(2026, 12, 14),
        period: 1,
        courseName: '数学',
        kind: KyukoKind.cancelled,
      );
      final result = check(base: baseline(), kyuko: [entry]);
      expect(result.changes.length, 1);
      final id = result.changes[0].id;
      final result2 = check(
        base: baseline(),
        kyuko: [entry],
        notified: {id},
      );
      expect(result2.changes, isEmpty);
      expect(result2.newBaseline, isNotNull);
    });

    test('快照の往復：JSON へ保存して復元できる', () {
      final snapshot = ScheduleSnapshot(
        term: AcademicTerm.second,
        kyuko: [
          KyukoEntry(
            date: DateTime(2026, 12, 14),
            period: 1,
            courseName: '数学',
            kind: KyukoKind.cancelled,
          ),
        ],
        courses: myCourses,
      );
      final cache = PageCache.now(snapshot, fetchedAt: now);
      final json = cache.toJson((value) => value.toJson());
      final restored = PageCache.tryDecode(
        json,
        (raw) => ScheduleSnapshot.fromJson(raw),
      );
      expect(restored, isNotNull);
      expect(restored!.data.kyuko.length, 1);
      expect(restored.data.courses.length, 2);
      expect(restored.data.term, AcademicTerm.second);
      expect(restored.fetchedAt, now);
    });

    test('快照の破損：版本違い・不正な項目は全体を破棄する', () {
      final cache = PageCache.now(
        ScheduleSnapshot(
          term: AcademicTerm.second,
          kyuko: const [],
          courses: myCourses,
        ),
        fetchedAt: now,
      );
      final json = cache.toJson((value) => value.toJson());
      final asMap = Map<String, Object?>.from(json);
      asMap['version'] = 99;
      expect(
        PageCache.tryDecode(asMap, (raw) => ScheduleSnapshot.fromJson(raw)),
        isNull,
      );
      final badMap = Map<String, Object?>.from(json);
      final badData = Map<String, Object?>.from(badMap['data'] as Map);
      badData['kyuko'] = [
        {
          'date': '2026-12-14',
          'period': 9,
          'courseName': '数学',
          'kind': 'cancelled',
        },
      ];
      badMap['data'] = badData;
      expect(
        PageCache.tryDecode(badMap, (raw) => ScheduleSnapshot.fromJson(raw)),
        isNull,
      );
    });

    test('変更の往復：JSON へ保存して復元できる', () {
      final change = ScheduleChange(
        id: 'kyuko|2026-12-14|1|数学|cancelled',
        kind: ScheduleChangeKind.cancelled,
        courseName: '数学',
        date: DateTime(2026, 12, 14),
        period: 1,
      );
      final restored = ScheduleChange.tryFromJson(change.toJson());
      expect(restored, isNotNull);
      expect(restored!.id, change.id);
      expect(restored.kind, ScheduleChangeKind.cancelled);
      expect(restored.date, DateTime(2026, 12, 14));
      expect(ScheduleChange.tryFromJson({'id': 'x'}), isNull);
    });
  });

  group('resolveKyukoComplete（未取得と 0 件の区別）', () {
    test('未取得なら解析が完全でも不完全として扱う', () {
      expect(
        resolveKyukoComplete(fetched: false, parseComplete: true),
        isFalse,
      );
      expect(
        resolveKyukoComplete(fetched: false, parseComplete: false),
        isFalse,
      );
    });

    test('取得済みなら解析の完全性がそのまま効く', () {
      expect(resolveKyukoComplete(fetched: true, parseComplete: true), isTrue);
      expect(
        resolveKyukoComplete(fetched: true, parseComplete: false),
        isFalse,
      );
    });
  });
}
