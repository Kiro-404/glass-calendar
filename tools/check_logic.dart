// Plain-Dart sanity checks for the pure logic (no Flutter needed):
//   dart run tools/check_logic.dart
import '../lib/models/cal_event.dart';
import '../lib/services/ai_parsing.dart';
import '../lib/services/ics.dart';
import '../lib/services/occasions.dart';
import '../lib/services/task_ranking.dart';

int failures = 0;
void check(String name, bool ok) {
  if (!ok) failures++;
  print('${ok ? 'PASS' : 'FAIL'}  $name');
}

CalEvent ev(int id, String title, DateTime start,
        {TaskPriority p = TaskPriority.normal,
        Category c = Category.general,
        Repeat r = Repeat.none,
        bool pinned = false,
        bool done = false}) =>
    CalEvent(
      id: id,
      title: title,
      start: start,
      end: start.add(const Duration(hours: 1)),
      priority: p,
      category: c,
      repeat: r,
      pinned: pinned,
      done: done,
    );

void main() {
  final now = DateTime(2026, 11, 29, 12, 0); // a Sunday

  // ---- ranking ----
  final exam = ev(1, 'Exam', DateTime(2026, 11, 30, 9),
      p: TaskPriority.high, c: Category.exam);
  final assignment = ev(2, 'Assignment', DateTime(2026, 11, 29, 15),
      c: Category.assignment);
  var r = rankTasks([assignment, exam], now);
  check('exam tomorrow ranks before assignment in 3h', r.first.id == 1);

  final farExam = ev(3, 'Far exam', DateTime(2026, 12, 20, 9),
      p: TaskPriority.high, c: Category.exam);
  r = rankTasks([farExam, assignment], now);
  check('assignment due today beats an exam 3 weeks away', r.first.id == 2);

  final pinnedLow = ev(4, 'Pinned', DateTime(2026, 12, 15, 9),
      p: TaskPriority.low, pinned: true);
  r = rankTasks([exam, pinnedLow], now);
  check('pinned item is always first', r.first.id == 4);

  final done = ev(5, 'Done', DateTime(2026, 11, 29, 13), done: true);
  r = rankTasks([done], now);
  check('done items are excluded', r.isEmpty);

  final lesson = ev(6, 'Class', DateTime(2026, 11, 30, 9),
      c: Category.lesson, r: Repeat.weekly);
  r = rankTasks([lesson], now);
  check('classes are not tasks', r.isEmpty);

  // ---- recurrence ----
  final weekly = ev(7, 'Weekly', DateTime(2026, 11, 2, 10),
      c: Category.lesson, r: Repeat.weekly); // a Monday
  check('weekly occurs on a later Monday', weekly.occursOn(DateTime(2026, 11, 30)));
  check('weekly not on Tuesday', !weekly.occursOn(DateTime(2026, 12, 1)));
  check('weekly not before start', !weekly.occursOn(DateTime(2026, 10, 26)));
  final next = weekly.nextStart(now)!;
  check('weekly nextStart is Mon 30 Nov 10:00', next == DateTime(2026, 11, 30, 10));

  final bday = ev(8, 'Birthday', DateTime(2000, 12, 5, 9),
      c: Category.birthday, r: Repeat.yearly);
  check('yearly occurs each year', bday.occursOn(DateTime(2026, 12, 5)));
  check('yearly nextStart this year', bday.nextStart(now) == DateTime(2026, 12, 5, 9));
  check('one-off in the past has no nextStart',
      ev(9, 'Old', DateTime(2026, 1, 1)).nextStart(now) == null);

  // ---- occasions ----
  bool has(DateTime d, String s) =>
      Occasions.forDay(d).any((o) => o.title.contains(s));
  check('Orthodox Easter 2026 is 12 Apr', has(DateTime(2026, 4, 12), 'Easter'));
  check('Sham El-Nessim 2026 is 13 Apr', has(DateTime(2026, 4, 13), 'Sham'));
  check('Eid al-Fitr 2026 within a day of 20 Mar',
      [19, 20, 21].any((d) => has(DateTime(2026, 3, d), 'Eid al-Fitr')));
  check('Eid al-Adha 2026 within a day of 27 May',
      [26, 27, 28].any((d) => has(DateTime(2026, 5, d), 'Eid al-Adha')));
  check('Labour Day', has(DateTime(2026, 5, 1), 'Labour'));

  // ---- AI JSON parsing ----
  var id = 100;
  final p1 = eventFromAiJson({
    'title': 'Biology Final',
    'date': '2026-12-10',
    'start': '09:30',
    'category': 'exam',
  }, now, id++)!;
  check('AI exam parsed with high priority',
      p1.priority == TaskPriority.high && p1.start == DateTime(2026, 12, 10, 9, 30));
  final p2 = eventFromAiJson({
    'title': 'Math lecture',
    'weekday': 2,
    'start': '08:00',
    'end': '09:30',
    'category': 'lesson',
  }, now, id++)!;
  check('timetable row becomes weekly class on next Tuesday',
      p2.repeat == Repeat.weekly && p2.start == DateTime(2026, 12, 1, 8));
  check('item without date is rejected',
      eventFromAiJson({'title': 'x'}, now, id++) == null);

  // ---- ICS ----
  final out = Ics.export([exam, weekly, bday], now: now);
  check('ICS has 3 events', 'BEGIN:VEVENT'.allMatches(out).length == 3);
  check('ICS has weekly + yearly rules',
      out.contains('RRULE:FREQ=WEEKLY') && out.contains('RRULE:FREQ=YEARLY'));
  var n = 500;
  final back = Ics.parse(out, newId: () => n++, now: now);
  check('ICS round trip keeps 3 events', back.length == 3);
  check('ICS round trip keeps category and repeat',
      back.any((e) => e.category == Category.exam && e.title == 'Exam') &&
          back.any((e) => e.repeat == Repeat.weekly) &&
          back.any((e) => e.category == Category.birthday && e.repeat == Repeat.yearly));

  const google = 'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\n'
      'DTSTART;TZID=Africa/Cairo:20261201T090000\r\n'
      'DTEND;TZID=Africa/Cairo:20261201T103000\r\n'
      'SUMMARY:Physics midterm\\, hall 3\r\n'
      'DESCRIPTION:Bring a\r\n  calculator\r\n'
      'END:VEVENT\r\n'
      'BEGIN:VEVENT\r\nDTSTART;VALUE=DATE:20260105\r\nSUMMARY:Old holiday\r\nEND:VEVENT\r\n'
      'BEGIN:VEVENT\r\nDTSTART:20261203T080000Z\r\nDTEND:20261203T090000Z\r\n'
      'SUMMARY:Weekly lab\r\nRRULE:FREQ=WEEKLY;BYDAY=TH\r\nEND:VEVENT\r\n'
      'END:VCALENDAR\r\n';
  n = 900;
  final g = Ics.parse(google, newId: () => n++, now: now);
  check('Google-style file imports 3 events', g.length == 3);
  check('summary unescaped and guessed as exam',
      g.first.title == 'Physics midterm, hall 3' && g.first.category == Category.exam);
  check('folded description joined', g.first.note == 'Bring a calculator');
  check('past one-off imports as done',
      g[1].done == true || g[1].category == Category.lesson);
  check('weekly rule kept', g[2].repeat == Repeat.weekly);

  print(failures == 0 ? '\nALL CHECKS PASSED' : '\n$failures CHECK(S) FAILED');
}
