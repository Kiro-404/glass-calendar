import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum FocusPhase { focus, shortBreak, longBreak }

enum FocusSessionStatus { running, paused }

/// The one active Pomodoro session. It is stored as timestamps, never as a
/// ticking counter, so the remaining time can always be recomputed from the
/// clock after the app was closed or killed.
///
/// [id] is the start time in microseconds; the same id is used as the key of
/// the finished-session log row, so finishing a session twice (for example a
/// restart racing the live timer) can never create two log rows.
@immutable
class FocusSession {
  final int id;
  final FocusPhase phase;
  final FocusSessionStatus status;
  final DateTime startedAt;

  /// Full length of the phase.
  final int durationMs;

  /// Set while [status] is running.
  final DateTime? endAt;

  /// Time left while [status] is paused (ignored while running).
  final int remainingMs;

  /// The task this session is for (optional).
  final int? eventId;

  const FocusSession({
    required this.id,
    required this.phase,
    required this.status,
    required this.startedAt,
    required this.durationMs,
    this.endAt,
    required this.remainingMs,
    this.eventId,
  });

  /// A phase that is ready but not started.
  factory FocusSession.idle(FocusPhase phase, Duration length,
          {int? eventId, DateTime? now}) =>
      FocusSession(
        id: (now ?? DateTime.now()).microsecondsSinceEpoch,
        phase: phase,
        status: FocusSessionStatus.paused,
        startedAt: now ?? DateTime.now(),
        durationMs: length.inMilliseconds,
        remainingMs: length.inMilliseconds,
        eventId: eventId,
      );

  bool get isRunning => status == FocusSessionStatus.running && endAt != null;

  Duration remainingAt(DateTime now) {
    if (isRunning) {
      final left = endAt!.difference(now);
      return left.isNegative ? Duration.zero : left;
    }
    return Duration(milliseconds: remainingMs.clamp(0, durationMs));
  }

  /// A running session whose end time has passed.
  bool isExpiredAt(DateTime now) => isRunning && !endAt!.isAfter(now);

  FocusSession start(DateTime now) => FocusSession(
        id: id,
        phase: phase,
        status: FocusSessionStatus.running,
        startedAt: startedAt,
        durationMs: durationMs,
        endAt: now.add(Duration(milliseconds: remainingMs)),
        remainingMs: remainingMs,
        eventId: eventId,
      );

  FocusSession pause(DateTime now) => FocusSession(
        id: id,
        phase: phase,
        status: FocusSessionStatus.paused,
        startedAt: startedAt,
        durationMs: durationMs,
        remainingMs: remainingAt(now).inMilliseconds,
        eventId: eventId,
      );

  FocusSession withTask(int? task) => FocusSession(
        id: id,
        phase: phase,
        status: status,
        startedAt: startedAt,
        durationMs: durationMs,
        endAt: endAt,
        remainingMs: remainingMs,
        eventId: task,
      );

  Map<String, dynamic> toJson() => {
        'v': 1,
        'id': id,
        'phase': phase.name,
        'status': status.name,
        'startedAt': startedAt.toIso8601String(),
        'durationMs': durationMs,
        'endAt': endAt?.toIso8601String(),
        'remainingMs': remainingMs,
        'eventId': eventId,
      };

  /// Throws [FormatException] if the stored value is not a valid session.
  factory FocusSession.fromJson(Map<String, dynamic> j) {
    try {
      final phase = FocusPhase.values.byName(j['phase'] as String);
      final status = FocusSessionStatus.values.byName(j['status'] as String);
      final duration = (j['durationMs'] as num).toInt();
      if (duration <= 0) throw const FormatException('duration');
      final endRaw = j['endAt'];
      final endAt = endRaw == null ? null : DateTime.parse(endRaw as String);
      if (status == FocusSessionStatus.running && endAt == null) {
        throw const FormatException('running without endAt');
      }
      return FocusSession(
        id: (j['id'] as num).toInt(),
        phase: phase,
        status: status,
        startedAt: DateTime.parse(j['startedAt'] as String),
        durationMs: duration,
        endAt: endAt,
        remainingMs: (j['remainingMs'] as num).toInt(),
        eventId: (j['eventId'] as num?)?.toInt(),
      );
    } on FormatException {
      rethrow;
    } catch (e) {
      throw FormatException('Invalid focus session: $e');
    }
  }
}

/// Keeps the active session across app restarts (small, non-secret data).
class FocusSessionStore {
  static const key = 'focus_active_v1';

  static Future<FocusSession?> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(key);
      if (raw == null) return null;
      return FocusSession.fromJson(
          Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (e) {
      debugPrint('FocusSessionStore: ignoring unreadable session: $e');
      return null;
    }
  }

  static Future<void> save(FocusSession s) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(key, jsonEncode(s.toJson()));
    } catch (e) {
      debugPrint('FocusSessionStore: could not save: $e');
    }
  }

  static Future<void> clear() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(key);
    } catch (e) {
      debugPrint('FocusSessionStore: could not clear: $e');
    }
  }
}
