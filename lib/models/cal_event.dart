import '../services/l10n.dart';

enum TaskPriority { low, normal, high }

enum Category { general, exam, assignment, lesson, birthday }

enum Repeat { none, daily, weekly, monthly, yearly }

T enumFromName<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

extension TaskPriorityX on TaskPriority {
  String get label => switch (this) {
        TaskPriority.low => tr('Low'),
        TaskPriority.normal => tr('Normal'),
        TaskPriority.high => tr('High'),
      };
}

extension RepeatX on Repeat {
  String get label => switch (this) {
        Repeat.none => tr('Never'),
        Repeat.daily => tr('Daily'),
        Repeat.weekly => tr('Weekly'),
        Repeat.monthly => tr('Monthly'),
        Repeat.yearly => tr('Yearly'),
      };
}

extension CategoryX on Category {
  String get label => switch (this) {
        Category.general => tr('Task'),
        Category.exam => tr('Exam'),
        Category.assignment => tr('Assignment'),
        Category.lesson => tr('Class'),
        Category.birthday => tr('Birthday'),
      };
}

class CalEvent {
  final int id;
  final String title;
  final DateTime start;
  final DateTime end;
  final TaskPriority priority;
  final Category category;
  final Repeat repeat;
  final bool pinned;
  final bool done;

  /// A date-only item (no real start time). Start is kept at 09:00 so
  /// reminders still fire; export writes it back as DTSTART;VALUE=DATE.
  final bool allDay;

  /// The course this belongs to (lecture, exam, assignment...). null = none.
  final int? courseId;

  /// Repeat every [interval] days/weeks/months/years (1 = every one).
  final int interval;

  /// For weekly repeats: the weekdays (1 = Monday ... 7 = Sunday) it falls on.
  /// Empty means the weekday of [start].
  final List<int> weekdays;

  /// Last day (inclusive) a repeating item occurs. null = forever.
  /// An iCalendar COUNT is converted to this at import ([lastDayForCount]).
  final DateTime? until;

  /// For repeating items: the days (yyyy-MM-dd) whose occurrence is done.
  /// One-off items use [done] instead.
  final List<String> doneDates;

  /// Set only on copies handed to the UI (not saved): which occurrence this
  /// copy represents, so [done] reflects that day alone.
  final DateTime? occurrenceDay;
  final String? note;
  final List<int> remindMinutes;

  /// When it was marked done (used by the weekly review).
  final DateTime? doneAt;

  const CalEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    this.priority = TaskPriority.normal,
    this.category = Category.general,
    this.repeat = Repeat.none,
    this.pinned = false,
    this.done = false,
    this.allDay = false,
    this.courseId,
    this.interval = 1,
    this.weekdays = const [],
    this.until,
    this.doneDates = const [],
    this.occurrenceDay,
    this.note,
    this.remindMinutes = const [30],
    this.doneAt,
  });

  /// Short text such as "Weekly" or "Weekly x2"; null for one-off items.
  String? get repeatText {
    if (repeat == Repeat.none) return null;
    return interval > 1 ? '${repeat.label} ×$interval' : repeat.label;
  }

  /// Tasks, exams and assignments stay on the to-do queue until completed.
  /// Classes and birthdays are just calendar entries.
  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Done state of the occurrence on [day] (a repeating item is done per day).
  bool isDoneOn(DateTime day) =>
      repeat == Repeat.none ? done : doneDates.contains(dayKey(day));

  /// A UI copy for one occurrence: [done] and [occurrenceDay] are per day.
  CalEvent occurrence(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return copyWith(done: isDoneOn(d), occurrenceDay: d);
  }

  bool get needsCompletion =>
      category != Category.lesson && category != Category.birthday;

  static List<int> defaultReminders(Category c, TaskPriority p) {
    switch (c) {
      case Category.exam:
        return const [1440, 60];
      case Category.assignment:
        return const [720, 60];
      case Category.lesson:
        return const [15];
      case Category.birthday:
        return const [0];
      case Category.general:
        return p == TaskPriority.high ? const [120, 30] : const [30];
    }
  }

  static int _daysBetween(DateTime a, DateTime b) =>
      DateTime.utc(b.year, b.month, b.day)
          .difference(DateTime.utc(a.year, a.month, a.day))
          .inDays;

  static DateTime _mondayOf(DateTime d) =>
      DateTime(d.year, d.month, d.day - (d.weekday - 1));

  /// True when the rule is plain "every week on the start weekday" or
  /// "every year on the start date" with no end, which the OS can repeat
  /// natively. Everything else is scheduled occurrence by occurrence.
  bool get isSimpleRepeat {
    if (until != null || interval != 1) return false;
    if (repeat == Repeat.yearly) return true;
    if (repeat == Repeat.weekly) {
      return weekdays.isEmpty ||
          (weekdays.length == 1 && weekdays.first == start.weekday);
    }
    return false;
  }

  bool occursOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    final s = DateTime(start.year, start.month, start.day);
    if (d.isBefore(s)) return false;
    final u = until;
    if (u != null && d.isAfter(DateTime(u.year, u.month, u.day))) return false;
    final step = interval < 1 ? 1 : interval;
    switch (repeat) {
      case Repeat.none:
        return d == s;
      case Repeat.daily:
        return _daysBetween(s, d) % step == 0;
      case Repeat.weekly:
        final days = weekdays.isEmpty ? [s.weekday] : weekdays;
        if (!days.contains(d.weekday)) return false;
        return (_daysBetween(_mondayOf(s), _mondayOf(d)) ~/ 7) % step == 0;
      case Repeat.monthly:
        final months = (d.year - s.year) * 12 + d.month - s.month;
        // A month without that day (e.g. the 31st) is skipped, as in iCalendar.
        return months % step == 0 && d.day == s.day;
      case Repeat.yearly:
        return (d.year - s.year) % step == 0 &&
            d.month == s.month &&
            d.day == s.day;
    }
  }

  /// The next start time strictly after [now] (null if there is none).
  DateTime? nextStart(DateTime now) {
    if (repeat == Repeat.none) return start.isAfter(now) ? start : null;
    final first = DateTime(now.year, now.month, now.day);
    // Yearly rules with a long interval can be far away; 12 years covers
    // an interval of up to 12 and leap-day births (every 4 years).
    for (var i = 0; i <= 366 * 12; i++) {
      final d = DateTime(first.year, first.month, first.day + i);
      if (!occursOn(d)) continue;
      final c = startOn(d);
      if (c.isAfter(now)) return c;
    }
    return null;
  }

  /// Start times of the next [max] occurrences after [now], looking at most
  /// [horizonDays] ahead. Used to schedule reminders for rules the OS cannot
  /// repeat by itself.
  List<DateTime> upcomingStarts(DateTime now, {int max = 6, int horizonDays = 400}) {
    final out = <DateTime>[];
    final first = DateTime(now.year, now.month, now.day);
    for (var i = 0; i <= horizonDays && out.length < max; i++) {
      final d = DateTime(first.year, first.month, first.day + i);
      if (!occursOn(d)) continue;
      final c = startOn(d);
      if (c.isAfter(now)) out.add(c);
    }
    return out;
  }

  /// The day of the [count]-th occurrence of this rule (ignores [until]).
  /// Lets an iCalendar COUNT be stored as an [until] date. null if the rule
  /// does not produce that many occurrences within ~30 years.
  DateTime? lastDayForCount(int count) {
    if (count <= 0) return null;
    final probe = copyWith(clearUntil: true);
    var n = 0;
    final s = DateTime(start.year, start.month, start.day);
    for (var i = 0; i <= 366 * 30; i++) {
      final d = DateTime(s.year, s.month, s.day + i);
      if (probe.occursOn(d) && ++n == count) return d;
    }
    return null;
  }

  DateTime startOn(DateTime day) =>
      DateTime(day.year, day.month, day.day, start.hour, start.minute);

  DateTime endOn(DateTime day) => startOn(day).add(end.difference(start));

  CalEvent copyWith({
    String? title,
    DateTime? start,
    DateTime? end,
    TaskPriority? priority,
    Category? category,
    Repeat? repeat,
    bool? pinned,
    bool? done,
    bool? allDay,
    int? courseId,
    bool clearCourse = false,
    int? interval,
    List<int>? weekdays,
    DateTime? until,
    bool clearUntil = false,
    List<String>? doneDates,
    DateTime? occurrenceDay,
    List<int>? remindMinutes,
    DateTime? doneAt,
    bool clearDoneAt = false,
  }) =>
      CalEvent(
        id: id,
        title: title ?? this.title,
        start: start ?? this.start,
        end: end ?? this.end,
        priority: priority ?? this.priority,
        category: category ?? this.category,
        repeat: repeat ?? this.repeat,
        pinned: pinned ?? this.pinned,
        done: done ?? this.done,
        allDay: allDay ?? this.allDay,
        courseId: clearCourse ? null : (courseId ?? this.courseId),
        interval: interval ?? this.interval,
        weekdays: weekdays ?? this.weekdays,
        until: clearUntil ? null : (until ?? this.until),
        doneDates: doneDates ?? this.doneDates,
        occurrenceDay: occurrenceDay ?? this.occurrenceDay,
        note: note,
        remindMinutes: remindMinutes ?? this.remindMinutes,
        doneAt: clearDoneAt ? null : (doneAt ?? this.doneAt),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
        'priority': priority.name,
        'category': category.name,
        'repeat': repeat.name,
        'pinned': pinned,
        'done': done,
        'allDay': allDay,
        'courseId': courseId,
        'interval': interval,
        'weekdays': weekdays,
        'until': until?.toIso8601String(),
        'doneDates': doneDates,
        'note': note,
        'remind': remindMinutes,
        'doneAt': doneAt?.toIso8601String(),
      };

  factory CalEvent.fromJson(Map<String, dynamic> j) => CalEvent(
        id: (j['id'] as num).toInt(),
        title: j['title'] as String,
        start: DateTime.parse(j['start'] as String),
        end: DateTime.parse(j['end'] as String),
        priority:
            enumFromName(TaskPriority.values, j['priority'], TaskPriority.normal),
        category: enumFromName(Category.values, j['category'], Category.general),
        repeat: enumFromName(Repeat.values, j['repeat'], Repeat.none),
        pinned: j['pinned'] == true,
        done: j['done'] == true,
        allDay: j['allDay'] == true,
        courseId: (j['courseId'] as num?)?.toInt(),
        interval: ((j['interval'] as num?)?.toInt() ?? 1).clamp(1, 1000),
        weekdays: ((j['weekdays'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .where((e) => e >= 1 && e <= 7)
            .toSet()
            .toList()
          ..sort(),
        until: j['until'] == null ? null : DateTime.tryParse(j['until'] as String),
        doneDates: ((j['doneDates'] as List?) ?? const []).map((e) => '$e').toList(),
        note: j['note'] as String?,
        remindMinutes: ((j['remind'] as List?) ?? const [30])
            .map((e) => (e as num).toInt())
            .toList(),
        doneAt: j['doneAt'] == null ? null : DateTime.tryParse(j['doneAt'] as String),
      );
}
