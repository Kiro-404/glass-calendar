import 'package:flutter_test/flutter_test.dart';
import 'package:glass_calendar/models/cal_event.dart';
import 'package:glass_calendar/models/inbox_item.dart';
import 'package:glass_calendar/models/note.dart';
import 'package:glass_calendar/services/course_summary.dart';
import 'package:glass_calendar/services/inbox_ai.dart';
import 'package:glass_calendar/services/syllabus_ai.dart';

CalEvent ev(int id, Category c, DateTime start,
        {int? course, bool done = false, Repeat repeat = Repeat.none}) =>
    CalEvent(
        id: id,
        title: 't$id',
        start: start,
        end: start.add(const Duration(hours: 1)),
        category: c,
        courseId: course,
        done: done,
        repeat: repeat);

void main() {
  final now = DateTime(2026, 12, 2, 12);

  group('CourseSummary', () {
    test('counts only the given course and computes progress', () {
      final s = CourseSummary.compute(
        courseId: 1,
        now: now,
        events: [
          ev(1, Category.exam, DateTime(2026, 12, 20, 9), course: 1),
          ev(2, Category.assignment, DateTime(2026, 12, 5), course: 1, done: true),
          ev(3, Category.assignment, DateTime(2026, 12, 6), course: 1),
          ev(4, Category.exam, DateTime(2026, 12, 21), course: 2),
          ev(5, Category.lesson, DateTime(2026, 12, 3, 10),
              course: 1, repeat: Repeat.weekly),
        ],
        notes: const [],
        cards: const [],
        focus: const [],
      );
      expect(s.upcomingExams.length, 1);
      expect(s.pendingAssignments.map((e) => e.id), [3]);
      expect(s.tasksTotal, 3);
      expect(s.tasksDone, 1);
      expect(s.progress, closeTo(1 / 3, 1e-9));
      expect(s.lessons.length, 1);
    });

    test('past exams are not upcoming; empty course has zero progress', () {
      final s = CourseSummary.compute(
        courseId: 9,
        now: now,
        events: [ev(1, Category.exam, DateTime(2026, 11, 1), course: 9)],
        notes: const [],
        cards: const [],
        focus: const [],
      );
      expect(s.upcomingExams, isEmpty);
      expect(s.nextExam, isNull);
    });

    test('notes link through course id or through the course events', () {
      final n1 = Note(id: 1, body: 'a', createdAt: now, updatedAt: now, courseId: 1);
      final n2 = Note(id: 2, body: 'b', createdAt: now, updatedAt: now, eventIds: [1]);
      final n3 = Note(id: 3, body: 'c', createdAt: now, updatedAt: now, courseId: 2);
      final s = CourseSummary.compute(
        courseId: 1,
        now: now,
        events: [ev(1, Category.exam, DateTime(2026, 12, 20), course: 1)],
        notes: [n1, n2, n3],
        cards: const [],
        focus: const [],
      );
      expect(s.noteCount, 2);
    });
  });

  group('SyllabusAi.parse', () {
    test('skips invalid items, clips text and tags the course', () {
      var id = 100;
      final r = SyllabusAi.parse({
        'course': {'title': 'Physics 101', 'instructor': 'Dr. A'},
        'items': [
          {'title': 'Midterm', 'category': 'exam', 'date': '2026-12-20', 'time': '10:00'},
          {'title': '', 'date': '2026-12-21'},
          {'title': 'No date'},
          'garbage',
        ],
        'milestones': ['Proposal by week 4', '', 5],
      }, now, () => id++, courseId: 7);
      expect(r.courseTitle, 'Physics 101');
      expect(r.events.length, 1);
      expect(r.events.single.courseId, 7);
      expect(r.milestones.first, 'Proposal by week 4');
    });

    test('a non-syllabus answer is empty', () {
      final r = SyllabusAi.parse({'course': {}, 'items': [], 'milestones': []}, now, () => 1);
      expect(r.isEmpty, isTrue);
    });
  });

  group('InboxAi.parse', () {
    test('drops unknown types, bad dates and caps the count', () {
      final out = InboxAi.parse({
        'suggestions': [
          {'type': 'event', 'title': 'Quiz', 'date': '2026-12-10', 'time': '09:30', 'category': 'exam'},
          {'type': 'delete_everything', 'title': 'x'},
          {'type': 'task', 'title': 'Read ch4', 'date': '10/12/2026', 'time': '25:00'},
          {'type': 'note', 'title': ''},
        ],
      });
      expect(out.length, 2);
      expect(out[0].type, SuggestionType.event);
      expect(out[0].date, '2026-12-10');
      expect(out[1].date, isNull);
      expect(out[1].time, isNull);

      final many = InboxAi.parse({
        'suggestions': [for (var i = 0; i < 30; i++) {'type': 'note', 'title': 'n$i'}],
      });
      expect(many.length, 8);
    });
  });
}
