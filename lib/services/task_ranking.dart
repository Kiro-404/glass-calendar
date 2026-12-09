import '../models/cal_event.dart';

/// Higher score = more urgent.
/// Priority sets the base weight; the closer the due time, the higher the
/// score. Overdue items keep climbing (capped), far-away items fade.
double urgencyScore(CalEvent e, DateTime now) {
  final weight = switch (e.priority) {
    TaskPriority.high => 3.0,
    TaskPriority.normal => 2.0,
    TaskPriority.low => 1.0,
  };
  final hours = e.start.difference(now).inMinutes / 60.0;
  final clamped = hours < -72.0 ? -72.0 : (hours > 336.0 ? 336.0 : hours);
  return weight * 48.0 - clamped;
}

/// The to-do queue: pinned first, then by urgency. A repeating item shows
/// up as its next not-yet-done occurrence (today or later, within the horizon).
List<CalEvent> rankTasks(Iterable<CalEvent> all, DateTime now) {
  final horizon = now.add(const Duration(days: 30));
  final today = DateTime(now.year, now.month, now.day);
  final list = <CalEvent>[];
  for (final e in all) {
    if (!e.needsCompletion) continue;
    if (e.repeat == Repeat.none) {
      if (!e.done && e.start.isBefore(horizon)) list.add(e);
      continue;
    }
    for (var i = 0; i < 31; i++) {
      final day = DateTime(today.year, today.month, today.day + i);
      if (!e.occursOn(day) || e.isDoneOn(day)) continue;
      final occ = e.occurrence(day);
      final shifted = occ.copyWith(start: occ.startOn(day), end: occ.endOn(day));
      if (shifted.start.isBefore(horizon)) list.add(shifted);
      break;
    }
  }
  list.sort((a, b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    return urgencyScore(b, now).compareTo(urgencyScore(a, now));
  });
  return list;
}
