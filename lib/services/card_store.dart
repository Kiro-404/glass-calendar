import 'package:flutter/foundation.dart';
import '../models/flashcard.dart';
import 'db.dart';
import 'note_store.dart';

class CardStore extends ChangeNotifier {
  CardStore._();
  static final CardStore instance = CardStore._();

  final List<Flashcard> _items = [];
  int _nextId = 1;

  List<Flashcard> get all => List.unmodifiable(_items);

  int newId() => _nextId++;

  Future<void> load() async {
    try {
      _nextId = await Db.instance.getInt('cards_next', 1);
      _items
        ..clear()
        ..addAll((await Db.instance.all('cards')).map(Flashcard.fromJson));
      final maxId = _items.fold<int>(0, (m, e) => e.id > m ? e.id : m);
      if (_nextId <= maxId) _nextId = maxId + 1;
    } catch (e) {
      debugPrint('Could not read cards: $e');
    }
    notifyListeners();
  }

  List<Flashcard> forNote(int noteId) =>
      _items.where((c) => c.noteId == noteId).toList();

  /// Cards that belong to notes linked to [eventId].
  List<Flashcard> forEvent(int eventId) {
    final noteIds = NoteStore.instance.forEvent(eventId).map((n) => n.id).toSet();
    return _items.where((c) => noteIds.contains(c.noteId)).toList();
  }

  List<Flashcard> due(DateTime now, {int? eventId}) {
    final base = eventId == null ? _items : forEvent(eventId);
    final l = base.where((c) => c.isDue(now)).toList();
    l.sort((a, b) => a.due.compareTo(b.due));
    return l;
  }

  Future<void> replaceForNote(int noteId, List<Flashcard> cards) async {
    final old = forNote(noteId);
    _items.removeWhere((c) => c.noteId == noteId);
    for (final c in old) {
      await Db.instance.delete('cards', c.id);
    }
    _items.addAll(cards);
    notifyListeners();
    await Db.instance.putMany('cards', {for (final c in cards) c.id: c.toJson()});
    await Db.instance.setInt('cards_next', _nextId);
  }

  Future<void> removeForNote(int noteId) async {
    final old = forNote(noteId);
    if (old.isEmpty) return;
    _items.removeWhere((c) => c.noteId == noteId);
    for (final c in old) {
      await Db.instance.delete('cards', c.id);
    }
    notifyListeners();
  }

  Future<void> record(int id, bool correct) async {
    final i = _items.indexWhere((c) => c.id == id);
    if (i < 0) return;
    final updated = _items[i].answered(correct, DateTime.now());
    _items[i] = updated;
    notifyListeners();
    await Db.instance.put('cards', id, updated.toJson());
  }
}
