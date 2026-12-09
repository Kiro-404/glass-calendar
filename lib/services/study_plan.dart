import 'dart:async';
import '../models/cal_event.dart';
import 'card_store.dart';
import 'event_store.dart';
import 'l10n.dart';
import 'note_store.dart';
import 'notification_service.dart';

class StudySession {
  final DateTime when;
  final CalEvent event;
  final int notes;
  final int cards;
  const StudySession(this.when, this.event, this.notes, this.cards);
}

/// Spreads review sessions over the days before an exam (7, 3 and 1 days
/// before, 18:00) for every event that has notes, and nudges you with a
/// notification at those times.
class StudyPlan {
  StudyPlan._();
  static final StudyPlan instance = StudyPlan._();

  bool _attached = false;
  bool _queued = false;

  void attach() {
    if (_attached) return;
    _attached = true;
    EventStore.instance.addListener(_changed);
    NoteStore.instance.addListener(_changed);
    CardStore.instance.addListener(_changed);
  }

  void _changed() {
    if (_queued) return;
    _queued = true;
    Timer(const Duration(seconds: 2), () async {
      _queued = false;
      await reschedule();
    });
  }

  static List<StudySession> sessionsFor(CalEvent e, DateTime now) {
    if (e.done) return const [];
    final notes = NoteStore.instance.forEvent(e.id);
    if (notes.isEmpty) return const [];
    final next = e.nextStart(now);
    if (next == null) return const [];
    final offsets = e.category == Category.exam ? const [7, 3, 1] : const [1];
    final cards = CardStore.instance.forEvent(e.id).length;
    final out = <StudySession>[];
    for (final d in offsets) {
      final when = DateTime(next.year, next.month, next.day - d, 18);
      if (when.isAfter(now) && when.isBefore(next)) {
        out.add(StudySession(when, e, notes.length, cards));
      }
    }
    return out;
  }

  static List<StudySession> upcoming(DateTime now) {
    final out = <StudySession>[];
    for (final e in EventStore.instance.all) {
      out.addAll(sessionsFor(e, now));
    }
    out.sort((a, b) => a.when.compareTo(b.when));
    return out;
  }

  static String bodyFor(StudySession s) {
    if (L10n.isAr) {
      return '${s.notes} ملاحظة${s.cards > 0 ? ' · ${s.cards} بطاقة' : ''}';
    }
    return '${s.notes} note${s.notes == 1 ? '' : 's'}'
        '${s.cards > 0 ? ' · ${s.cards} flashcards' : ''}';
  }

  Future<void> reschedule() async {
    final now = DateTime.now();
    final svc = NotificationService.instance;
    for (final e in EventStore.instance.all) {
      await svc.cancelStudy(e.id);
      final sessions = sessionsFor(e, now);
      for (var i = 0; i < sessions.length && i < 5; i++) {
        await svc.scheduleStudy(
          e.id,
          i,
          '${tr('Study session')}: ${e.title}',
          bodyFor(sessions[i]),
          sessions[i].when,
        );
      }
    }
  }
}
