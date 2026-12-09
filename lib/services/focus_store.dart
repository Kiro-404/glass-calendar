import 'package:flutter/foundation.dart';
import 'db.dart';

class FocusEntry {
  final int id;
  final DateTime at;
  final int minutes;
  final int? eventId;
  const FocusEntry({
    required this.id,
    required this.at,
    required this.minutes,
    this.eventId,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'at': at.toIso8601String(),
        'minutes': minutes,
        'eventId': eventId,
      };

  factory FocusEntry.fromJson(Map<String, dynamic> j) => FocusEntry(
        id: (j['id'] as num).toInt(),
        at: DateTime.parse(j['at'] as String),
        minutes: (j['minutes'] as num).toInt(),
        eventId: (j['eventId'] as num?)?.toInt(),
      );
}

/// Log of finished Pomodoro focus sessions.
class FocusStore extends ChangeNotifier {
  FocusStore._();
  static final FocusStore instance = FocusStore._();

  final List<FocusEntry> _items = [];

  List<FocusEntry> get all => List.unmodifiable(_items);

  Future<void> load() async {
    try {
      _items
        ..clear()
        ..addAll((await Db.instance.all('focus')).map(FocusEntry.fromJson));
    } catch (e) {
      debugPrint('Could not read focus log: $e');
    }
    notifyListeners();
  }

  /// Logs a finished focus session. Pass [sessionId] (the active session's
  /// id) to make this idempotent: logging the same session again is a no-op,
  /// so a restart that finishes an already-finished session cannot create a
  /// duplicate row. [at] lets a session that ended while the app was closed
  /// be logged at its real end time. Returns false if it was already logged.
  Future<bool> add(int minutes,
      {int? eventId, int? sessionId, DateTime? at}) async {
    final when = at ?? DateTime.now();
    final id = sessionId ?? when.microsecondsSinceEpoch;
    if (_items.any((e) => e.id == id)) return false;
    final e = FocusEntry(id: id, at: when, minutes: minutes, eventId: eventId);
    _items.add(e);
    notifyListeners();
    await Db.instance.put('focus', e.id, e.toJson());
    return true;
  }

  int minutesSince(DateTime since) => _items
      .where((e) => e.at.isAfter(since))
      .fold<int>(0, (sum, e) => sum + e.minutes);

  int sessionsSince(DateTime since) =>
      _items.where((e) => e.at.isAfter(since)).length;
}
