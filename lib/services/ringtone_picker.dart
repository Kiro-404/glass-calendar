import 'package:flutter/services.dart';

/// The user backed out of the system ringtone picker without choosing
/// anything — the caller should leave the previous choice untouched.
class RingtonePickCancelled implements Exception {}

/// Thin wrapper around the native Android ringtone picker (see
/// `MainActivity.kt`), so the alarm can use whatever sound the device's
/// own "Alarm sound" picker offers — including the user's own ringtones —
/// rather than a single sound baked into the app.
class RingtonePicker {
  RingtonePicker._();

  static const MethodChannel _ch = MethodChannel('glass_calendar/ringtone');
  static const String _cancelFlag = '__cancelled__';

  /// Opens the system "Alarm sound" picker and returns the chosen sound's
  /// content URI, or '' for "Default". Throws [RingtonePickCancelled] if
  /// the person closed the picker without choosing, and the plugin's own
  /// [PlatformException] / [MissingPluginException] if the picker could
  /// not be opened at all (e.g. not on Android).
  static Future<String> pick({String? currentUri}) async {
    final res =
        await _ch.invokeMethod<String>('pickRingtone', {'current': currentUri});
    if (res == _cancelFlag) throw RingtonePickCancelled();
    return res ?? '';
  }

  /// The display name Android has for a ringtone URI ('' or null -> the
  /// device's default alarm sound).
  static Future<String> title(String? uri) async {
    if (uri == null || uri.isEmpty) return 'Default';
    try {
      final res = await _ch.invokeMethod<String>('ringtoneTitle', {'uri': uri});
      return (res == null || res.isEmpty) ? 'Default' : res;
    } catch (_) {
      return 'Default';
    }
  }
}
