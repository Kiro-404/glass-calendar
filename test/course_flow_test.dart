import 'package:flutter_test/flutter_test.dart';
import 'package:glass_calendar/models/cal_event.dart';
import 'package:glass_calendar/models/flashcard.dart';
import 'package:glass_calendar/models/inbox_item.dart';
import 'package:glass_calendar/models/note.dart';
import 'package:glass_calendar/services/course_summary.dart';
import 'package:glass_calendar/services/focus_store.dart';
import 'package:glass_calendar/services/inbox_ai.dart';
import 'package:glass_calendar/services/syllabus_ai.dart';

CalEvent ev(int id, Category c, DateTime start,
        {int? course, bool done = false}) =>
    CalEvent(
        id: id,
        title: 'e$id',
        start: start,
        end: start.add(const Duration(hours: 1)),
        category: c,
        courseId: course,
        done: done);

void main() {
  final now = DateTime(2026, 12, 2, 10);

  test('CourseSummary counts only the course and computes progress', () {
    final s = CourseSummary.compute(
      courseId: 1,
      now: now,
      events: [
        ev(1, Category.exam, DateTime(2026, 12, 20, 9), course: 1),
        ev(2, Category.assignment, DateTime(2026, 12, 5, 9), course: 1),
        ev(3, Category.assignment, DateTime(2026, 11, 20, 9), course: 1, done: true),
        ev(4, Category.exam, DateTime(2026, 12, 21, 9), course: 2),
        ev(5, Category.lesson, DateTime(2026, 12, 3, 9), course: 1),
      ],
      notes: [
        Note(id: 1, body: 'a', createdAt: now, updatedAt: now, courseId: 1),
        Note(id: 2, body: 'b', createdAt: now, updatedAt: now, eventIds: const [1]),
        Note(id: 3, body: 'c', createdAt: now, updatedAt: now, courseId: 2),
      ],
      cards: [
        Flashcard(id: 1, noteId: 1, q: 'q', a: 'a', due: now, createdAt: now),
        Flashcard(id: 2, noteId: 3, q: 'q', a: 'a', due: now, createdAt: now),
      ],
      focus: [FocusEntry(id: 1, at: now, minutes: 25, eventId: 1)],
    );
    expect(s.upcomingExams.length, 1);
    expect(s.pendingAssignments.length, 1);
    expect(s.lessons.length, 1);
    expect(s.tasksTotal, 3);
    expect(s.tasksDone, 1);
    expect(s.noteCount, 2); // direct + via event link
    expect(s.dueCards, 1);
    expect(s.focusMinutes, 25);
  });

  test('CourseSummary with no data is all zeros', () {
    final s = CourseSummary.compute(
        courseId: 9, now: now, events: [], notes: [], cards: [], focus: []);
    expect(s.progress, 0);
    expect(s.nextExam, isNull);
  });

  test('InboxAi.parse drops unknown types, bad dates and clips', () {
    final r = InboxAi.parse({
      'suggestions': [
        {'type': 'event', 'title': 'Quiz', 'date': '2026-12-10', 'time': '09:30', 'category': 'exam'},
        {'type': 'bogus', 'title': 'x'},
        {'type': 'note', 'title': ''},
        {'type': 'task', 'title': 'Read', 'date': '10/12/2026', 'time': '25:99', 'category': 'zzz'},
        'not a map',
      ]
    });
    expect(r.length, 2);
    expect(r[0].type, SuggestionType.event);
    expect(r[0].time, '09:30');
    expect(r[1].date, isNull);
    expect(r[1].time, isNull);
    expect(r[1].category, isNull);
  });

  test('SyllabusAi.parse tolerates garbage and attaches the course', () {
    var id = 100;
    final r = SyllabusAi.parse({
      'course': {'title': 'Physics 101', 'instructor': 'Dr. X'},
      'items': [
        {'title': 'Midterm', 'start': '2026-12-15T09:00:00', 'category': 'exam'},
        'junk',
        {'nothing': true},
      ],
      'milestones': ['Proposal by week 4', '', 5],
    }, now, () => id++, courseId: 7);
    expect(r.courseTitle, 'Physics 101');
    expect(r.events.every((e) => e.courseId == 7), isTrue);
    expect(r.milestones.first, 'Proposal by week 4');
    final empty = SyllabusAi.parse({}, now, () => id++);
    expect(empty.isEmpty, isTrue);
  });
}
