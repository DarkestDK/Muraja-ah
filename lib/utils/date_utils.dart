class AppDateUtils {
  static String toDateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime fromDateKey(String key) {
    final parts = key.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  static DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static const List<String> weekdayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const List<String> weekdayShortNames = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static const List<String> monthShortNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String weekdayName(int weekday) => weekdayNames[(weekday - 1).clamp(0, 6)];

  static String weekdayShort(int weekday) => weekdayShortNames[(weekday - 1).clamp(0, 6)];

  static String formatShortDate(DateTime dt) {
    return '${weekdayShort(dt.weekday)}, ${monthShortNames[dt.month - 1]} ${dt.day}';
  }

  static String formatFullDate(DateTime dt) {
    return '${weekdayName(dt.weekday)}, ${monthShortNames[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  static String formatTimeOfDayMinutes(int minutesFromMidnight) {
    final normalized = ((minutesFromMidnight % 1440) + 1440) % 1440;
    final h24 = normalized ~/ 60;
    final m = normalized % 60;
    final period = h24 >= 12 ? 'PM' : 'AM';
    final h12 = h24 == 0 ? 12 : (h24 > 12 ? h24 - 12 : h24);
    return '$h12:${m.toString().padLeft(2, '0')} $period';
  }
}
