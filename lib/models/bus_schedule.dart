// 名古屋経済大学スクールバス運行ダイヤ（静的データ）。
//
// 出典は名古屋経済大学公式サイトのみ。
//  - 紹介ページ: https://www.nagoya-ku.ac.jp/access/schoolbus.php
//  - 時刻 PDF（ダイヤ改正 2025-09-27）:
//    https://www.nagoya-ku.ac.jp/wp/wp-content/uploads/2025/09/5605074123ba81c42b68e9a81702990c.pdf
//  - 運行カレンダー PDF（2026 年度 10～12 月期、2026-09-28 更新）:
//    https://www.nagoya-ku.ac.jp/wp/wp-content/uploads/2026/09/7618c59f33aa7a77870a39eb155c7da4.pdf
//
// 時刻は上記 PDF から 2026-12-14 に逐班転記し、目視と PDF テキスト抽出の両方で
// 照合した。太字下線の便は体育館経由（体育館まで約 5 分）。
// 運行カレンダーの対象期間は 2026-10～12 月で、その期間外の日型は曜日で推定する
// （月～金：平日、土：休日、日：運休）。
//
// このファイルは純粋 Dart（Flutter 非依存）で、単体テストで検証する。

/// 官方时刻表的日型分类。
enum BusDayType {
  /// 平日ダイヤ
  weekday,

  /// 補講ダイヤ
  makeUp,

  /// 休日ダイヤ
  holiday,

  /// 運休（その日に運行なし）
  noService,

  /// 特別ダイヤ（運行カレンダーに記載があるが、時刻表 PDF に
  /// 対応する列がなく、本アプリでは時刻を断定できない）
  special,
}

/// 校车方向。
enum BusDirection {
  /// 田県神社前駅発 → 大学行
  fromStation,

  /// 大学発 → 田県神社前駅行
  fromUniversity,
}

/// 一班校车。
class BusDeparture {
  const BusDeparture({
    required this.date,
    required this.minutes,
    required this.direction,
    required this.dayType,
    this.viaGym = false,
  });

  /// 運行日（時刻なし）。
  final DateTime date;

  /// 0 時からの分数（例：8:27 → 507）。
  final int minutes;
  final BusDirection direction;
  final BusDayType dayType;

  /// 太字下線の便＝体育館経由。
  final bool viaGym;

  DateTime get time =>
      DateTime(date.year, date.month, date.day, minutes ~/ 60, minutes % 60);

  String get hhmm =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is BusDeparture &&
      date.year == other.date.year &&
      date.month == other.date.month &&
      date.day == other.date.day &&
      minutes == other.minutes &&
      direction == other.direction &&
      dayType == other.dayType;

  @override
  int get hashCode =>
      Object.hash(date.year, date.month, date.day, minutes, direction, dayType);
}

/// 校车时刻表与运行日历（静态数据 + 纯函数）。
class BusSchedule {
  BusSchedule._();

  static const sourcePageUrl =
      'https://www.nagoya-ku.ac.jp/access/schoolbus.php';
  static const timetablePdfUrl =
      'https://www.nagoya-ku.ac.jp/wp/wp-content/uploads/2025/09/5605074123ba81c42b68e9a81702990c.pdf';
  static const calendarPdfUrl =
      'https://www.nagoya-ku.ac.jp/wp/wp-content/uploads/2026/09/7618c59f33aa7a77870a39eb155c7da4.pdf';

  /// ダイヤ改正日（時刻 PDF 記載）。
  static const effectiveDate = '2025-09-27';

  /// 運行カレンダーの対象期間（2026 年度 10～12 月期）。
  static const calendarPeriod = '2026-10～12';

  /// 时刻：小时 → 该小时的分钟列表（按方向 × 日型）。
  /// 数据与官网 PDF 逐班核对：田県発は平日 36 便・補講 19 便・休日 11 便、
  /// 大学発は平日 33 便・補講 16 便・休日 10 便。
  static const Map<BusDayType, Map<BusDirection, Map<int, List<int>>>>
  _timetable = {
    BusDayType.weekday: {
      BusDirection.fromStation: {
        8: [27, 42, 45],
        9: [1, 16, 30, 47],
        10: [16, 28, 43, 57],
        11: [16, 43],
        12: [16, 47, 57],
        13: [16, 43],
        14: [16, 43],
        15: [16, 30, 46],
        16: [16, 38, 47],
        17: [2, 18, 48],
        18: [7, 28, 48],
        19: [28, 48],
        20: [28, 48],
      },
      BusDirection.fromUniversity: {
        8: [54],
        9: [9, 23, 40],
        10: [9, 21, 36, 50],
        11: [9, 36],
        12: [9, 40, 50],
        13: [9, 36],
        14: [9, 36],
        15: [9, 23, 39],
        16: [9, 30, 40, 55],
        17: [10, 40],
        18: [0, 20, 35],
        19: [15, 35],
        20: [15, 35],
      },
    },
    BusDayType.makeUp: {
      BusDirection.fromStation: {
        8: [27, 45],
        9: [16, 30],
        10: [28, 43],
        11: [16],
        12: [26, 57],
        13: [16, 48],
        14: [43],
        15: [16, 46],
        16: [16, 47],
        17: [18, 48],
        18: [47],
      },
      BusDirection.fromUniversity: {
        9: [23],
        10: [21, 36],
        11: [9],
        12: [19, 50],
        13: [8, 40],
        14: [36],
        15: [9, 39],
        16: [9, 40],
        17: [10, 40],
        18: [34],
      },
    },
    BusDayType.holiday: {
      BusDirection.fromStation: {
        8: [27, 45],
        9: [16],
        10: [43],
        11: [16],
        12: [47],
        13: [16],
        14: [43],
        15: [47],
        16: [47],
        17: [48],
      },
      BusDirection.fromUniversity: {
        9: [9],
        10: [36],
        11: [9],
        12: [40],
        13: [8],
        14: [36],
        15: [39],
        16: [40],
        17: [10, 40],
      },
    },
  };

  /// 体育館経由の便（太字下線）。分で表す。
  static const Map<BusDirection, Set<int>> _viaGymMinutes = {
    BusDirection.fromUniversity: {
      18 * 60 + 34,
      18 * 60 + 35,
      19 * 60 + 15,
      19 * 60 + 35,
      20 * 60 + 15,
      20 * 60 + 35,
    },
    BusDirection.fromStation: {},
  };

  /// 運行カレンダー（2026-10～12 月）の例外日。キーは yyyymmdd。
  /// 曜日だけでは決まらない日（土曜の補講・特別ダイヤ、休日ダイヤの土曜、
  /// 年末年始の運休など）をここに列挙する。
  static const Map<int, BusDayType> _calendarOverrides = {
    // 補講ダイヤの土曜と、補講ダイヤの金曜。
    20261003: BusDayType.makeUp,
    20261017: BusDayType.makeUp,
    20261024: BusDayType.makeUp,
    20261031: BusDayType.makeUp,
    20261107: BusDayType.makeUp,
    20261121: BusDayType.makeUp,
    20261205: BusDayType.makeUp,
    20261219: BusDayType.makeUp,
    20261225: BusDayType.makeUp,
    // 特別ダイヤ（時刻表 PDF に対応する列がないため時刻は断定しない）。
    20261010: BusDayType.special,
    20261011: BusDayType.special,
    20261114: BusDayType.special,
    20261115: BusDayType.special,
    20261212: BusDayType.special,
    // 休日ダイヤの土曜。
    20261128: BusDayType.holiday,
    // 運休（土曜・年末年始）。日曜は曜日推定で運休になる。
    20261226: BusDayType.noService,
    20261228: BusDayType.noService,
    20261229: BusDayType.noService,
    20261230: BusDayType.noService,
    20261231: BusDayType.noService,
  };

  /// 指定日の日型。カレンダー対象期間外は曜日で推定する。
  static BusDayType dayTypeFor(DateTime date) {
    final key = date.year * 10000 + date.month * 100 + date.day;
    final override = _calendarOverrides[key];
    if (override != null) return override;
    if (date.weekday == DateTime.saturday) return BusDayType.holiday;
    if (date.weekday == DateTime.sunday) return BusDayType.noService;
    return BusDayType.weekday;
  }

  /// 指定日の全便（時刻順）。運休日・特別ダイヤの日は空。
  static List<BusDeparture> departuresOn(
    DateTime date,
    BusDirection direction,
  ) => departuresFor(dayTypeFor(date), direction, date);

  /// 指定日型の全便（時刻順）。日型を切り替えて時刻表を閲覧するときに使う。
  static List<BusDeparture> departuresFor(
    BusDayType type,
    BusDirection direction,
    DateTime date,
  ) {
    final byHour = _timetable[type]?[direction];
    if (byHour == null) return const [];
    final day = DateTime(date.year, date.month, date.day);
    final viaGym = _viaGymMinutes[direction] ?? const <int>{};
    final result = <BusDeparture>[];
    final hours = byHour.keys.toList()..sort();
    for (final hour in hours) {
      for (final minute in byHour[hour]!) {
        final minutes = hour * 60 + minute;
        result.add(
          BusDeparture(
            date: day,
            minutes: minutes,
            direction: direction,
            dayType: type,
            viaGym: viaGym.contains(minutes),
          ),
        );
      }
    }
    return result;
  }

  /// 现在之后的第一班车（今天及之后最多 14 天内）。
  /// 発車時刻ちょうどの便は「出発済み」とみなし、次の便を返す
  /// （倒计时が 0 秒で止まらないようにするため）。
  /// 運休日・特別ダイヤの日は時刻表がないため読み飛ばす。
  static BusDeparture? nextDeparture(DateTime now, BusDirection direction) {
    for (var offset = 0; offset < 14; offset++) {
      final day = DateTime(now.year, now.month, now.day + offset);
      for (final departure in departuresOn(day, direction)) {
        if (departure.time.isAfter(now)) return departure;
      }
    }
    return null;
  }

  /// 指定便までの残り時間。負にはならない。
  static Duration countdownTo(DateTime now, BusDeparture departure) {
    final remaining = departure.time.difference(now);
    return remaining.isNegative ? Duration.zero : remaining;
  }

  /// 倒计时文本：1 時間未満は「MM:SS」、それ以上は「H:MM:SS」。
  static String formatCountdown(Duration remaining) {
    final totalSeconds = remaining.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) return '$hours:$mm:$ss';
    return '$mm:$ss';
  }
}
