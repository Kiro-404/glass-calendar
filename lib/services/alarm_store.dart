import 'package:flutter/foundation.dart';
import '../models/alarm_item.dart';
import 'db.dart';
import 'notification_service.dart';

class AlarmStore extends ChangeNotifier {
  AlarmStore._();
  static final AlarmStore instance = AlarmStore._();

  final List<AlarmItem> _items = [];
  int _nextId = 1;

  List<AlarmItem> get all {
    final l = List<AlarmItem>.from(_items);
    l.sort((a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute));
    return l;
  }

  int newId() => _nextId++;

  Future<void> load() async {
    try {
      _nextId = await Db.instance.getInt('alarms_next', 1);
      final now = DateTime.now();
      _items.clear();
      for (final j in await Db.instance.all('alarms')) {
        var a = AlarmItem.fromJson(j);
        // A one-time alarm whose moment has passed is switched off.
        if (a.days.isEmpty &&
            a.enabled &&
            a.fireAt != null &&
            a.fireAt!.isBefore(now)) {
          a = a.copyWith(enabled: false);
          await Db.instance.put('alarms', a.id, a.toJson());
        }
        _items.add(a);
      }
      final maxId = _items.fold<int>(0, (m, e) => e.id > m ? e.id : m);
      if (_nextId <= maxId) _nextId = maxId + 1;
    } catch (e) {
      debugPrint('Could not read alarms: $e');
    }
    notifyListeners();
  }

  AlarmItem _arm(AlarmItem a) => (a.enabled && a.days.isEmpty)
      ? a.copyWith(fireAt: a.nextOnce(DateTime.now()))
      : a;

  /// Saves the alarm and schedules it. Returns false when it was saved but
  /// the system would not schedule it (e.g. notifications are blocked).
  /// Never hangs on the notification plugin: it gets 8 seconds.
  Future<bool> upsert(AlarmItem a) async {
    final armed = _arm(a);
    final i = _items.indexWhere((x) => x.id == armed.id);
    if (i < 0) {
      _items.add(armed);
    } else {
      _items[i] = armed;
    }
    notifyListeners();
    await Db.instance.put('alarms', armed.id, armed.toJson());
    await Db.instance.setInt('alarms_next', _nextId);
    try {
      return await NotificationService.instance
          .scheduleAlarm(armed)
          .timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('Could not schedule alarm ${armed.id}: $e');
      return false;
    }
  }

  Future<void> setEnabled(int id, bool value) async {
    final i = _items.indexWhere((x) => x.id == id);
    if (i < 0) return;
    await upsert(_items[i].copyWith(enabled: value));
  }

  Future<void> remove(int id) async {
    _items.removeWhere((x) => x.id == id);
    notifyListeners();
    await Db.instance.delete('alarms', id);
    try {
      await NotificationService.instance
          .cancelAlarm(id)
          .timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('Could not cancel alarm $id: $e');
    }
  }

  Future<void> rescheduleAll() async {
    for (final a in List<AlarmItem>.from(_items)) {
      try {
        await NotificationService.instance.scheduleAlarm(a);
      } catch (e) {
        debugPrint('Could not reschedule alarm ${a.id}: $e');
      }
    }
  }
}
