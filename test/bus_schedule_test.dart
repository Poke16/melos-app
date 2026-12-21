import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/bus_schedule.dart';

void main() {
  group('时刻表数据（与官网 PDF 逐班核对）', () {
    test('平日班次数量：田県発 36 便、大学発 33 便', () {
      final monday = DateTime(2026, 12, 14);
      expect(BusSchedule.dayTypeFor(monday), BusDayType.weekday);
      expect(
        BusSchedule.departuresOn(monday, BusDirection.fromStation).length,
        36,
      );
      expect(
        BusSchedule.departuresOn(monday, BusDirection.fromUniversity).length,
        33,
      );
    });

    test('補講班次数量：田県発 19 便、大学発 16 便', () {
      final saturday = DateTime(2026, 12, 5);
      expect(BusSchedule.dayTypeFor(saturday), BusDayType.makeUp);
      expect(
        BusSchedule.departuresOn(saturday, BusDirection.fromStation).length,
        19,
      );
      expect(
        BusSchedule.departuresOn(saturday, BusDirection.fromUniversity).length,
        16,
      );
    });

    test('休日班次数量：田県発 11 便、大学発 10 便', () {
      final holiday = DateTime(2026, 11, 28);
      expect(BusSchedule.dayTypeFor(holiday), BusDayType.holiday);
      expect(
        BusSchedule.departuresOn(holiday, BusDirection.fromStation).length,
        11,
      );
      expect(
        BusSchedule.departuresOn(holiday, BusDirection.fromUniversity).length,
        10,
      );
    });

    test('平日首末班：田県発 08:27～20:48、大学発 08:54～20:35', () {
      final monday = DateTime(2026, 12, 14);
      final fromStation = BusSchedule.departuresOn(
        monday,
        BusDirection.fromStation,
      );
      final fromUniversity = BusSchedule.departuresOn(
        monday,
        BusDirection.fromUniversity,
      );
      expect(fromStation.first.hhmm, '08:27');
      expect(fromStation.last.hhmm, '20:48');
      expect(fromUniversity.first.hhmm, '08:54');
      expect(fromUniversity.last.hhmm, '20:35');
    });

    test('休日大学発末班 17:40、田県発末班 17:48', () {
      final holiday = DateTime(2026, 11, 28);
      expect(
        BusSchedule.departuresOn(
          holiday,
          BusDirection.fromUniversity,
        ).last.hhmm,
        '17:40',
      );
      expect(
        BusSchedule.departuresOn(holiday, BusDirection.fromStation).last.hhmm,
        '17:48',
      );
    });

    test('体育館経由（太字下線）は大学発 18:34・18:35・19:15・19:35・20:15・20:35', () {
      final weekday = BusSchedule.departuresOn(
        DateTime(2026, 12, 14),
        BusDirection.fromUniversity,
      );
      final viaGym = weekday.where((d) => d.viaGym).map((d) => d.hhmm).toList();
      expect(viaGym, ['18:35', '19:15', '19:35', '20:15', '20:35']);
      expect(weekday.firstWhere((d) => d.hhmm == '18:00').viaGym, isFalse);
      final makeUp = BusSchedule.departuresOn(
        DateTime(2026, 12, 5),
        BusDirection.fromUniversity,
      );
      expect(makeUp.firstWhere((d) => d.hhmm == '18:34').viaGym, isTrue);
      expect(
        BusSchedule.departuresOn(
          DateTime(2026, 12, 14),
          BusDirection.fromStation,
        ).any((d) => d.viaGym),
        isFalse,
      );
    });
  });

  group('運行日カレンダー（2026-10～12 月）', () {
    test('補講日：12/5・12/19（土曜）、12/25（金曜）', () {
      expect(BusSchedule.dayTypeFor(DateTime(2026, 12, 5)), BusDayType.makeUp);
      expect(BusSchedule.dayTypeFor(DateTime(2026, 12, 19)), BusDayType.makeUp);
      expect(BusSchedule.dayTypeFor(DateTime(2026, 12, 25)), BusDayType.makeUp);
      expect(BusSchedule.dayTypeFor(DateTime(2026, 10, 3)), BusDayType.makeUp);
    });

    test('特別ダイヤ：12/12（土曜）、11/15（日曜）は時刻を断定しない', () {
      expect(
        BusSchedule.dayTypeFor(DateTime(2026, 12, 12)),
        BusDayType.special,
      );
      expect(
        BusSchedule.dayTypeFor(DateTime(2026, 11, 15)),
        BusDayType.special,
      );
      expect(
        BusSchedule.departuresOn(
          DateTime(2026, 12, 12),
          BusDirection.fromStation,
        ),
        isEmpty,
      );
    });

    test('運休：日曜と 12/26・12/28～12/31', () {
      expect(
        BusSchedule.dayTypeFor(DateTime(2026, 12, 13)),
        BusDayType.noService,
      );
      expect(
        BusSchedule.dayTypeFor(DateTime(2026, 12, 26)),
        BusDayType.noService,
      );
      expect(
        BusSchedule.dayTypeFor(DateTime(2026, 12, 28)),
        BusDayType.noService,
      );
      expect(
        BusSchedule.dayTypeFor(DateTime(2026, 12, 31)),
        BusDayType.noService,
      );
      expect(
        BusSchedule.departuresOn(
          DateTime(2026, 12, 13),
          BusDirection.fromStation,
        ),
        isEmpty,
      );
    });

    test('日历外按星期推定：2027-01-04 平日、01-09 休日、01-10 运休', () {
      expect(BusSchedule.dayTypeFor(DateTime(2027, 1, 4)), BusDayType.weekday);
      expect(BusSchedule.dayTypeFor(DateTime(2027, 1, 9)), BusDayType.holiday);
      expect(
        BusSchedule.dayTypeFor(DateTime(2027, 1, 10)),
        BusDayType.noService,
      );
    });
  });

  group('下一趟车', () {
    test('平日 08:00 田県発下一班 08:27；08:27 整点视为已发车、下一班 08:42', () {
      final first = BusSchedule.nextDeparture(
        DateTime(2026, 12, 14, 8, 0),
        BusDirection.fromStation,
      )!;
      expect(first.hhmm, '08:27');
      expect(first.date, DateTime(2026, 12, 14));
      final atDeparture = BusSchedule.nextDeparture(
        DateTime(2026, 12, 14, 8, 27),
        BusDirection.fromStation,
      )!;
      expect(atDeparture.hhmm, '08:42');
    });

    test('末班已过：平日 20:50 大学发下一班是次日 08:54', () {
      final next = BusSchedule.nextDeparture(
        DateTime(2026, 12, 14, 20, 50),
        BusDirection.fromUniversity,
      )!;
      expect(next.hhmm, '08:54');
      expect(next.date, DateTime(2026, 12, 15));
    });

    test('休日末班已过：11/28 18:00 大学发下一班是 11/30（周一）08:54', () {
      final next = BusSchedule.nextDeparture(
        DateTime(2026, 11, 28, 18, 0),
        BusDirection.fromUniversity,
      )!;
      expect(next.hhmm, '08:54');
      expect(next.date, DateTime(2026, 11, 30));
    });

    test('补讲日：12/5 09:00 田県発下一班 09:16（补讲时刻）', () {
      final next = BusSchedule.nextDeparture(
        DateTime(2026, 12, 5, 9, 0),
        BusDirection.fromStation,
      )!;
      expect(next.hhmm, '09:16');
      expect(next.dayType, BusDayType.makeUp);
    });

    test('特别日跳过：12/12 10:00 田県発下一班是 12/14（周一）08:27', () {
      final next = BusSchedule.nextDeparture(
        DateTime(2026, 12, 12, 10, 0),
        BusDirection.fromStation,
      )!;
      expect(next.hhmm, '08:27');
      expect(next.date, DateTime(2026, 12, 14));
    });

    test('年末：12/25 19:00 田県発下一班是 2027-01-01 08:27（日历外按平日推定）', () {
      final next = BusSchedule.nextDeparture(
        DateTime(2026, 12, 25, 19, 0),
        BusDirection.fromStation,
      )!;
      expect(next.hhmm, '08:27');
      expect(next.date, DateTime(2027, 1, 1));
    });
  });

  group('倒计时', () {
    test('不出现负数：已过班次的剩余时间为 0', () {
      final departure = BusDeparture(
        date: DateTime(2026, 12, 14),
        minutes: 8 * 60 + 27,
        direction: BusDirection.fromStation,
        dayType: BusDayType.weekday,
      );
      expect(
        BusSchedule.countdownTo(DateTime(2026, 12, 14, 8, 28), departure),
        Duration.zero,
      );
      expect(
        BusSchedule.countdownTo(DateTime(2026, 12, 14, 8, 26, 30), departure),
        const Duration(seconds: 30),
      );
    });

    test('格式：0 秒 00:00、65 秒 01:05、3661 秒 1:01:01', () {
      expect(BusSchedule.formatCountdown(Duration.zero), '00:00');
      expect(BusSchedule.formatCountdown(const Duration(seconds: 65)), '01:05');
      expect(
        BusSchedule.formatCountdown(const Duration(seconds: 3661)),
        '1:01:01',
      );
      expect(
        BusSchedule.formatCountdown(const Duration(seconds: 3600)),
        '1:00:00',
      );
    });
  });
}
