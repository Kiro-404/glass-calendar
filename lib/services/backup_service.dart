import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/alarm_item.dart';
import '../models/cal_event.dart';
import '../models/course.dart';
import '../models/inbox_item.dart';
import '../models/flashcard.dart';
import '../models/note.dart';
import 'academic_store.dart';
import 'alarm_store.dart';
import 'card_store.dart';
import 'db.dart';
import 'event_store.dart';
import 'focus_store.dart';
import 'gemini_service.dart';
import 'inbox_store.dart';
import 'ics.dart';
import 'l10n.dart';
import 'note_store.dart';
import 'notification_service.dart';
import 'settings_store.dart';

class BackupService {
  // ---------- snapshot / restore ----------

  static Future<Map<String, dynamic>> snapshot() async {
    final out = <String, dynamic>{
      'app': 'glass_calendar',
      'version': supportedVersion,
      'created': DateTime.now().toIso8601String(),
    };
    for (final t in Db.tables) {
      out[t] = await Db.instance.all(t);
    }
    return out;
  }

  /// 2 adds courses, semesters and inbox. Version 1 backups still restore
  /// (their missing tables count as empty).
  static const int supportedVersion = 2;

  /// Parses and validates a backup WITHOUT touching the database.
  /// Throws [FormatException] on anything unexpected. Returns rows per table.
  @visibleForTesting
  static Map<String, Map<int, Map<String, dynamic>>> validate(
      Map<String, dynamic> j) {
    if (j['app'] != 'glass_calendar') {
      throw const FormatException('Not a Glass Calendar backup.');
    }
    final v = j['version'];
    if (v is! int || v < 1 || v > supportedVersion) {
      throw FormatException('Unsupported backup version: $v');
    }
    final checks = <String, void Function(Map<String, dynamic>)>{
      'events': (m) => CalEvent.fromJson(m),
      'notes': (m) => Note.fromJson(m),
      'alarms': (m) => AlarmItem.fromJson(m),
      'cards': (m) => Flashcard.fromJson(m),
      'focus': (m) => FocusEntry.fromJson(m),
      'courses': (m) => Course.fromJson(m),
      'semesters': (m) => Semester.fromJson(m),
      'inbox': (m) => InboxItem.fromJson(m),
    };
    final out = <String, Map<int, Map<String, dynamic>>>{};
    for (final t in Db.tables) {
      final raw = j[t];
      if (raw != null && raw is! List) {
        throw FormatException('Table "$t" is not a list.');
      }
      final rows = <int, Map<String, dynamic>>{};
      for (final e in (raw as List? ?? const [])) {
        if (e is! Map) throw FormatException('Bad record in "$t".');
        final m = Map<String, dynamic>.from(e);
        final id = m['id'];
        if (id is! num || id != id.toInt()) {
          throw FormatException('Record without a valid id in "$t".');
        }
        if (rows.containsKey(id.toInt())) {
          throw FormatException('Duplicate id ${id.toInt()} in "$t".');
        }
        try {
          checks[t]!(m);
        } catch (_) {
          throw FormatException('Invalid record id=${id.toInt()} in "$t".');
        }
        rows[id.toInt()] = m;
      }
      out[t] = rows;
    }
    return out;
  }

  /// Best-effort safety copy of the current data before it is replaced.
  static Future<void> _writePreRestoreCopy() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/pre_restore_backup.json');
      await f.writeAsString(jsonEncode(await snapshot()), flush: true);
    } catch (e) {
      debugPrint('Could not write pre-restore copy: $e');
    }
  }

  /// Replaces everything on this device with the backup. Returns the row count.
  /// The backup is fully validated first and applied in ONE transaction, so a
  /// bad or truncated file can never leave the database half-restored.
  static Future<int> restore(Map<String, dynamic> j) async {
    final data = validate(j); // throws before anything is changed
    await _writePreRestoreCopy();

    final nextIds = <String, int>{};
    var count = 0;
    for (final t in Db.tables) {
      final map = data[t]!;
      count += map.length;
      if (t != 'focus') {
        final maxId = map.keys.fold<int>(0, (m, e) => e > m ? e : m);
        nextIds['${t}_next'] = maxId + 1;
      }
    }
    await Db.instance.replaceAll(data, nextIds); // atomic

    // Only after a successful commit: reload and reschedule notifications.
    await EventStore.instance.load();
    await AlarmStore.instance.load();
    await NoteStore.instance.load();
    await CardStore.instance.load();
    await FocusStore.instance.load();
    await AcademicStore.instance.load();
    await InboxStore.instance.load();

    await NotificationService.instance.cancelAll();
    await EventStore.instance.rescheduleAll();
    await AlarmStore.instance.rescheduleAll();
    await NoteStore.instance.rescheduleAll();
    await NotificationService.instance
        .setWeeklyReview(SettingsStore.instance.weeklyReview);
    return count;
  }

  // ---------- file backup ----------

  static Future<void> shareBackupFile() async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/glass_calendar_backup.json');
    await f.writeAsString(jsonEncode(await snapshot()));
    await Share.shareXFiles([XFile(f.path)]);
  }

  /// Returns the restored row count, or null if the user cancelled.
  static Future<int?> restoreFromFile() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
    if (r == null || r.files.isEmpty) return null;
    final bytes = r.files.first.bytes;
    if (bytes == null) throw const FormatException('Could not read the file.');
    final j = jsonDecode(utf8.decode(bytes));
    if (j is! Map) throw const FormatException('Not a Glass Calendar backup.');
    return restore(Map<String, dynamic>.from(j));
  }

  // ---------- cloud backup (your own server, see /server) ----------

  static String newCode() {
    const chars = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(24, (_) => chars[r.nextInt(chars.length)]).join();
  }

  static Map<String, String> _headers() {
    final s = SettingsStore.instance;
    return {
      'Content-Type': 'application/json',
      if (s.appToken.isNotEmpty) 'x-app-token': s.appToken,
      'x-backup-secret': s.backupCode,
    };
  }

  static Uri _cloudUri() {
    final s = SettingsStore.instance;
    if (s.serverUrl.isEmpty) {
      throw GeminiException(tr('Add your server URL in Settings first.'));
    }
    if (s.backupCode.length < 24) {
      throw GeminiException(tr('Create a backup code first.'));
    }
    return Uri.parse('${s.serverUrl}/backup');
  }

  static Future<void> uploadCloud() async {
    final uri = _cloudUri();
    try {
      final res = await http
          .put(uri, headers: _headers(), body: jsonEncode(await snapshot()))
          .timeout(const Duration(seconds: 60));
      if (res.statusCode != 200) {
        throw GeminiException('Backup failed (${res.statusCode}).');
      }
    } on SocketException {
      throw GeminiException(tr('You are offline.'));
    }
    await SettingsStore.instance.save(lastBackup: DateTime.now().toIso8601String());
  }

  static Future<int> restoreCloud() async {
    final uri = _cloudUri();
    try {
      final res = await http
          .get(uri, headers: _headers())
          .timeout(const Duration(seconds: 60));
      if (res.statusCode == 404) {
        throw GeminiException(tr('No backup found for this code.'));
      }
      if (res.statusCode != 200) {
        throw GeminiException('Restore failed (${res.statusCode}).');
      }
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      return restore(Map<String, dynamic>.from(j as Map));
    } on SocketException {
      throw GeminiException(tr('You are offline.'));
    }
  }

  // ---------- calendar file (.ics) ----------

  static Future<void> shareIcs() async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/glass_calendar.ics');
    await f.writeAsString(Ics.export(EventStore.instance.all));
    await Share.shareXFiles([XFile(f.path)]);
  }

  /// Returns how many events were added, or null if the user cancelled.
  static Future<int?> importIcs() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
    if (r == null || r.files.isEmpty) return null;
    final bytes = r.files.first.bytes;
    if (bytes == null) throw const FormatException('Could not read the file.');
    final store = EventStore.instance;
    final events = Ics.parse(utf8.decode(bytes, allowMalformed: true),
        newId: store.newId);
    if (events.isNotEmpty) await store.addAll(events);
    return events.length;
  }
}
