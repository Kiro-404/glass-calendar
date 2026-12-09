import 'package:flutter_test/flutter_test.dart';
import 'package:glass_calendar/models/cal_event.dart';
import 'package:glass_calendar/services/import_dedup.dart';

CalEvent ev(String t, DateTime s, {Repeat r = Repeat.none}) => CalEvent(
    id: 1, title: t, start: s, end: s.add(const Duration(hours: 1)), repeat: r);

void main() {
  final mon = DateTime(2026, 12, 7, 9);
  test('same title and start is a duplicate (case/space insensitive)', () {
    expect(importIsDuplicate([ev('Math ', mon)], ev('math', mon)), isTrue);
  });
  test('different time is not', () {
    expect(importIsDuplicate([ev('Math', mon)], ev('Math', mon.add(const Duration(hours: 1)))), isFalse);
  });
  test('weekly slot match ignores which week', () {
    final a = ev('Lab', mon, r: Repeat.weekly);
    final b = ev('Lab', mon.add(const Duration(days: 14)), r: Repeat.weekly);
    expect(importIsDuplicate([a], b), isTrue);
  });
  test('different weekday weekly is not a duplicate', () {
    final a = ev('Lab', mon, r: Repeat.weekly);
    final b = ev('Lab', mon.add(const Duration(days: 1)), r: Repeat.weekly);
    expect(importIsDuplicate([a], b), isFalse);
  });
}
