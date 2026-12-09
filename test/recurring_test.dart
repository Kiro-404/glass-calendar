import 'package:flutter_test/flutter_test.dart';
import 'package:glass_calendar/models/cal_event.dart';
import 'package:glass_calendar/services/task_ranking.dart';

void main() {
  // Weekly assignment every Monday 2026-11-30 (a Monday).
  final base = CalEvent(
    id: 1,
    title: 'Weekly report',
    start: DateTime(2026, 11, 30, 18),
    end: DateTime(2026, 11, 30, 19),
    category: Category.assignment,
    repeat: Repeat.weekly,
  );
  final now = DateTime(2026, 12, 7, 8); // the next Monday

  test('repeating task appears as today\'s occurrence', () {
    final r = rankTasks([base], now);
    expect(r, hasLength(1));
    expect(r.first.occurrenceDay, DateTime(2026, 12, 7));
    expect(r.first.start, DateTime(2026, 12, 7, 18));
  });

  test('done is per occurrence: today done -> next week shown', () {
    final done = base.copyWith(doneDates: [CalEvent.dayKey(DateTime(2026, 12, 7))]);
    expect(done.isDoneOn(DateTime(2026, 12, 7)), isTrue);
    expect(done.isDoneOn(DateTime(2026, 12, 14)), isFalse);
    final r = rankTasks([done], now);
    expect(r.first.occurrenceDay, DateTime(2026, 12, 14));
  });

  test('doneDates survive json round trip; base done stays false', () {
    final e = base.copyWith(doneDates: ['2026-12-07']);
    final back = CalEvent.fromJson(e.toJson());
    expect(back.doneDates, ['2026-12-07']);
    expect(back.done, isFalse);
  });

  test('one-off tasks behave as before', () {
    final one = CalEvent(
      id: 2,
      title: 'Essay',
      start: DateTime(2026, 12, 9, 10),
      end: DateTime(2026, 12, 9, 11),
      category: Category.assignment,
    );
    expect(rankTasks([one], now), hasLength(1));
    expect(rankTasks([one.copyWith(done: true)], now), isEmpty);
  });
}
