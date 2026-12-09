import '../models/cal_event.dart';
import '../models/flashcard.dart';
import '../models/note.dart';
import 'focus_store.dart';

/// Everything the course page and semester view show about one course,
/// computed from real data. Pure: pass in the lists, get numbers back.
class CourseSummary {
  /// Class sessions (lectures, labs).
  final List<CalEvent> lessons;
  final List<CalEvent> upcomingExams;
  final List<CalEvent> pendingAssignments;
  final int tasksDone;
  final int tasksTotal;
  final int noteCount;
  final int dueCards;
  final int focusMinutes;

  const CourseSummary({
    required this.lessons,
    required this.upcomingExams,
    required this.pendingAssignments,
    required this.tasksDone,
    required this.tasksTotal,
    required this.noteCount,
    required this.dueCards,
    required this.focusMinutes,
  });

  /// Completed share of the course's tasks (exams and assignments that are
  /// one-off). 0 when it has none.
  double get progress => tasksTotal == 0 ? 0 : tasksDone / tasksTotal;

  CalEvent? get nextExam => upcomingExams.isEmpty ? null : upcomingExams.first;

  static CourseSummary compute({
    required int courseId,
    required DateTime now,
    required Iterable<CalEvent> events,
    required Iterable<Note> notes,
    required Iterable<Flashcard> cards,
    required Iterable<FocusEntry> focus,
  }) {
    final mine = events.where((e) => e.courseId == courseId).toList();
    final lessons = mine.where((e) => e.category == Category.lesson).toList()
      ..sort((a, b) => a.start.compareTo(b.start));

    final exams = <CalEvent>[];
    final pending = <CalEvent>[];
    var done = 0, total = 0;
    for (final e in mine) {
      if (e.category == Category.exam) {
        final next = e.nextStart(now.subtract(const Duration(hours: 2)));
        if (next != null) exams.add(e.copyWith(start: next, end: next.add(e.end.difference(e.start))));
      }
      if (e.needsCompletion && e.repeat == Repeat.none) {
        total++;
        if (e.done) done++;
        if (!e.done && e.category == Category.assignment) pending.add(e);
      }
    }
    exams.sort((a, b) => a.start.compareTo(b.start));
    pending.sort((a, b) => a.start.compareTo(b.start));

    final myNotes = notes.where((n) => n.courseId == courseId).toList();
    final noteIds = myNotes.map((n) => n.id).toSet();
    final eventIds = mine.map((e) => e.id).toSet();
    // Notes also count when they are only linked through one of the
    // course's events.
    final viaEvents = notes.where(
        (n) => n.courseId == null && n.eventIds.any(eventIds.contains));
    final allNoteIds = {...noteIds, ...viaEvents.map((n) => n.id)};

    final dueCards =
        cards.where((c) => allNoteIds.contains(c.noteId) && c.isDue(now)).length;
    final minutes = focus
        .where((f) => f.eventId != null && eventIds.contains(f.eventId))
        .fold<int>(0, (s, f) => s + f.minutes);

    return CourseSummary(
      lessons: lessons,
      upcomingExams: exams,
      pendingAssignments: pending,
      tasksDone: done,
      tasksTotal: total,
      noteCount: allNoteIds.length,
      dueCards: dueCards,
      focusMinutes: minutes,
    );
  }
}
