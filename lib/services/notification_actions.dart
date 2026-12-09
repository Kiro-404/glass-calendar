import 'dart:convert';
import 'dart:ui';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'db.dart';
import 'event_store.dart';
import 'notification_service.dart';
import 'settings_store.dart';

/// Runs when a notification button is pressed while the app is closed.
@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) {
  DartPluginRegistrant.ensureInitialized();
  handleNotificationResponse(response, background: true);
}

/// Done / Snooze buttons on reminder and alarm notifications.
Future<void> handleNotificationResponse(
  NotificationResponse r, {
  required bool background,
}) async {
  final action = r.actionId;
  final raw = r.payload;
  if (action == null || action.isEmpty || raw == null || raw.isEmpty) return;

  Map<String, dynamic> p;
  try {
    p = Map<String, dynamic>.from(jsonDecode(raw) as Map);
  } catch (_) {
    return;
  }
  final type = p['t'] as String?;
  final id = (p['id'] as num?)?.toInt();
  if (type == null || id == null) return;

  if (background) {
    // A fresh isolate knows nothing yet.
    await SettingsStore.instance.load();
    await initializeDateFormatting();
    await NotificationService.instance.init();
  }
  final service = NotificationService.instance;

  if (type == 'ev' && action == 'done') {
    await Db.instance.markEventDone(id);
    await service.cancelEvent(id);
    if (!background) await EventStore.instance.load();
  } else if (action == 'snooze') {
    await service.snooze(
      type: type,
      id: id,
      title: (p['title'] as String?) ?? '',
      body: (p['body'] as String?) ?? '',
      canComplete: p['d'] == true,
    );
  }
}
