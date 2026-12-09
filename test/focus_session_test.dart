import 'package:flutter_test/flutter_test.dart';
import 'package:glass_calendar/services/focus_session.dart';
import 'package:glass_calendar/utils/format.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final t0 = DateTime(2026, 12, 2, 10, 0, 0);
  final idle = FocusSession.idle(FocusPhase.focus, const Duration(minutes: 25),
      eventId: 7, now: t0);

  test('remaining time is computed from the clock, not a counter', () {
    final running = idle.start(t0);
    expect(running.remainingAt(t0.add(const Duration(minutes: 10))),
        const Duration(minutes: 15));
    // The app was dead for 40 minutes: the session is over, never negative.
    final later = t0.add(const Duration(minutes: 40));
    expect(running.remainingAt(later), Duration.zero);
    expect(running.isExpiredAt(later), isTrue);
    expect(running.isExpiredAt(t0.add(const Duration(minutes: 1))), isFalse);
  });

  test('pause freezes the remainder; resume continues from it', () {
    final running = idle.start(t0);
    final paused = running.pause(t0.add(const Duration(minutes: 5)));
    expect(paused.isRunning, isFalse);
    expect(paused.remainingAt(t0.add(const Duration(hours: 3))),
        const Duration(minutes: 20));
    final t1 = t0.add(const Duration(hours: 1));
    final resumed = paused.start(t1);
    expect(resumed.endAt, t1.add(const Duration(minutes: 20)));
    expect(resumed.id, idle.id, reason: 'same session keeps its id');
  });

  test('json round trip keeps every field', () {
    final s = idle.start(t0);
    final back = FocusSession.fromJson(s.toJson());
    expect(back.id, s.id);
    expect(back.phase, FocusPhase.focus);
    expect(back.isRunning, isTrue);
    expect(back.endAt, s.endAt);
    expect(back.durationMs, s.durationMs);
    expect(back.eventId, 7);
  });

  test('invalid stored data is rejected, not trusted', () {
    expect(() => FocusSession.fromJson({'phase': 'nope'}),
        throwsA(isA<FormatException>()));
    final bad = idle.toJson()..['status'] = 'running'..['endAt'] = null;
    expect(() => FocusSession.fromJson(bad), throwsA(isA<FormatException>()));
    final zero = idle.toJson()..['durationMs'] = 0;
    expect(() => FocusSession.fromJson(zero), throwsA(isA<FormatException>()));
  });

  test('a running session survives an app restart (stored and reloaded)',
      () async {
    SharedPreferences.setMockInitialValues({});
    await FocusSessionStore.save(idle.start(t0));
    // "Restart": nothing is kept in memory, only SharedPreferences.
    final loaded = await FocusSessionStore.load();
    expect(loaded, isNotNull);
    expect(loaded!.isRunning, isTrue);
    expect(loaded.remainingAt(t0.add(const Duration(minutes: 5))),
        const Duration(minutes: 20));
    await FocusSessionStore.clear();
    expect(await FocusSessionStore.load(), isNull);
  });

  test('corrupt stored session is ignored', () async {
    SharedPreferences.setMockInitialValues({FocusSessionStore.key: '{oops'});
    expect(await FocusSessionStore.load(), isNull);
  });

  test('secondsClock rounds up and never shows negatives', () {
    expect(secondsClock(const Duration(minutes: 25)), '25:00');
    expect(secondsClock(const Duration(milliseconds: 24500)), '00:25');
    expect(secondsClock(const Duration(milliseconds: 1)), '00:01');
    expect(secondsClock(Duration.zero), '00:00');
    expect(secondsClock(const Duration(seconds: -5)), '00:00');
    expect(secondsClock(const Duration(hours: 1, minutes: 5), hours: true),
        '1:05:00');
  });
}
