// Simple helpers to format numbers, currency and dates in Indonesian style.
// Kept dependency-free so the UI demo runs without extra packages.

const List<String> _bulanSingkat = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

const List<String> _hariSingkat = [
  'Sen',
  'Sel',
  'Rab',
  'Kam',
  'Jum',
  'Sab',
  'Min',
];

/// 73000 -> "73.000"
String formatNumber(int value) {
  final negative = value < 0;
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final remaining = digits.length - i;
    buffer.write(digits[i]);
    if (remaining > 1 && remaining % 3 == 1) {
      buffer.write('.');
    }
  }
  return negative ? '-$buffer' : buffer.toString();
}

/// 73000 -> "Rp73.000"
String formatRupiah(int value) {
  if (value < 0) return '-Rp${formatNumber(value.abs())}';
  return 'Rp${formatNumber(value)}';
}

/// Parses "543.000" back into 543000.
int parseFormattedInt(String text) {
  final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return 0;
  return int.tryParse(digits) ?? 0;
}

String twoDigits(int value) => value.toString().padLeft(2, '0');

/// 27 Des 2026
String formatTanggal(DateTime date) {
  return '${date.day} ${_bulanSingkat[date.month - 1]} ${date.year}';
}

/// Min, 27 Des 2026
String formatHariTanggal(DateTime date) {
  return '${_hariSingkat[date.weekday - 1]}, ${formatTanggal(date)}';
}

/// 20 Des 2026 - 26 Des 2026
String formatTanggalRange(DateTime start, DateTime end) {
  return '${formatTanggal(start)} - ${formatTanggal(end)}';
}

/// 11.51
String formatJamMenit(DateTime date) {
  return '${twoDigits(date.hour)}.${twoDigits(date.minute)}';
}

/// 16 Jul 2026 08.44.04
String formatTanggalWaktu(DateTime date) {
  return '${formatTanggal(date)} ${twoDigits(date.hour)}.${twoDigits(date.minute)}.${twoDigits(date.second)}';
}

/// 27/12/2026
String formatTanggalPendek(DateTime date) {
  return '${twoDigits(date.day)}/${twoDigits(date.month)}/${date.year}';
}

/// Sunday-based week start (matches "Minggu Lalu: 20 Des 2026 - 26 Des 2026").
DateTime startOfWeek(DateTime date) {
  final day = DateTime(date.year, date.month, date.day);
  return day.subtract(Duration(days: day.weekday % 7));
}

bool isSameDay(DateTime a, DateTime b) {
  return a.year == b.year && a.month == b.month && a.day == b.day;
}

bool isWithinDays(DateTime value, DateTime start, DateTime end) {
  final day = DateTime(value.year, value.month, value.day);
  final from = DateTime(start.year, start.month, start.day);
  final to = DateTime(end.year, end.month, end.day);
  return !day.isBefore(from) && !day.isAfter(to);
}

String compactDate(DateTime date) {
  return '${date.year}${twoDigits(date.month)}${twoDigits(date.day)}';
}
