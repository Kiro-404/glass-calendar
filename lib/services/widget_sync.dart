import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import '../models/cal_event.dart';
import 'event_store.dart';
import 'l10n.dart';
import 'note_store.dart';
import 'task_ranking.dart';

/// Keeps the Android home-screen widget in step with the task queue.
class WidgetSync {
  WidgetSync._();
  static final WidgetSync instance = WidgetSync._();

  bool _attached = false;
  Timer? _debounce;

  void attach() {
    if (_attached) return;
    _attached = true;
    EventStore.instance.addListener(_changed);
    NoteStore.instance.addListener(_changed);
    update();
  }

  void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 1), update);
  }

  Future<void> update() async {
    try {
      final now = DateTime.now();
      final ranked = rankTasks(EventStore.instance.all, now);
      final first = ranked.isEmpty ? null : ranked.first;
      var hint = '';
      if (first != null) {
        final notes = NoteStore.instance.forEvent(first.id);
        hint = notes.isNotEmpty ? notes.first.gist : first.category.label;
      }
      await HomeWidget.saveWidgetData<String>('w_label', tr('DO THIS FIRST'));
      await HomeWidget.saveWidgetData<String>('w_title', first?.title ?? tr('All clear'));
      await HomeWidget.saveWidgetData<String>(
          'w_due_at', first == null ? '' : '${first.start.millisecondsSinceEpoch}');
      await HomeWidget.saveWidgetData<String>('w_hint', hint);
      await HomeWidget.saveWidgetData<String>('w_count', '${ranked.length}');
      await HomeWidget.updateWidget(androidName: 'TaskWidgetProvider');
    } catch (e) {
      debugPrint('Widget update skipped: $e');
    }
  }
}
