import '../models/cal_event.dart';

/// True when [c] looks like something already in the calendar (same title and
/// same start minute, or the same weekly/yearly slot). Used so that importing
/// the same photo twice does not create duplicates.
bool importIsDuplicate(Iterable<CalEvent> existing, CalEvent c) {
  final t = c.title.trim().toLowerCase();
  for (final e in existing) {
    if (e.title.trim().toLowerCase() != t) continue;
    if (e.repeat != Repeat.none && e.repeat == c.repeat) {
      // Same recurring slot: same rule shape and same time of day, whichever
      // week/month/year the import happened to start in.
      final sameTime =
          e.start.hour == c.start.hour && e.start.minute == c.start.minute;
      final sameRule = e.interval == c.interval &&
          _sameDays(e.weekdays, c.weekdays, e.start.weekday, c.start.weekday);
      final sameDay = switch (e.repeat) {
        Repeat.weekly => true, // weekdays compared in _sameDays
        Repeat.yearly =>
          e.start.month == c.start.month && e.start.day == c.start.day,
        Repeat.monthly => e.start.day == c.start.day,
        _ => true,
      };
      if (sameTime && sameRule && sameDay) return true;
      continue;
    }
    if (e.start.difference(c.start).inMinutes == 0) return true;
  }
  return false;
}

bool _sameDays(List<int> a, List<int> b, int aStart, int bStart) {
  final x = (a.isEmpty ? [aStart] : [...a])..sort();
  final y = (b.isEmpty ? [bStart] : [...b])..sort();
  if (x.length != y.length) return false;
  for (var i = 0; i < x.length; i++) {
    if (x[i] != y[i]) return false;
  }
  return true;
}
