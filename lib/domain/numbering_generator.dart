import '../utils/format.dart';

/// Pure invoice number generator supporting ECO POS invoice modes:
/// `Bawaan`, `Tanggal + Urutan`, and `Angka Urut`.
class InvoiceNumberGenerator {
  const InvoiceNumberGenerator._();

  static const List<String> defaultSuffixes = [
    'DPE',
    'KLA',
    'MRA',
    'NBS',
    'RTA',
  ];

  static String generate({
    required String invoiceType,
    required DateTime date,
    required String prefix,
    required Iterable<String> existingInvoices,
    required int defaultSequence,
    String? manual,
  }) {
    final trimmed = manual?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;

    final dayKey = compactDate(date);
    switch (invoiceType) {
      case 'Tanggal + Urutan':
        final dailyPrefix = '$prefix/$dayKey/';
        var maxSeq = 0;
        for (final invoice in existingInvoices) {
          if (!invoice.startsWith(dailyPrefix)) continue;
          final tail = invoice.substring(dailyPrefix.length);
          final parsed = int.tryParse(tail);
          if (parsed != null && parsed > maxSeq) {
            maxSeq = parsed;
          }
        }
        final next = maxSeq + 1;
        return '$dailyPrefix${next.toString().padLeft(4, '0')}';

      case 'Angka Urut':
        final pattern = RegExp('^${RegExp.escape(prefix)}-(\\d+)\$');
        var maxSeq = 0;
        for (final invoice in existingInvoices) {
          final match = pattern.firstMatch(invoice);
          if (match == null) continue;
          final parsed = int.tryParse(match.group(1)!);
          if (parsed != null && parsed > maxSeq) {
            maxSeq = parsed;
          }
        }
        final next = maxSeq + 1;
        return '$prefix-${next.toString().padLeft(6, '0')}';

      case 'Bawaan':
      default:
        final suffix = defaultSuffixes[defaultSequence % defaultSuffixes.length];
        return '$prefix/$dayKey/TXK-$suffix';
    }
  }
}

/// Pure queue number reset scheduler supporting `Harian`, `Mingguan`,
/// `Bulanan`, `Tahunan`, and `Jangan atur ulang`.
class QueueNumberScheduler {
  const QueueNumberScheduler._();

  /// Parses `HH.MM` or `HH:MM` into a validated hour/minute pair.
  static ({int hour, int minute})? parseResetTime(String resetTime) {
    final trimmed = resetTime.trim();
    final parts = trimmed.contains('.') ? trimmed.split('.') : trimmed.split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0].trim());
    final minute = int.tryParse(parts[1].trim());
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return (hour: hour, minute: minute);
  }

  /// Returns the start timestamp of the active queue reset period for [now],
  /// or `null` when automatic resets are disabled.
  static DateTime? currentPeriodStart({
    required DateTime now,
    required String schedule,
    required String resetTime,
  }) {
    final parsed = parseResetTime(resetTime) ?? (hour: 5, minute: 0);
    final hour = parsed.hour;
    final minute = parsed.minute;

    switch (schedule) {
      case 'Harian':
        final todayReset = DateTime(now.year, now.month, now.day, hour, minute);
        if (!now.isBefore(todayReset)) return todayReset;
        return DateTime(now.year, now.month, now.day - 1, hour, minute);

      case 'Mingguan':
        final mondayOffset = now.weekday - DateTime.monday;
        final thisMonday = DateTime(
          now.year,
          now.month,
          now.day - mondayOffset,
          hour,
          minute,
        );
        if (!now.isBefore(thisMonday)) return thisMonday;
        return DateTime(
          thisMonday.year,
          thisMonday.month,
          thisMonday.day - 7,
          hour,
          minute,
        );

      case 'Bulanan':
        final thisMonth = DateTime(now.year, now.month, 1, hour, minute);
        if (!now.isBefore(thisMonth)) return thisMonth;
        return DateTime(now.year, now.month - 1, 1, hour, minute);

      case 'Tahunan':
        final thisYear = DateTime(now.year, 1, 1, hour, minute);
        if (!now.isBefore(thisYear)) return thisYear;
        return DateTime(now.year - 1, 1, 1, hour, minute);

      case 'Jangan atur ulang':
      default:
        return null;
    }
  }

  /// Returns `true` when [lastResetAt] fell strictly before the current
  /// period's reset boundary.
  static bool shouldReset({
    required DateTime now,
    required String schedule,
    required String resetTime,
    required DateTime? lastResetAt,
  }) {
    if (lastResetAt == null) return false;
    final periodStart = currentPeriodStart(
      now: now,
      schedule: schedule,
      resetTime: resetTime,
    );
    if (periodStart == null) return false;
    return lastResetAt.isBefore(periodStart);
  }

  static String formatQueueNumber(int number) {
    return '#${number.toString().padLeft(3, '0')}';
  }
}
