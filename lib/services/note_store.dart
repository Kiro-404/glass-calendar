import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/cal_event.dart';
import '../models/note.dart';
import 'card_store.dart';
import 'db.dart';
import 'event_store.dart';
import 'note_ai.dart';
import 'notification_service.dart';
import 'settings_store.dart';

class NoteStore extends ChangeNotifier {
  NoteStore._();
  static final NoteStore instance = NoteStore._();

  final List<Note> _items = [];
  final Set<int> _analyzing = {};
  int _nextId = 1;
  bool _attached = false;
  bool _reschedQueued = false;

  List<Note> get all {
    final l = List<Note>.from(_items);
    l.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return l;
  }

  bool isAnalyzing(int id) => _analyzing.contains(id);

  int newId() => _nextId++;

  Note? byId(int id) {
    for (final n in _items) {
      if (n.id == id) return n;
    }
    return null;
  }

  Future<void> load() async {
    try {
      _nextId = await Db.instance.getInt('notes_next', 1);
      _items
        ..clear()
        ..addAll((await Db.instance.all('notes')).map(Note.fromJson));
      final maxId = _items.fold<int>(0, (m, e) => e.id > m ? e.id : m);
      if (_nextId <= maxId) _nextId = maxId + 1;
    } catch (e) {
      debugPrint('Could not read notes: $e');
    }
    if (!_attached) {
      _attached = true;
      // Event times can change; keep the note reminders in step.
      EventStore.instance.addListener(_onEventsChanged);
    }
    notifyListeners();
  }

  void _onEventsChanged() {
    if (_reschedQueued) return;
    _reschedQueued = true;
    scheduleMicrotask(() async {
      _reschedQueued = false;
      await rescheduleAll();
    });
  }

  Future<void> upsert(Note n) async {
    final i = _items.indexWhere((x) => x.id == n.id);
    if (i < 0) {
      _items.add(n);
    } else {
      _items[i] = n;
    }
    notifyListeners();
    await Db.instance.put('notes', n.id, n.toJson());
    await Db.instance.setInt('notes_next', _nextId);
    await _schedule(n);
  }

  Future<void> remove(int id) async {
    _items.removeWhere((n) => n.id == id);
    notifyListeners();
    await Db.instance.delete('notes', id);
    await NotificationService.instance.cancelNote(id);
    await CardStore.instance.removeForNote(id);
  }

  /// Notes linked to [eventId], important ones first.
  List<Note> forEvent(int eventId) {
    final l = _items.where((n) => n.eventIds.contains(eventId)).toList();
    l.sort((a, b) {
      if (a.important != b.important) return a.important ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return l;
  }

  List<Note> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return all;
    final words = q.split(RegExp(r'\s+'));
    return all.where((n) {
      final hay = '${n.title} ${n.body} ${n.summary ?? ''}'.toLowerCase();
      return words.every(hay.contains);
    }).toList();
  }

  Future<void> _schedule(Note n) async {
    final events = n.eventIds
        .map(EventStore.instance.byId)
        .whereType<CalEvent>()
        .toList();
    await NotificationService.instance.scheduleNoteReminders(n, events);
  }

  Future<void> rescheduleAll() async {
    for (final n in List<Note>.from(_items)) {
      await _schedule(n);
    }
  }

  /// Runs the AI over a note: summary, importance and event links.
  /// Silent when AI is not set up or the request fails (offline etc.).
  Future<void> analyze(int id) async {
    final n = byId(id);
    if (n == null || !SettingsStore.instance.hasAi) return;
    if (_analyzing.contains(id)) return;
    _analyzing.add(id);
    notifyListeners();
    try {
      final res = await NoteAi.analyze(n);
      final cur = byId(id);
      if (cur == null || cur.updatedAt != n.updatedAt) return;
      var links = cur.eventIds;
      if (!cur.lockLinks) {
        links = {...cur.eventIds, ...res.eventIds}.take(5).toList();
      }
      await upsert(cur.copyWith(
        summary: res.summary,
        keyPoints: res.keyPoints,
        important: cur.important || res.important,
        eventIds: links,
      ));
    } catch (e) {
      debugPrint('Note analysis failed: $e');
    } finally {
      _analyzing.remove(id);
      notifyListeners();
    }
  }

  /// Offline earlier? Analyse notes that still have no summary (max 3 per call).
  Future<void> retryPending() async {
    if (!SettingsStore.instance.hasAi) return;
    final pending = _items
        .where((n) => !n.hasSummary && n.body.trim().length >= 20)
        .take(3)
        .map((n) => n.id)
        .toList();
    for (final id in pending) {
      await analyze(id);
    }
  }
}
