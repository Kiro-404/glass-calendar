import 'package:flutter_test/flutter_test.dart';
import 'package:glass_calendar/models/cal_event.dart';
import 'package:glass_calendar/services/ai_parsing.dart';
import 'package:glass_calendar/services/ics.dart';
import 'package:glass_calendar/services/occasions.dart';
import 'package:glass_calendar/services/task_ranking.dart';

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
  final now = DateTime(2026, 11, 29, 12, 0);

  group('task ranking', () {
    final exam = ev(1, 'Exam', DateTime(2026, 11, 30, 9),
        p: TaskPriority.high, c: Category.exam);
    final assignment =
        ev(2, 'Assignment', DateTime(2026, 11, 29, 15), c: Category.assignment);

    test('exam tomorrow ranks before an assignment due in 3 hours', () {
      expect(rankTasks([assignment, exam], now).first.id, 1);
    });
    test('an exam three weeks away does not bury something due today', () {
      final far = ev(3, 'Far', DateTime(2026, 12, 20, 9),
          p: TaskPriority.high, c: Category.exam);
      expect(rankTasks([far, assignment], now).first.id, 2);
    });
    test('pinned always first', () {
      final pinned = ev(4, 'Pinned', DateTime(2026, 12, 15, 9),
          p: TaskPriority.low, pinned: true);
      expect(rankTasks([exam, pinned], now).first.id, 4);
    });
    test('done items and classes are not tasks', () {
      expect(rankTasks([ev(5, 'd', now, done: true)], now), isEmpty);
      expect(
          rankTasks([ev(6, 'c', now, c: Category.lesson, r: Repeat.weekly)], now),
          isEmpty);
    });
  });

  group('recurrence', () {
    final weekly = ev(7, 'W', DateTime(2026, 11, 2, 10),
        c: Category.lesson, r: Repeat.weekly);
    test('weekly', () {
      expect(weekly.occursOn(DateTime(2026, 11, 30)), isTrue);
      expect(weekly.occursOn(DateTime(2026, 12, 1)), isFalse);
      expect(weekly.occursOn(DateTime(2026, 10, 26)), isFalse);
      expect(weekly.nextStart(now), DateTime(2026, 11, 30, 10));
    });
    test('yearly', () {
      final b = ev(8, 'B', DateTime(2000, 12, 5, 9),
          c: Category.birthday, r: Repeat.yearly);
      expect(b.occursOn(DateTime(2026, 12, 5)), isTrue);
      expect(b.nextStart(now), DateTime(2026, 12, 5, 9));
    });
  });

  group('occasions', () {
    bool has(DateTime d, String s) =>
        Occasions.forDay(d).any((o) => o.title.contains(s));
    test('fixed and computed dates', () {
      expect(has(DateTime(2026, 5, 1), 'Labour'), isTrue);
      expect(has(DateTime(2026, 4, 12), 'Easter'), isTrue);
      expect(has(DateTime(2026, 4, 13), 'Sham'), isTrue);
    });
  });

  group('AI parsing', () {
    test('exam gets high priority', () {
      final e = eventFromAiJson({
        'title': 'Biology Final',
        'date': '2026-12-10',
        'start': '09:30',
        'category': 'exam',
      }, now, 1)!;
      expect(e.priority, TaskPriority.high);
      expect(e.start, DateTime(2026, 12, 10, 9, 30));
    });
    test('weekday-only rows become weekly classes', () {
      final e = eventFromAiJson({
        'title': 'Math',
        'weekday': 2,
        'start': '08:00',
        'category': 'lesson',
      }, now, 2)!;
      expect(e.repeat, Repeat.weekly);
      expect(e.start, DateTime(2026, 12, 1, 8));
    });
    test('no date is rejected', () {
      expect(eventFromAiJson({'title': 'x'}, now, 3), isNull);
    });
  });

  group('ICS', () {
    test('round trip keeps category and repeat', () {
      final events = [
        ev(1, 'Exam', DateTime(2026, 11, 30, 9),
            p: TaskPriority.high, c: Category.exam),
        ev(2, 'Lab', DateTime(2026, 11, 2, 10), c: Category.lesson, r: Repeat.weekly),
      ];
      var n = 100;
      final back = Ics.parse(Ics.export(events, now: now), newId: () => n++, now: now);
      expect(back.length, 2);
      expect(back.any((e) => e.category == Category.exam), isTrue);
      expect(back.any((e) => e.repeat == Repeat.weekly), isTrue);
    });
    test('Google-style text with folding and escapes', () {
      const text = 'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\n'
          'DTSTART;TZID=Africa/Cairo:20261201T090000\r\n'
          'SUMMARY:Physics midterm\\, hall 3\r\n'
          'DESCRIPTION:Bring a\r\n  calculator\r\n'
          'END:VEVENT\r\nEND:VCALENDAR\r\n';
      var n = 1;
      final e = Ics.parse(text, newId: () => n++, now: now).single;
      expect(e.title, 'Physics midterm, hall 3');
      expect(e.category, Category.exam);
      expect(e.note, 'Bring a calculator');
    });
  });
}
