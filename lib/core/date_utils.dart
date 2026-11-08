/// Small date/time helpers shared across the app. Pure Dart.

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime nextDay(DateTime d) => DateTime(d.year, d.month, d.day + 1);

/// 'yyyy-MM-dd' – used as the per-day key for completion records.
String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Index 0 = Monday, matching DateTime.weekday - 1.
const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

const monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// 75 -> '1:15'
String formatDuration(int seconds) {
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// 17, 5 -> '5:05 PM'
String formatClock(int hour, int minute) {
  final h12 = hour % 12 == 0 ? 12 : hour % 12;
  final suffix = hour < 12 ? 'AM' : 'PM';
  return '$h12:${minute.toString().padLeft(2, '0')} $suffix';
}
