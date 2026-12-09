import 'package:flutter_test/flutter_test.dart';
import 'package:glass_calendar/models/cal_event.dart';

CalEvent rule(Repeat r,
        {int interval = 1,
        List<int> weekdays = const [],
        DateTime? until,
        DateTime? start}) =>
    CalEvent(
      id: 1,
      title: 't',
      start: start ?? DateTime(2026, 12, 7, 10), // Monday
      end: (start ?? DateTime(2026, 12, 7, 10)).add(const Duration(hours: 1)),
      repeat: r,
      interval: interval,
      weekdays: weekdays,
      until: until,
    );

void main() {
  test('daily with interval', () {
    final e = rule(Repeat.daily, interval: 3);
    expect(e.occursOn(DateTime(2026, 12, 7)), isTrue);
    expect(e.occursOn(DateTime(2026, 12, 8)), isFalse);
    expect(e.occursOn(DateTime(2026, 12, 10)), isTrue);
    expect(e.occursOn(DateTime(2026, 12, 6)), isFalse, reason: 'before start');
  });

  test('weekly default = the start weekday; weekdays list adds more', () {
    final plain = rule(Repeat.weekly);
    expect(plain.occursOn(DateTime(2026, 12, 14)), isTrue);
    expect(plain.occursOn(DateTime(2026, 12, 15)), isFalse);
    expect(plain.isSimpleRepeat, isTrue);
    final multi = rule(Repeat.weekly, weekdays: [1, 4]);
    expect(multi.occursOn(DateTime(2026, 12, 10)), isTrue); // Thursday
    expect(multi.isSimpleRepeat, isFalse);
  });

  test('monthly skips months that lack the day (31st)', () {
    final e = rule(Repeat.monthly, start: DateTime(2026, 1, 31, 9));
    expect(e.occursOn(DateTime(2026, 2, 28)), isFalse);
    expect(e.occursOn(DateTime(2026, 3, 31)), isTrue);
    expect(e.occursOn(DateTime(2026, 4, 30)), isFalse);
  });

  test('yearly with a leap-day start only occurs in leap years', () {
    final e = rule(Repeat.yearly, start: DateTime(2024, 2, 29, 9));
    expect(e.occursOn(DateTime(2025, 2, 28)), isFalse);
    expect(e.occursOn(DateTime(2028, 2, 29)), isTrue);
    expect(e.nextStart(DateTime(2026, 1, 1)), DateTime(2028, 2, 29, 9));
  });

  test('until is inclusive and lastDayForCount matches', () {
    final e = rule(Repeat.daily, until: DateTime(2026, 12, 9));
    expect(e.occursOn(DateTime(2026, 12, 9)), isTrue);
    expect(e.occursOn(DateTime(2026, 12, 10)), isFalse);
    expect(rule(Repeat.daily).lastDayForCount(4), DateTime(2026, 12, 10));
    expect(rule(Repeat.weekly, weekdays: [1, 3]).lastDayForCount(3),
        DateTime(2026, 12, 14));
  });

  test('upcomingStarts lists the next occurrences in order', () {
    final e = rule(Repeat.weekly, weekdays: [1, 3]);
    final s = e.upcomingStarts(DateTime(2026, 12, 7, 12), max: 3);
    expect(s, [
      DateTime(2026, 12, 9, 10),
      DateTime(2026, 12, 14, 10),
      DateTime(2026, 12, 16, 10),
    ]);
  });

  test('per-occurrence completion is independent for the new rules', () {
    final e = rule(Repeat.daily).copyWith(doneDates: ['2026-12-08']);
    expect(e.occurrence(DateTime(2026, 12, 8)).done, isTrue);
    expect(e.occurrence(DateTime(2026, 12, 9)).done, isFalse);
  });

  test('json round trip keeps interval, weekdays, until; old data defaults', () {
    final e = rule(Repeat.weekly,
        interval: 2, weekdays: [1, 3], until: DateTime(2027, 1, 5));
    final back = CalEvent.fromJson(e.toJson());
    expect(back.interval, 2);
    expect(back.weekdays, [1, 3]);
    expect(back.until, DateTime(2027, 1, 5));
    final old = e.toJson()
      ..remove('interval')
      ..remove('weekdays')
      ..remove('until');
    final o = CalEvent.fromJson(old);
    expect(o.interval, 1);
    expect(o.weekdays, isEmpty);
    expect(o.until, isNull);
  });
}
