import 'package:flutter/foundation.dart';
import '../models/cal_event.dart';
import 'db.dart';
import 'notification_service.dart';

class EventStore extends ChangeNotifier {
  EventStore._();
  static final EventStore instance = EventStore._();

  final List<CalEvent> _items = [];
  int _nextId = 1;

  List<CalEvent> get all => List.unmodifiable(_items);

  int newId() => _nextId++;

  /// Replaces the in-memory list without touching the database. For tests.
  @visibleForTesting
  void debugSetItems(List<CalEvent> items) {
    _items
      ..clear()
      ..addAll(items);
  }

  Future<void> load() async {
    try {
      _nextId = await Db.instance.getInt('events_next', 1);
      final rows = await Db.instance.all('events');
      _items
        ..clear()
        ..addAll(rows.map(CalEvent.fromJson));
      final maxId = _items.fold<int>(0, (m, e) => e.id > m ? e.id : m);
      if (_nextId <= maxId) _nextId = maxId + 1;
    } catch (e) {
      debugPrint('Could not read events: $e');
    }
    notifyListeners();
  }

  Future<void> _persistNext() => Db.instance.setInt('events_next', _nextId);

  CalEvent? byId(int id) {
    for (final e in _items) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// Everything happening on [day] (repeating items included), by time of day.
  List<CalEvent> forDay(DateTime day) {
    final list = _items
        .where((e) => e.occursOn(day))
        .map((e) => e.repeat == Repeat.none ? e : e.occurrence(day))
        .toList();
    list.sort((a, b) => (a.start.hour * 60 + a.start.minute)
        .compareTo(b.start.hour * 60 + b.start.minute));
    return list;
  }

  List<CalEvent> findByTitle(String query, {DateTime? on}) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return [];
    var res = _items.where((e) => e.title.toLowerCase().contains(q)).toList();
    if (res.isEmpty) {
      final words = q.split(RegExp(r'\s+'));
      res = _items
          .where((e) => words.every((w) => e.title.toLowerCase().contains(w)))
          .toList();
    }
    if (on != null) res = res.where((e) => e.occursOn(on)).toList();
    return res;
  }

  Future<void> add(CalEvent e) async {
    _items.add(e);
    notifyListeners();
    await Db.instance.put('events', e.id, e.toJson());
    await _persistNext();
    await NotificationService.instance.scheduleEvent(e);
  }

  Future<void> addAll(List<CalEvent> list) async {
    _items.addAll(list);
    notifyListeners();
    await Db.instance.putMany('events', {for (final e in list) e.id: e.toJson()});
    await _persistNext();
    for (final e in list) {
      await NotificationService.instance.scheduleEvent(e);
    }
  }

  Future<void> update(CalEvent e) async {
    final i = _items.indexWhere((x) => x.id == e.id);
    if (i < 0) return;
    _items[i] = e;
    notifyListeners();
    await Db.instance.put('events', e.id, e.toJson());
    await NotificationService.instance.scheduleEvent(e);
  }

  Future<void> remove(int id) async {
    _items.removeWhere((e) => e.id == id);
    notifyListeners();
    await Db.instance.delete('events', id);
    await NotificationService.instance.cancelEvent(id);
  }

  Future<void> removeMany(Iterable<int> ids) async {
    for (final id in ids.toList()) {
      await remove(id);
    }
  }

  /// Marks an item done/undone. A repeating item is marked per occurrence:
  /// pass the [day] of that occurrence (defaults to today).
  Future<void> setDone(int id, bool done, {DateTime? day}) async {
    final e = byId(id);
    if (e == null) return;
    if (e.repeat == Repeat.none) {
      if (e.done == done) return;
      await update(done
          ? e.copyWith(done: true, doneAt: DateTime.now())
          : e.copyWith(done: false, clearDoneAt: true));
      return;
    }
    final key = CalEvent.dayKey(day ?? DateTime.now());
    final set = {...e.doneDates};
    if (set.contains(key) == done) return;
    done ? set.add(key) : set.remove(key);
    final list = set.toList()..sort();
    // Keep the list small: only the most recent year of marks matters.
    final kept = list.length > 400 ? list.sublist(list.length - 400) : list;
    await update(e.copyWith(doneDates: kept));
  }

  Future<void> toggleDone(int id, {DateTime? day}) async {
    final e = byId(id);
    if (e == null) return;
    await setDone(id, !e.isDoneOn(day ?? DateTime.now()), day: day);
  }

  Future<void> setPinned(int id, bool pinned) async {
    final e = byId(id);
    if (e != null) await update(e.copyWith(pinned: pinned));
  }

  Future<void> togglePin(int id) async {
    final e = byId(id);
    if (e != null) await update(e.copyWith(pinned: !e.pinned));
  }

  Future<void> rescheduleAll() async {
    for (final e in List<CalEvent>.from(_items)) {
      await NotificationService.instance.scheduleEvent(e);
    }
  }
}
