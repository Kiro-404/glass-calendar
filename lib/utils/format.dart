import '../services/l10n.dart';

String spanLabel(int minutes) {
  final m = minutes.abs();
  final ar = L10n.isAr;
  if (m < 60) return ar ? '$m دقيقة' : '$m min';
  if (m < 1440) {
    final h = m ~/ 60;
    final r = m % 60;
    if (ar) return r == 0 ? '$h ساعة' : '$h س $r د';
    return r == 0 ? '${h}h' : '${h}h ${r}m';
  }
  final d = m ~/ 1440;
  final h = (m % 1440) ~/ 60;
  if (ar) return h == 0 ? '$d يوم' : '$d ي $h س';
  return h == 0 ? '${d}d' : '${d}d ${h}h';
}

String dueLabel(DateTime when, DateTime now) {
  final diff = when.difference(now);
  if (diff.isNegative) {
    return L10n.isAr
        ? 'متأخر ${spanLabel(diff.inMinutes)}'
        : 'Overdue ${spanLabel(diff.inMinutes)}';
  }
  if (diff.inMinutes < 1) return tr('Now');
  return L10n.isAr
      ? 'بعد ${spanLabel(diff.inMinutes)}'
      : 'in ${spanLabel(diff.inMinutes)}';
}

String weekdayShort(int d) =>
    tr(const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d - 1]);

String daysSummary(List<int> days) {
  if (days.isEmpty) return tr('Once');
  final s = days.toSet();
  if (s.length == 7) return tr('Every day');
  if (s.length == 5 && s.containsAll([1, 2, 3, 4, 5])) return tr('Weekdays');
  if (s.length == 2 && s.containsAll([6, 7])) return tr('Weekends');
  final sorted = s.toList()..sort();
  return sorted.map(weekdayShort).join(L10n.isAr ? '، ' : ', ');
}

String two(int n) => n.toString().padLeft(2, '0');

/// A high-precision clock: `MM:SS.mmmuuu` (or `H:MM:SS.mmmuuu` when
/// [hours] is true and the duration is at least an hour) — minutes,
/// seconds, milliseconds and microseconds.
///
/// Microsecond precision (what a [Duration] can hold). For the femtosecond
/// display see [femtoPartsFromDuration] / [femtoPartsFromTicks].
String preciseClock(Duration d, {bool hours = false}) {
  final neg = d.isNegative;
  final abs = neg ? -d : d;
  final totalMicros = abs.inMicroseconds;
  final subSecond = totalMicros % 1000000;
  final totalSec = totalMicros ~/ 1000000;
  final ms = subSecond ~/ 1000;
  final us = subSecond % 1000;
  final h = totalSec ~/ 3600;
  final m = (totalSec % 3600) ~/ 60;
  final s = totalSec % 60;
  final core = (hours && h > 0) ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  return '${neg ? '-' : ''}$core.${ms.toString().padLeft(3, '0')}${us.toString().padLeft(3, '0')}';
}

/// Countdown text such as 24:59 (or 1:05:00 with [hours]). Rounds the time
/// left UP to whole seconds, so it shows 00:01 until the very end and the
/// display only needs to change once per second.
String secondsClock(Duration d, {bool hours = false}) {
  final totalSec = d.isNegative ? 0 : (d.inMilliseconds + 999) ~/ 1000;
  final h = totalSec ~/ 3600;
  final m = (totalSec % 3600) ~/ 60;
  final s = totalSec % 60;
  return (hours && h > 0) ? '$h:${two(m)}:${two(s)}' : '${two(totalSec ~/ 60)}:${two(s)}';
}

// ---------------------------------------------------------------------------
// Femtosecond clocks
// ---------------------------------------------------------------------------

/// 1 second = 10^15 femtoseconds, so the fraction is always 15 digits.
const int femtosPerSecond = 1000000000000000;

/// "MM:SS" (or "H:MM:SS" once [hours] is true and a full hour has passed).
String clockMain(int totalSeconds, {bool hours = false}) {
  final t = totalSeconds < 0 ? 0 : totalSeconds;
  final h = t ~/ 3600;
  final m = (t % 3600) ~/ 60;
  final s = t % 60;
  return (hours && h > 0) ? '$h:${two(m)}:${two(s)}' : '${two(t ~/ 60)}:${two(s)}';
}

/// The 15 femtosecond digits of the fraction of a second.
String femtoDigits(int femtos) =>
    (femtos < 0 ? 0 : femtos).toString().padLeft(15, '0');

/// A clock face split in two so the UI can draw the fraction smaller.
class ClockParts {
  /// Whole seconds part, e.g. `04:59`.
  final String main;

  /// Fraction of a second as exactly 15 femtosecond digits.
  final String fraction;
  const ClockParts(this.main, this.fraction);

  @override
  String toString() => '$main.$fraction';
}

/// Splits a [Duration] (microsecond resolution) into [ClockParts].
/// The 9 digits below the microsecond are always zero: a [Duration] cannot
/// hold anything finer.
ClockParts femtoPartsFromDuration(Duration d, {bool hours = false}) {
  final micros = d.isNegative ? 0 : d.inMicroseconds;
  return ClockParts(
    clockMain(micros ~/ 1000000, hours: hours),
    femtoDigits((micros % 1000000) * 1000000000),
  );
}

/// Splits raw [Stopwatch] ticks into [ClockParts]. [frequency] is
/// `Stopwatch.frequency` (ticks per second; 10^9 on Android, i.e. one
/// nanosecond per tick), so this is the finest real reading the phone's
/// clock gives. Digits below one tick are zero.
ClockParts femtoPartsFromTicks(int ticks, int frequency, {bool hours = false}) {
  final f = frequency <= 0 ? 1000000 : frequency;
  final t = ticks < 0 ? 0 : ticks;
  final secs = t ~/ f;
  final rem = t % f;
  // rem < f <= 10^9, so rem * 10^9 stays inside a 64-bit int.
  final nanos = (rem * 1000000000) ~/ f;
  return ClockParts(
    clockMain(secs, hours: hours),
    femtoDigits(nanos * 1000000),
  );
}
