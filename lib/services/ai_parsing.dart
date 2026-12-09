import '../models/cal_event.dart';

DateTime nextWeekday(DateTime now, int weekday) {
  for (var i = 0; i < 8; i++) {
    final d = DateTime(now.year, now.month, now.day + i);
    if (d.weekday == weekday) return d;
  }
  return DateTime(now.year, now.month, now.day);
}

DateTime? _parseDate(Object? v) {
  if (v == null) return null;
  final d = DateTime.tryParse(v.toString());
  if (d == null) return null;
  return DateTime(d.year, d.month, d.day);
}

(int, int)? _parseHm(Object? v) {
  if (v == null) return null;
  final m = RegExp(r'^\s*(\d{1,2}):(\d{2})').firstMatch(v.toString());
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  if (h > 23 || min > 59) return null;
  return (h, min);
}

/// Turns the JSON that Gemini returns (from a photo or from chat) into an event.
/// Returns null when the item has no usable date.
CalEvent? eventFromAiJson(Map j, DateTime now, int id) {
  final title = (j['title'] ?? '').toString().trim();
  if (title.isEmpty) return null;

  final category = enumFromName(Category.values, j['category'], Category.general);
  final priority = enumFromName(
    TaskPriority.values,
    j['priority'],
    category == Category.exam ? TaskPriority.high : TaskPriority.normal,
  );
  var repeat = enumFromName(Repeat.values, j['repeat'], Repeat.none);

  var date = _parseDate(j['date']);
  final wdRaw = j['weekday'];
  final wd = wdRaw is num ? wdRaw.toInt() : int.tryParse('$wdRaw');
  if (date == null && wd != null && wd >= 1 && wd <= 7) {
    date = nextWeekday(now, wd);
    if (repeat == Repeat.none) repeat = Repeat.weekly;
  }
  if (date == null) return null;
  if (category == Category.birthday) repeat = Repeat.yearly;

  final defaultStart = switch (category) {
    Category.assignment => (23, 59),
    _ => (9, 0),
  };
  final st = _parseHm(j['start']) ?? defaultStart;
  final en = _parseHm(j['end']);

  final start = DateTime(date.year, date.month, date.day, st.$1, st.$2);
  var end = en == null
      ? start.add(const Duration(hours: 1))
      : DateTime(date.year, date.month, date.day, en.$1, en.$2);
  if (!end.isAfter(start)) end = start.add(const Duration(hours: 1));

  return CalEvent(
    id: id,
    title: title,
    start: start,
    end: end,
    priority: priority,
    category: category,
    repeat: repeat,
    pinned: j['pinned'] == true,
    remindMinutes: CalEvent.defaultReminders(category, priority),
  );
}
