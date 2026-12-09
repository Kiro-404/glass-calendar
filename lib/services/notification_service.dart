import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/alarm_item.dart';
import '../models/cal_event.dart';
import '../models/note.dart';
import 'l10n.dart';
import 'notification_actions.dart';
import 'settings_store.dart';

/// What the system currently lets this app do. Shown in Settings so a
/// reminder that cannot fire on time is explained instead of silent.
class NotificationHealth {
  /// Notifications are allowed at all.
  final bool enabled;

  /// Android only: exact-time alarms are allowed. When false, reminders are
  /// delivered "about on time" (the system may delay them by minutes).
  final bool exactAlarms;
  const NotificationHealth({required this.enabled, required this.exactAlarms});
}

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _exact = false;

  static const int _timerId = 900000001;
  static const int _weeklyId = 900000010;
  static const int _alarmBase = 1000000000;
  static const int _noteBase = 1500000000;
  static const int _studyBase = 1700000000;
  // Individually scheduled occurrences of repeat rules the OS cannot repeat
  // itself (daily, monthly, every N weeks, specific weekdays, until...).
  static const int _occBase = 1900000000;

  static const NotificationDetails _plain = NotificationDetails(
    android: AndroidNotificationDetails(
      'reminders',
      'Reminders',
      channelDescription: 'Event and task reminders',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  /// Android locks a notification channel's sound the moment the channel
  /// is first created — calling it again with a different `sound:` has no
  /// effect. So whenever the user picks a different ringtone we must use a
  /// *new* channel id, or the old channel keeps winning. This tag makes
  /// that automatic: a fresh id appears whenever the chosen sound changes,
  /// and [applyAlarmSound] cleans up the stale ones.
  ///
  /// (FNV-1a instead of String.hashCode, so the id is identical on every
  /// launch and build.)
  String get _soundTag {
    final uri = SettingsStore.instance.alarmSoundUri;
    if (uri.isEmpty) return 'default';
    var h = 0x811c9dc5;
    for (final c in uri.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    return h.toRadixString(36);
  }

  /// The system "Alarm" default. Using it explicitly (instead of `null`)
  /// makes the channel play the device's alarm tone, not the short
  /// notification "ping" that a null sound falls back to.
  static const String _systemAlarmUri = 'content://settings/system/alarm_alert';

  AndroidNotificationSound get _ringSound {
    final uri = SettingsStore.instance.alarmSoundUri;
    return UriAndroidNotificationSound(uri.isEmpty ? _systemAlarmUri : uri);
  }

  // "2" channels: the first version created channels without an explicit
  // alarm sound, and Android never lets an app change that afterwards.
  String get _alarmChannelId => 'alarm2_$_soundTag';
  String get _timerChannelId => 'timer2_$_soundTag';

  static const int _flagInsistent = 4; // Notification.FLAG_INSISTENT: loop the sound
  static final Int64List _ringVibration =
      Int64List.fromList(<int>[0, 800, 400, 800, 400, 800, 400, 800]);

  /// A ringing notification: alarm volume, loops until it is dismissed (or
  /// [ringFor] passes), vibrates, and can wake the screen.
  AndroidNotificationDetails _ringing({
    required String channelId,
    required String channelName,
    required String description,
    required Duration ringFor,
    bool fullScreen = false,
    List<AndroidNotificationAction>? actions,
  }) =>
      AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: description,
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        visibility: NotificationVisibility.public,
        fullScreenIntent: fullScreen,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        playSound: true,
        sound: _ringSound,
        enableVibration: true,
        vibrationPattern: _ringVibration,
        additionalFlags: Int32List.fromList(<int>[_flagInsistent]),
        timeoutAfter: ringFor.inMilliseconds,
        actions: actions,
      );

  NotificationDetails get _timer => NotificationDetails(
        android: _ringing(
          channelId: _timerChannelId,
          channelName: 'Timer',
          description: 'Timer finished',
          ringFor: const Duration(minutes: 1),
          actions: <AndroidNotificationAction>[
            AndroidNotificationAction('stop', tr('Stop')),
          ],
        ),
        iOS: const DarwinNotificationDetails(),
      );

  NotificationDetails _eventDetails(bool canComplete) => NotificationDetails(
        android: AndroidNotificationDetails(
          'reminders',
          'Reminders',
          channelDescription: 'Event and task reminders',
          importance: Importance.high,
          priority: Priority.high,
          actions: <AndroidNotificationAction>[
            if (canComplete) AndroidNotificationAction('done', tr('Done')),
            AndroidNotificationAction('snooze', tr('Snooze 10 min')),
          ],
        ),
        iOS: const DarwinNotificationDetails(categoryIdentifier: 'event'),
      );

  NotificationDetails _alarmDetails({bool test = false}) => NotificationDetails(
        android: _ringing(
          channelId: _alarmChannelId,
          channelName: 'Alarms',
          description: 'Alarm clock',
          ringFor: test ? const Duration(seconds: 8) : const Duration(minutes: 10),
          fullScreen: true,
          actions: <AndroidNotificationAction>[
            AndroidNotificationAction('stop', tr('Stop')),
            AndroidNotificationAction('snooze', tr('Snooze 10 min')),
          ],
        ),
        iOS: const DarwinNotificationDetails(),
      );

  /// Plays the alarm channel right now (no scheduling), so the person can
  /// check their sound/vibration/full-screen setup works before trusting it
  /// to a real wake-up time.
  Future<void> showTestAlarm() async {
    if (!_ready) return;
    await _plugin.show(900000003, tr('Alarm'),
        tr('This is what your alarm sounds like.'),
        _alarmDetails(test: true));
  }

  /// Call after the user changes the alarm ringtone: drops the now-unused
  /// channels so Android's own notification settings screen does not
  /// accumulate one entry per sound ever picked.
  Future<void> applyAlarmSound() async {
    if (!_ready) return;
    try {
      final keep = {_alarmChannelId, _timerChannelId};
      final channels = await _android?.getNotificationChannels() ?? [];
      for (final c in channels) {
        final id = c.id;
        final ours = id.startsWith('alarms_') ||
            id.startsWith('timer_') ||
            id.startsWith('alarm2_') ||
            id.startsWith('timer2_');
        if (ours && !keep.contains(id)) {
          await _android?.deleteNotificationChannel(id);
        }
      }
    } catch (e) {
      debugPrint('Could not clean up old alarm channels: $e');
    }
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  Future<void> init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name));
    } catch (e) {
      debugPrint('Timezone detection failed: $e');
      _guessZoneFromOffset();
    }
    final settings = InitializationSettings(
      android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
        notificationCategories: <DarwinNotificationCategory>[
          DarwinNotificationCategory(
            'event',
            actions: <DarwinNotificationAction>[
              DarwinNotificationAction.plain('done', tr('Done')),
              DarwinNotificationAction.plain('snooze', tr('Snooze 10 min')),
            ],
          ),
        ],
      ),
    );
    await _plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: (r) =>
          handleNotificationResponse(r, background: false),
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );
    _exact = await _android?.canScheduleExactNotifications() ?? false;
    _ready = true;
    // Drops channels left by older versions / older ringtone choices.
    applyAlarmSound();
  }

  /// If the device time zone name cannot be read, tz.local would stay on UTC
  /// and weekly alarms would ring hours off. Pick a zone whose current UTC
  /// offset matches the phone's instead.
  void _guessZoneFromOffset() {
    try {
      final now = DateTime.now();
      final ms = now.millisecondsSinceEpoch;
      final off = now.timeZoneOffset.inMilliseconds;
      for (final loc in tz.timeZoneDatabase.locations.values) {
        if (loc.timeZone(ms).offset == off) {
          tz.setLocalLocation(loc);
          return;
        }
      }
    } catch (e) {
      debugPrint('Could not guess the time zone: $e');
    }
  }

  /// Re-reads the device time zone (travel, manual change, DST region change).
  /// Returns true when it changed, so the caller must reschedule everything:
  /// reminders were computed for the old zone.
  Future<bool> refreshTimezone() async {
    if (!_ready) return false;
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      if (name == tz.local.name) return false;
      tz.setLocalLocation(tz.getLocation(name));
      return true;
    } catch (e) {
      debugPrint('Timezone refresh failed: $e');
      return false;
    }
  }

  /// Current permission state (also refreshes the exact-alarm flag used when
  /// scheduling, so a permission the person revoked is noticed).
  Future<NotificationHealth> health() async {
    if (!_ready) {
      return const NotificationHealth(enabled: true, exactAlarms: true);
    }
    var enabled = true;
    var exact = true;
    try {
      enabled = await _android?.areNotificationsEnabled() ?? true;
      exact = await _android?.canScheduleExactNotifications() ?? true;
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) enabled = (await ios.checkPermissions())?.isEnabled ?? true;
    } catch (e) {
      debugPrint('Could not read notification permissions: $e');
    }
    _exact = exact;
    return NotificationHealth(enabled: enabled, exactAlarms: exact);
  }

  Future<void> requestPermissions() async {
    if (!_ready) return;
    await _android?.requestNotificationsPermission();
    var can = await _android?.canScheduleExactNotifications() ?? true;
    if (!can) {
      await _android?.requestExactAlarmsPermission();
      can = await _android?.canScheduleExactNotifications() ?? false;
    }
    _exact = can;
    await _plugin
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: true, sound: true);
  }

  Future<void> cancelAll() async {
    if (!_ready) return;
    await _plugin.cancelAll();
  }

  Future<void> showTest() async {
    if (!_ready) return;
    await _plugin.show(
        900000002, 'Glass Calendar', tr('Notifications are working.'), _plain);
  }

  // ---------- events ----------

  int _eventNotifId(int eventId, int slot) => eventId * 10 + slot;

  String _evPayload(int id, String title, String body, bool canComplete) =>
      jsonEncode({'t': 'ev', 'id': id, 'title': title, 'body': body, 'd': canComplete});

  int _occNotifId(int eventId, int k) => _occBase + eventId * 100 + k;

  Future<void> cancelEvent(int eventId) async {
    if (!_ready) return;
    for (var i = 0; i < 10; i++) {
      await _plugin.cancel(_eventNotifId(eventId, i));
    }
    // Occurrence reminders: at most 16 ids per event.
    for (var k = 0; k < 16; k++) {
      await _plugin.cancel(_occNotifId(eventId, k));
    }
  }

  Future<void> scheduleEvent(CalEvent e) async {
    if (!_ready) return;
    await cancelEvent(e.id);
    if (e.done) return;
    final now = DateTime.now();
    final timeText = DateFormat('HH:mm').format(e.start);
    final canComplete = e.needsCompletion && e.repeat == Repeat.none;
    final details = _eventDetails(canComplete);

    for (var i = 0; i < e.remindMinutes.length && i < 8; i++) {
      final m = e.remindMinutes[i];
      final base = e.start.subtract(Duration(minutes: m));
      final body = m <= 0
          ? '${e.category.label} · ${tr('now')} · $timeText'
          : '${e.category.label} · ${_lead(m)} · $timeText';
      final id = _eventNotifId(e.id, i);
      final payload = _evPayload(e.id, e.title, body, canComplete);

      if (e.repeat == Repeat.none) {
        if (base.isAfter(now)) {
          await _zoned(id, e.title, body, base, details, payload: payload);
        }
      } else if (e.isSimpleRepeat && e.repeat == Repeat.weekly) {
        var w = base;
        if (w.isBefore(now)) {
          final weeks = (now.difference(w).inDays / 7).ceil();
          w = DateTime(w.year, w.month, w.day + weeks * 7, w.hour, w.minute);
          while (w.isBefore(now)) {
            w = DateTime(w.year, w.month, w.day + 7, w.hour, w.minute);
          }
        }
        await _zoned(id, e.title, body, w, details,
            payload: payload, match: DateTimeComponents.dayOfWeekAndTime);
      } else if (e.isSimpleRepeat && e.repeat == Repeat.yearly) {
        var w = DateTime(now.year, base.month, base.day, base.hour, base.minute);
        if (w.isBefore(now)) {
          w = DateTime(now.year + 1, base.month, base.day, base.hour, base.minute);
        }
        await _zoned(id, e.title, body, w, details,
            payload: payload, match: DateTimeComponents.dateAndTime);
      }
      // Other repeat rules are handled below, occurrence by occurrence.
    }

    if (e.repeat != Repeat.none && !e.isSimpleRepeat) {
      // The next 8 occurrences x the first 2 reminders. The app tops this
      // up every time it opens (see home_shell _bootstrap / _onResume).
      final starts = e.upcomingStarts(now, max: 8);
      final slots = e.remindMinutes.take(2).toList();
      for (var oi = 0; oi < starts.length; oi++) {
        for (var si = 0; si < slots.length; si++) {
          final m = slots[si];
          final when = starts[oi].subtract(Duration(minutes: m));
          if (!when.isAfter(now)) continue;
          final t = DateFormat('HH:mm').format(starts[oi]);
          final body = m <= 0
              ? '${e.category.label} · ${tr('now')} · $t'
              : '${e.category.label} · ${_lead(m)} · $t';
          await _zoned(_occNotifId(e.id, oi * 2 + si), e.title, body, when,
              details,
              payload: _evPayload(e.id, e.title, body, false));
        }
      }
    }

    // Pinned tasks get a gentle daily nudge at 09:00 until they are done.
    if (e.pinned && e.needsCompletion) {
      var t = DateTime(now.year, now.month, now.day, 9);
      if (!t.isAfter(now)) t = DateTime(now.year, now.month, now.day + 1, 9);
      final title = '${tr('Pinned')}: ${e.title}';
      final body = tr('Still on your priority list');
      await _zoned(_eventNotifId(e.id, 9), title, body, t, details,
          payload: _evPayload(e.id, title, body, canComplete),
          match: DateTimeComponents.time);
    }
  }

  String _lead(int m) {
    final ar = L10n.isAr;
    if (m < 60) return ar ? 'بعد $m دقيقة' : 'in $m min';
    if (m < 1440) {
      final h = m ~/ 60;
      final r = m % 60;
      if (ar) return r == 0 ? 'بعد $h ساعة' : 'بعد $h س $r د';
      return r == 0 ? 'in ${h}h' : 'in ${h}h ${r}m';
    }
    final d = m ~/ 1440;
    if (ar) return d == 1 ? 'بعد يوم' : 'بعد $d أيام';
    return d == 1 ? 'in 1 day' : 'in $d days';
  }

  /// Snooze an event or alarm notification (used by the action button).
  Future<void> snooze({
    required String type,
    required int id,
    required String title,
    required String body,
    bool canComplete = false,
    int minutes = 10,
  }) async {
    if (!_ready) return;
    final when = DateTime.now().add(Duration(minutes: minutes));
    final payload = jsonEncode(
        {'t': type, 'id': id, 'title': title, 'body': body, 'd': canComplete});
    if (type == 'alarm') {
      await _zoned(_alarmNotifId(id, 9), title, body, when, _alarmDetails(),
          payload: payload, mode: AndroidScheduleMode.alarmClock);
    } else {
      await _zoned(_eventNotifId(id, 8), title, body, when,
          _eventDetails(canComplete),
          payload: payload);
    }
  }

  // ---------- alarms ----------

  int _alarmNotifId(int alarmId, int slot) => _alarmBase + alarmId * 10 + slot;

  Future<void> cancelAlarm(int alarmId) async {
    if (!_ready) return;
    for (var i = 0; i < 10; i++) {
      await _plugin.cancel(_alarmNotifId(alarmId, i));
    }
  }

  /// Returns false when the system refused to schedule (permissions off,
  /// plugin not ready) so the UI can tell the person instead of failing
  /// silently.
  Future<bool> scheduleAlarm(AlarmItem a) async {
    if (!_ready) return false;
    await cancelAlarm(a.id);
    if (!a.enabled) return true;
    final now = DateTime.now();
    final title = a.label.isEmpty ? tr('Alarm') : a.label;
    final body =
        '${a.hour.toString().padLeft(2, '0')}:${a.minute.toString().padLeft(2, '0')}';
    final payload =
        jsonEncode({'t': 'alarm', 'id': a.id, 'title': title, 'body': body});

    if (a.days.isEmpty) {
      final when = a.fireAt ?? a.nextOnce(now);
      if (!when.isAfter(now)) return true;
      return _zoned(_alarmNotifId(a.id, 0), title, body, when, _alarmDetails(),
          payload: payload, mode: AndroidScheduleMode.alarmClock);
    }
    var ok = true;
    for (final d in a.days) {
      final done = await _zoned(_alarmNotifId(a.id, d), title, body,
          a.nextOnWeekday(now, d), _alarmDetails(),
          payload: payload,
          match: DateTimeComponents.dayOfWeekAndTime,
          mode: AndroidScheduleMode.alarmClock);
      ok = ok && done;
    }
    return ok;
  }

  // ---------- timer ----------

  Future<void> scheduleTimer(DateTime endAt, {String? title, String? body}) async {
    if (!_ready) return;
    await _plugin.cancel(_timerId);
    if (endAt.isAfter(DateTime.now())) {
      await _zoned(_timerId, title ?? tr('Timer'), body ?? tr("Time's up!"),
          endAt, _timer, mode: AndroidScheduleMode.alarmClock);
    }
  }

  Future<void> cancelTimer() async {
    if (!_ready) return;
    await _plugin.cancel(_timerId);
  }

  // ---------- notes ----------

  int _noteNotifId(int noteId, int slot) => _noteBase + noteId * 10 + slot;

  Future<void> cancelNote(int noteId) async {
    if (!_ready) return;
    for (var i = 0; i < 10; i++) {
      await _plugin.cancel(_noteNotifId(noteId, i));
    }
  }

  /// For each linked event: a "review this" nudge the evening before (20:00),
  /// and for important notes a second one 2 hours before the event.
  Future<void> scheduleNoteReminders(Note n, List<CalEvent> events) async {
    if (!_ready) return;
    await cancelNote(n.id);
    final now = DateTime.now();
    final gist = n.gist;
    var slot = 0;
    for (final e in events.take(5)) {
      final base = slot;
      slot += 2;
      if (e.done) continue;
      final next = e.nextStart(now);
      if (next == null) continue;

      var evening = DateTime(next.year, next.month, next.day - 1, 20);
      if (!evening.isAfter(now)) evening = next.subtract(const Duration(hours: 2));
      if (evening.isAfter(now) && evening.isBefore(next)) {
        await _zoned(_noteNotifId(n.id, base),
            '${tr('Remember for')} ${e.title}', gist, evening, _plain);
      }

      if (n.important) {
        final soon = next.subtract(const Duration(hours: 2));
        if (soon.isAfter(now) && soon.difference(evening).inMinutes.abs() > 30) {
          await _zoned(_noteNotifId(n.id, base + 1),
              '${e.title} ${tr('is coming up')}', '${tr('Important')}: $gist',
              soon, _plain);
        }
      }
    }
  }

  // ---------- study sessions & weekly review ----------

  int _studyId(int eventId, int slot) => _studyBase + eventId * 10 + slot;

  Future<void> cancelStudy(int eventId) async {
    if (!_ready) return;
    for (var i = 0; i < 10; i++) {
      await _plugin.cancel(_studyId(eventId, i));
    }
  }

  Future<void> scheduleStudy(
      int eventId, int slot, String title, String body, DateTime when) async {
    if (!_ready) return;
    await _zoned(_studyId(eventId, slot), title, body, when, _plain);
  }

  Future<void> setWeeklyReview(bool on) async {
    if (!_ready) return;
    await _plugin.cancel(_weeklyId);
    if (!on) return;
    final now = DateTime.now();
    var t = DateTime(now.year, now.month, now.day, 18);
    while (t.weekday != DateTime.friday || !t.isAfter(now)) {
      t = DateTime(t.year, t.month, t.day + 1, 18);
    }
    await _zoned(_weeklyId, tr('Your weekly review is ready'),
        tr('See what you finished and what is next.'), t, _plain,
        match: DateTimeComponents.dayOfWeekAndTime);
  }

  // ---------- helper ----------

  /// Schedules one notification. [mode] is what we would like (alarms ask
  /// for `alarmClock`, the most reliable one: it fires through Doze and needs
  /// no exact-alarm permission); it falls back to exact/inexact if refused.
  /// Returns whether anything got scheduled.
  Future<bool> _zoned(
    int id,
    String title,
    String body,
    DateTime when,
    NotificationDetails details, {
    DateTimeComponents? match,
    String? payload,
    AndroidScheduleMode? mode,
  }) async {
    final t = tz.TZDateTime.from(when, tz.local);
    Future<void> go(AndroidScheduleMode m) => _plugin.zonedSchedule(
          id,
          title,
          body,
          t,
          details,
          androidScheduleMode: m,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: match,
          payload: payload,
        );
    final fallback = _exact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    final tries = <AndroidScheduleMode>[
      if (mode != null) mode,
      fallback,
      AndroidScheduleMode.inexactAllowWhileIdle,
    ];
    Object? last;
    for (final m in tries) {
      try {
        await go(m);
        return true;
      } catch (e) {
        last = e;
      }
    }
    debugPrint('Could not schedule notification $id: $last');
    return false;
  }
}
