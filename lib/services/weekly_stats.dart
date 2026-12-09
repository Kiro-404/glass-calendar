import '../models/cal_event.dart';
import 'card_store.dart';
import 'event_store.dart';
import 'focus_store.dart';
import 'gemini_service.dart';
import 'l10n.dart';
import 'note_store.dart';

class WeeklyStats {
  final List<CalEvent> completed;
  final List<CalEvent> overdue;
  final List<CalEvent> upcomingExams;
  final int notesAdded;
  final int focusMinutes;
  final int focusSessions;
  final int cardsDue;

  const WeeklyStats({
    required this.completed,
    required this.overdue,
    required this.upcomingExams,
    required this.notesAdded,
    required this.focusMinutes,
    required this.focusSessions,
    required this.cardsDue,
  });

  static WeeklyStats compute(DateTime now) {
    final weekAgo = now.subtract(const Duration(days: 7));
    final events = EventStore.instance.all;
    final completed = <CalEvent>[
      ...events.where(
          (e) => e.done && e.doneAt != null && e.doneAt!.isAfter(weekAgo)),
      // Repeating items: every occurrence marked done during the last 7 days.
      for (final e in events)
        if (e.repeat != Repeat.none)
          for (final key in e.doneDates)
            if (DateTime.tryParse(key) case final d?)
              if (!d.isBefore(DateTime(weekAgo.year, weekAgo.month, weekAgo.day)) &&
                  !d.isAfter(now))
                e.occurrence(d).copyWith(doneAt: d),
    ];
    final overdue = events
        .where((e) =>
            e.needsCompletion &&
            !e.done &&
            e.repeat == Repeat.none &&
            e.start.isBefore(now))
        .toList();
    final exams = <CalEvent>[];
    for (final e in events) {
      if (e.category != Category.exam || e.done) continue;
      final next = e.nextStart(now);
      if (next != null && next.difference(now).inDays < 7) exams.add(e);
    }
    exams.sort((a, b) => (a.nextStart(now) ?? a.start)
        .compareTo(b.nextStart(now) ?? b.start));
    return WeeklyStats(
      completed: completed,
      overdue: overdue,
      upcomingExams: exams,
      notesAdded:
          NoteStore.instance.all.where((n) => n.createdAt.isAfter(weekAgo)).length,
      focusMinutes: FocusStore.instance.minutesSince(weekAgo),
      focusSessions: FocusStore.instance.sessionsSince(weekAgo),
      cardsDue: CardStore.instance.due(now).length,
    );
  }

  Map<String, dynamic> toJson() => {
        'completed': completed.map((e) => e.title).take(15).toList(),
        'overdue': overdue.map((e) => e.title).take(10).toList(),
        'exams_next_7_days': upcomingExams.map((e) => e.title).toList(),
        'notes_added': notesAdded,
        'focus_minutes': focusMinutes,
        'focus_sessions': focusSessions,
        'flashcards_due': cardsDue,
      };
}

class WeeklyAi {
  /// A short, friendly written summary of the week.
  static Future<String> insight(WeeklyStats s) async {
    final lang = L10n.isAr ? 'Arabic (simple, friendly Egyptian dialect)' : 'English';
    final prompt = '''
You are a supportive study coach inside a planner app. Here are the user's stats for the last 7 days as JSON:
${s.toJson()}

Write 3 short sentences in $lang: one about what went well, one about what needs attention (overdue items or upcoming exams), and one concrete suggestion for tomorrow. No lists, no markdown.
''';
    final res = await GeminiService.instance.generate({
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': prompt}
          ]
        }
      ],
      'generationConfig': {'temperature': 0.6},
    });
    return GeminiService.instance.textOf(res).trim();
  }
}
