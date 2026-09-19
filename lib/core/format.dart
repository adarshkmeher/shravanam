/// Small, dependency-free formatting helpers used across the app.
library;

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];
const _monthsShort = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const _weekdays = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
];

String monthName(int month) => _months[(month - 1).clamp(0, 11)];
String monthShort(int month) => _monthsShort[(month - 1).clamp(0, 11)];
String weekdayName(int weekday) => _weekdays[(weekday - 1).clamp(0, 6)];

/// 1:02:03 or 12:34.
String fmtClock(Duration d) {
  if (d.isNegative) d = Duration.zero;
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60);
  final ss = s.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}

/// "42 min", "1 h 5 min", "0 min".
String fmtMinutes(int ms) {
  final totalMin = (ms / 60000).floor();
  if (totalMin < 60) return '$totalMin min';
  final h = totalMin ~/ 60;
  final m = totalMin % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}

/// Compact hours for large totals: "12.5 h".
String fmtHours(int ms) {
  final h = ms / 3600000;
  if (h < 1) return fmtMinutes(ms);
  return '${h.toStringAsFixed(h >= 100 ? 0 : 1)} h';
}

String fmtRemaining(Duration position, Duration duration) {
  final left = duration - position;
  return '${fmtClock(left.isNegative ? Duration.zero : left)} remaining';
}

String fmtBytes(int bytes) {
  if (bytes <= 0) return '0 MB';
  const kb = 1024;
  const mb = kb * 1024;
  const gb = mb * 1024;
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} GB';
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
  return '${(bytes / kb).toStringAsFixed(0)} KB';
}

/// '1973-08-17' -> '17 Aug 1973'. Partial dates degrade gracefully.
String fmtIsoDate(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final p = iso.split('-');
  if (p.length == 3) {
    final m = int.tryParse(p[1]);
    final d = int.tryParse(p[2]);
    if (m != null && d != null && m >= 1 && m <= 12) {
      return '$d ${monthShort(m)} ${p[0]}';
    }
  }
  return iso;
}

/// Local calendar day key: yyyy-MM-dd.
String dayKey(DateTime t) {
  final y = t.year.toString().padLeft(4, '0');
  final m = t.month.toString().padLeft(2, '0');
  final d = t.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime parseDayKey(String key) {
  final p = key.split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

DateTime dateOnly(DateTime t) => DateTime(t.year, t.month, t.day);

/// "Today", "Yesterday", "3 days ago", "12 Aug".
String fmtRelative(int epochMs, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final t = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final days = dateOnly(n).difference(dateOnly(t)).inDays;
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (days < 7) return '$days days ago';
  final sameYear = t.year == n.year;
  return sameYear
      ? '${t.day} ${monthShort(t.month)}'
      : '${t.day} ${monthShort(t.month)} ${t.year}';
}

String fmtLongDate(DateTime t) =>
    '${weekdayName(t.weekday)}, ${t.day} ${monthName(t.month)}';

String fmtTimeOfDay(int hour, int minute) {
  final h12 = hour % 12 == 0 ? 12 : hour % 12;
  final ampm = hour < 12 ? 'AM' : 'PM';
  return '$h12:${minute.toString().padLeft(2, '0')} $ampm';
}
