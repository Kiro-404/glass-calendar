import 'package:timezone/timezone.dart' as tz;
import '../models/cal_event.dart';

/// iCalendar (.ics) import/export. Google Calendar, Apple Calendar and
/// Outlook can all read and write this format.
class Ics {
  /// Filled by the last [parse] call so the UI can warn about lost details.
  static int lastLostRecurrence = 0;
  static int lastUnknownTimeZone = 0;

  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}${_two(d.month)}${_two(d.day)}';
  static String _dt(DateTime d) =>
      '${_date(d)}T${_two(d.hour)}${_two(d.minute)}${_two(d.second)}';
  static String _utc(DateTime d) => '${_dt(d.toUtc())}Z';

  static String _esc(String s) => s
      .replaceAll('\\', '\\\\')
      .replaceAll(';', '\\;')
      .replaceAll(',', '\\,')
      .replaceAll('\r\n', '\\n')
      .replaceAll('\n', '\\n');

  static String _unesc(String s) => s
      .replaceAll('\\n', '\n')
      .replaceAll('\\N', '\n')
      .replaceAll('\\,', ',')
      .replaceAll('\\;', ';')
      .replaceAll('\\\\', '\\');

  static String export(Iterable<CalEvent> events, {DateTime? now}) {
    final stamp = _utc(now ?? DateTime.now());
    final out = <String>[
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//Glass Calendar//EN',
      'CALSCALE:GREGORIAN',
    ];
    for (final e in events) {
      out.add('BEGIN:VEVENT');
      out.add('UID:glasscal-${e.id}@glasscalendar');
      out.add('DTSTAMP:$stamp');
      final dateOnly = e.category == Category.birthday || e.allDay;
      if (dateOnly) {
        out.add('DTSTART;VALUE=DATE:${_date(e.start)}');
        // DTEND is exclusive for dates: the day after the last day.
        final endDay = e.allDay && e.end.isAfter(e.start)
            ? DateTime(e.end.year, e.end.month, e.end.day)
            : DateTime(e.start.year, e.start.month, e.start.day + 1);
        final next = endDay.isAfter(DateTime(e.start.year, e.start.month, e.start.day))
            ? endDay
            : DateTime(e.start.year, e.start.month, e.start.day + 1);
        out.add('DTEND;VALUE=DATE:${_date(next)}');
      } else {
        out.add('DTSTART:${_dt(e.start)}');
        out.add('DTEND:${_dt(e.end)}');
      }
      out.add('SUMMARY:${_esc(e.title)}');
      if (e.note != null && e.note!.trim().isNotEmpty) {
        out.add('DESCRIPTION:${_esc(e.note!)}');
      }
      out.add('PRIORITY:${switch (e.priority) {
        TaskPriority.high => 1,
        TaskPriority.normal => 5,
        TaskPriority.low => 9,
      }}');
      out.add('X-GLASSCAL-CATEGORY:${e.category.name}');
      out.add('X-GLASSCAL-PRIORITY:${e.priority.name}');
      final rr = _rrule(e, dateOnly);
      if (rr != null) out.add('RRULE:$rr');
      out.add('END:VEVENT');
    }
    out.add('END:VCALENDAR');
    return '${out.join('\r\n')}\r\n';
  }

  static List<String> _unfold(String text) {
    final raw = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    final lines = <String>[];
    for (final l in raw) {
      if ((l.startsWith(' ') || l.startsWith('\t')) && lines.isNotEmpty) {
        lines[lines.length - 1] += l.substring(1);
      } else {
        lines.add(l);
      }
    }
    return lines;
  }

  /// (dateTime, isAllDay)
  static (DateTime, bool)? _parseDt(String? v, {String? tzid}) {
    if (v == null) return null;
    final s = v.trim();
    final d = RegExp(r'^(\d{4})(\d{2})(\d{2})$').firstMatch(s);
    if (d != null) {
      return (
        DateTime(int.parse(d[1]!), int.parse(d[2]!), int.parse(d[3]!)),
        true
      );
    }
    final t = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z?)$')
        .firstMatch(s);
    if (t != null) {
      final y = int.parse(t[1]!), mo = int.parse(t[2]!), da = int.parse(t[3]!);
      final h = int.parse(t[4]!), mi = int.parse(t[5]!), se = int.parse(t[6]!);
      if (t[7] == 'Z') return (DateTime.utc(y, mo, da, h, mi, se).toLocal(), false);
      if (tzid != null && tzid.isNotEmpty) {
        try {
          final z = tz.TZDateTime(tz.getLocation(tzid), y, mo, da, h, mi, se);
          return (DateTime.fromMillisecondsSinceEpoch(z.millisecondsSinceEpoch), false);
        } catch (_) {
          lastUnknownTimeZone++; // unknown/Windows zone name: treated as local
        }
      }
      return (DateTime(y, mo, da, h, mi, se), false);
    }
    return null;
  }

  static Category guessCategory(String title) {
    final t = title.toLowerCase();
    if (RegExp(r'exam|quiz|midterm|final|test\b|امتحان|اختبار|كويز').hasMatch(t)) {
      return Category.exam;
    }
    if (RegExp(r'assignment|homework|deadline|due\b|submit|تسليم|واجب|اسايمنت|أسيمنت')
        .hasMatch(t)) {
      return Category.assignment;
    }
    if (RegExp(r"birthday|bday|عيد ميلاد").hasMatch(t)) return Category.birthday;
    if (RegExp(r'class|lecture|lab\b|seminar|محاضرة|سكشن|حصة|معمل').hasMatch(t)) {
      return Category.lesson;
    }
    return Category.general;
  }

  static String? _tzid(String? params) {
    if (params == null) return null;
    final m = RegExp(r'TZID=("?)([^;:"]+)\1', caseSensitive: false).firstMatch(params);
    return m?[2];
  }

  static const _days = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

  /// The RRULE value for [e], or null for a one-off event.
  static String? _rrule(CalEvent e, bool dateOnly) {
    if (e.repeat == Repeat.none) return null;
    final parts = <String>[
      'FREQ=${switch (e.repeat) {
        Repeat.daily => 'DAILY',
        Repeat.weekly => 'WEEKLY',
        Repeat.monthly => 'MONTHLY',
        _ => 'YEARLY',
      }}',
      if (e.interval > 1) 'INTERVAL=${e.interval}',
      if (e.repeat == Repeat.weekly && e.weekdays.isNotEmpty)
        'BYDAY=${(e.weekdays.toList()..sort()).map((d) => _days[d - 1]).join(',')}',
      if (e.until != null)
        // DTSTART is a date or a floating local time, so UNTIL is too.
        'UNTIL=${dateOnly ? _date(e.until!) : '${_date(e.until!)}T235959'}',
    ];
    return parts.join(';');
  }

  /// A recurrence rule translated to the app's model. [lossy] is true when
  /// something in the rule cannot be represented, so the caller can warn
  /// instead of silently dropping information.
  static _Rule _parseRule(String rule) {
    if (rule.isEmpty) return const _Rule();
    final m = <String, String>{
      for (final kv in rule.split(';'))
        if (kv.contains('='))
          kv.substring(0, kv.indexOf('=')).trim().toUpperCase():
              kv.substring(kv.indexOf('=') + 1).trim().toUpperCase(),
    };
    var lossy = false;
    final repeat = switch (m['FREQ']) {
      'DAILY' => Repeat.daily,
      'WEEKLY' => Repeat.weekly,
      'MONTHLY' => Repeat.monthly,
      'YEARLY' => Repeat.yearly,
      _ => Repeat.none, // HOURLY/MINUTELY/SECONDLY or missing
    };
    if (repeat == Repeat.none) return const _Rule(lossy: true);

    final interval = (int.tryParse(m['INTERVAL'] ?? '1') ?? 1).clamp(1, 1000);

    var weekdays = <int>[];
    final byDay = m['BYDAY'];
    if (byDay != null && byDay.isNotEmpty) {
      if (repeat == Repeat.weekly) {
        for (final tok in byDay.split(',')) {
          final i = _days.indexOf(tok.trim());
          if (i >= 0) {
            weekdays.add(i + 1);
          } else {
            lossy = true; // ordinal such as 1MO or -1FR is not a plain weekday
          }
        }
        weekdays = weekdays.toSet().toList()..sort();
      } else {
        lossy = true; // "2nd Tuesday of the month" etc.
      }
    }
    // Details the model has no place for.
    if (m.containsKey('BYSETPOS') ||
        m.containsKey('BYWEEKNO') ||
        m.containsKey('BYYEARDAY') ||
        m.containsKey('BYHOUR') ||
        m.containsKey('BYMINUTE')) {
      lossy = true;
    }
    if (m.containsKey('BYMONTHDAY') && repeat != Repeat.monthly) lossy = true;
    if (m.containsKey('BYMONTH') && repeat != Repeat.yearly) lossy = true;
    return _Rule(
      repeat: repeat,
      interval: interval,
      weekdays: weekdays,
      untilRaw: m['UNTIL'],
      count: int.tryParse(m['COUNT'] ?? ''),
      byMonthDay: m['BYMONTHDAY'],
      byMonth: m['BYMONTH'],
      lossy: lossy,
    );
  }

  /// Reads VEVENTs. TZID and UTC times are converted to local time. All-day
  /// events stay all-day (midnight, never 09:00). Recurrence: DAILY, WEEKLY
  /// (INTERVAL, BYDAY), MONTHLY (same day of month), YEARLY, with UNTIL or
  /// COUNT. What the model cannot hold (ordinal BYDAY such as "2nd Tuesday",
  /// BYSETPOS, EXDATE/RDATE, hourly rules...) is still imported as the closest
  /// rule and counted in [lastLostRecurrence] so the UI can warn.
  static List<CalEvent> parse(
    String text, {
    required int Function() newId,
    DateTime? now,
    int maxEvents = 1000,
  }) {
    lastLostRecurrence = 0;
    lastUnknownTimeZone = 0;
    final nowT = now ?? DateTime.now();
    final out = <CalEvent>[];
    Map<String, String>? cur;

    for (final line in _unfold(text)) {
      final up = line.trim().toUpperCase();
      if (up == 'BEGIN:VEVENT') {
        cur = {};
        continue;
      }
      if (up == 'END:VEVENT') {
        final ev = cur == null ? null : _build(cur, newId, nowT);
        if (ev != null) out.add(ev);
        cur = null;
        if (out.length >= maxEvents) break;
        continue;
      }
      if (cur == null) continue;
      final idx = line.indexOf(':');
      if (idx <= 0) continue;
      final head = line.substring(0, idx);
      final name = head.split(';').first.toUpperCase();
      cur.putIfAbsent(name, () => line.substring(idx + 1));
      final sc = head.indexOf(';');
      if (sc > 0) cur.putIfAbsent('$name;PARAMS', () => head.substring(sc + 1));
    }
    return out;
  }

  static CalEvent? _build(Map<String, String> p, int Function() newId, DateTime now) {
    final title = _unesc(p['SUMMARY'] ?? '').trim();
    if (title.isEmpty) return null;
    final ds = _parseDt(p['DTSTART'], tzid: _tzid(p['DTSTART;PARAMS']));
    if (ds == null) return null;

    var start = ds.$1;
    final allDay = ds.$2;
    final de = _parseDt(p['DTEND'],
        tzid: _tzid(p['DTEND;PARAMS']) ?? _tzid(p['DTSTART;PARAMS']));
    DateTime end;
    if (allDay) {
      // All-day keeps midnight. DTEND (a date) is exclusive.
      end = (de != null && de.$2 && de.$1.isAfter(start))
          ? de.$1
          : DateTime(start.year, start.month, start.day + 1);
    } else {
      end = de == null ? start.add(const Duration(hours: 1)) : de.$1;
      if (!end.isAfter(start)) end = start.add(const Duration(hours: 1));
    }

    final rule = _parseRule((p['RRULE'] ?? '').trim());
    var lossy = rule.lossy;
    var repeat = rule.repeat;
    var weekdays = rule.weekdays;
    DateTime? until;
    if (repeat != Repeat.none) {
      // The rule's own details that must match DTSTART to be represented.
      if (repeat == Repeat.monthly && rule.byMonthDay != null &&
          rule.byMonthDay != '${start.day}') {
        lossy = true;
      }
      if (repeat == Repeat.yearly && rule.byMonth != null &&
          rule.byMonth != '${start.month}') {
        lossy = true;
      }
      // First instance must fall on a BYDAY weekday: move forward if not.
      if (weekdays.isNotEmpty && !weekdays.contains(start.weekday)) {
        var shift = 0;
        while (!weekdays.contains(
            DateTime(start.year, start.month, start.day + shift).weekday)) {
          shift++;
        }
        final dur = end.difference(start);
        start = DateTime(start.year, start.month, start.day + shift,
            start.hour, start.minute, start.second);
        end = start.add(dur);
      }
      if (rule.untilRaw != null) {
        final u = _parseDt(rule.untilRaw);
        if (u != null) until = DateTime(u.$1.year, u.$1.month, u.$1.day);
      }
    }
    // EXDATE / RDATE change which days occur; the model cannot hold them.
    if (p.containsKey('EXDATE') || p.containsKey('RDATE')) lossy = true;
    if (lossy) lastLostRecurrence++;

    var event0 = CalEvent(
      id: 0,
      title: title,
      start: start,
      end: end,
      repeat: repeat,
      interval: rule.interval,
      weekdays: weekdays.length == 1 && weekdays.first == start.weekday
          ? const []
          : weekdays,
      until: until,
    );
    if (repeat != Repeat.none && until == null && rule.count != null) {
      // COUNT is stored as the date of the last occurrence.
      final last = event0.lastDayForCount(rule.count!);
      if (last != null) event0 = event0.copyWith(until: last);
    }
    if (repeat != Repeat.none) {
      final firstDay = DateTime(start.year, start.month, start.day);
      final u = event0.until;
      if (u != null && DateTime(u.year, u.month, u.day).isBefore(firstDay)) {
        event0 = event0.copyWith(clearUntil: true); // nonsense end: ignore it
        lastLostRecurrence++;
      }
    }

    var category = enumFromName(Category.values, p['X-GLASSCAL-CATEGORY'], guessCategory(title));
    if (category == Category.birthday) {
      repeat = Repeat.yearly;
      event0 = event0.copyWith(
          repeat: Repeat.yearly, interval: 1, weekdays: const [], clearUntil: true);
    }

    var priority = enumFromName(
      TaskPriority.values,
      p['X-GLASSCAL-PRIORITY'],
      category == Category.exam ? TaskPriority.high : TaskPriority.normal,
    );
    if (p['X-GLASSCAL-PRIORITY'] == null && p['PRIORITY'] != null) {
      final n = int.tryParse(p['PRIORITY']!.trim()) ?? 0;
      if (n >= 1 && n <= 4) priority = TaskPriority.high;
      if (n >= 6 && n <= 9) priority = TaskPriority.low;
    }

    // Old one-off items would clutter the overdue list: import them as done.
    final isPast = repeat == Repeat.none && end.isBefore(now);
    final needs = category != Category.lesson && category != Category.birthday;
    final done = isPast && needs;

    return CalEvent(
      id: newId(),
      title: title,
      start: start,
      end: end,
      priority: priority,
      category: category,
      repeat: repeat,
      interval: event0.interval,
      weekdays: event0.weekdays,
      until: event0.until,
      done: done,
      allDay: allDay,
      doneAt: done ? end : null,
      note: p['DESCRIPTION'] == null ? null : _unesc(p['DESCRIPTION']!),
      // An all-day event starts at midnight; its reminders are still timed
      // relative to 09:00 so they do not go off in the middle of the night.
      remindMinutes: [
        for (final m in CalEvent.defaultReminders(category, priority))
          allDay ? m - 540 : m,
      ],
    );
  }
}

/// A recurrence rule in the app's terms (see [Ics._parseRule]).
class _Rule {
  final Repeat repeat;
  final int interval;
  final List<int> weekdays;
  final String? untilRaw;
  final int? count;
  final String? byMonthDay;
  final String? byMonth;
  final bool lossy;
  const _Rule({
    this.repeat = Repeat.none,
    this.interval = 1,
    this.weekdays = const [],
    this.untilRaw,
    this.count,
    this.byMonthDay,
    this.byMonth,
    this.lossy = false,
  });
}
