import 'package:flutter_test/flutter_test.dart';
import 'package:glass_calendar/models/cal_event.dart';
import 'package:glass_calendar/services/ics.dart';
import 'package:timezone/data/latest.dart' as tzdata;

String vcal(String body) =>
    'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\n$body\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n';

void main() {
  setUpAll(tzdata.initializeTimeZones);
  var id = 0;
  int newId() => ++id;
  final now = DateTime(2026, 1, 1);

  test('TZID is honoured (Asia/Kuwait = UTC+3)', () {
    final ev = Ics.parse(
        vcal('SUMMARY:Lecture\r\nDTSTART;TZID=Asia/Kuwait:20261210T100000\r\n'
            'DTEND;TZID=Asia/Kuwait:20261210T113000'),
        newId: newId,
        now: now);
    expect(ev, hasLength(1));
    expect(ev.first.start.toUtc(), DateTime.utc(2026, 12, 10, 7));
    expect(Ics.lastUnknownTimeZone, 0);
  });

  test('unknown TZID falls back to local time and is counted', () {
    Ics.parse(
        vcal('SUMMARY:X\r\nDTSTART;TZID=Not/AZone:20261210T100000'),
        newId: newId,
        now: now);
    expect(Ics.lastUnknownTimeZone, 1);
  });

  test('all-day events keep allDay and export as DATE', () {
    final ev = Ics.parse(vcal('SUMMARY:Holiday\r\nDTSTART;VALUE=DATE:20261210'),
        newId: newId, now: now);
    expect(ev.first.allDay, isTrue);
    final out = Ics.export(ev);
    expect(out, contains('DTSTART;VALUE=DATE:20261210'));
  });

  test('unsupported RRULE parts are reported, not silently dropped', () {
    // "2nd Tuesday of the month" cannot be represented.
    Ics.parse(
        vcal('SUMMARY:Club\r\nDTSTART:20261208T100000\r\nRRULE:FREQ=MONTHLY;BYDAY=2TU'),
        newId: newId,
        now: now);
    expect(Ics.lastLostRecurrence, 1);
    // Hourly rules, and EXDATE exceptions, are reported too.
    Ics.parse(vcal('SUMMARY:X\r\nDTSTART:20261210T100000\r\nRRULE:FREQ=HOURLY'),
        newId: newId, now: now);
    expect(Ics.lastLostRecurrence, 1);
    Ics.parse(
        vcal('SUMMARY:X\r\nDTSTART:20261210T100000\r\nRRULE:FREQ=WEEKLY\r\nEXDATE:20261217T100000'),
        newId: newId,
        now: now);
    expect(Ics.lastLostRecurrence, 1);
    final ok = Ics.parse(
        vcal('SUMMARY:Gym\r\nDTSTART:20261210T100000\r\nRRULE:FREQ=WEEKLY'),
        newId: newId,
        now: now);
    expect(Ics.lastLostRecurrence, 0);
    expect(ok.first.repeat, Repeat.weekly);
  });

  test('INTERVAL, BYDAY and UNTIL are now supported without warnings', () {
    final ev = Ics.parse(
        vcal('SUMMARY:Lab\r\nDTSTART:20261207T100000\r\n' // a Monday
            'RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE;UNTIL=20270105T000000Z'),
        newId: newId,
        now: now);
    expect(Ics.lastLostRecurrence, 0);
    final e = ev.first;
    expect(e.repeat, Repeat.weekly);
    expect(e.interval, 2);
    expect(e.weekdays, [1, 3]);
    expect(e.occursOn(DateTime(2026, 12, 7)), isTrue); // Mon, week 0
    expect(e.occursOn(DateTime(2026, 12, 9)), isTrue); // Wed, week 0
    expect(e.occursOn(DateTime(2026, 12, 14)), isFalse); // week 1 skipped
    expect(e.occursOn(DateTime(2026, 12, 21)), isTrue); // week 2
    expect(e.occursOn(DateTime(2027, 1, 18)), isFalse); // after UNTIL
  });

  test('COUNT becomes an end date', () {
    final ev = Ics.parse(
        vcal('SUMMARY:Daily\r\nDTSTART:20261201T080000\r\nRRULE:FREQ=DAILY;COUNT=3'),
        newId: newId,
        now: now);
    final e = ev.first;
    expect(e.occursOn(DateTime(2026, 12, 3)), isTrue);
    expect(e.occursOn(DateTime(2026, 12, 4)), isFalse);
    expect(Ics.lastLostRecurrence, 0);
  });

  test('all-day events stay at midnight (never 09:00) with a DATE-based span', () {
    final ev = Ics.parse(
        vcal('SUMMARY:Break\r\nDTSTART;VALUE=DATE:20261210\r\nDTEND;VALUE=DATE:20261213'),
        newId: newId,
        now: now);
    expect(ev.first.start, DateTime(2026, 12, 10));
    expect(ev.first.end, DateTime(2026, 12, 13));
    final out = Ics.export(ev);
    expect(out, contains('DTSTART;VALUE=DATE:20261210'));
    expect(out, contains('DTEND;VALUE=DATE:20261213'));
  });

  test('export then import keeps the whole recurrence rule', () {
    final src = CalEvent(
      id: 1,
      title: 'Seminar',
      start: DateTime(2026, 12, 7, 10),
      end: DateTime(2026, 12, 7, 11),
      repeat: Repeat.weekly,
      interval: 2,
      weekdays: const [1, 3],
      until: DateTime(2027, 2, 1),
    );
    final text = Ics.export([src]);
    expect(text, contains('RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE;UNTIL=20270201T235959'));
    final back = Ics.parse(text, newId: newId, now: now).single;
    expect(Ics.lastLostRecurrence, 0);
    expect(back.repeat, Repeat.weekly);
    expect(back.interval, 2);
    expect(back.weekdays, [1, 3]);
    expect(back.until, DateTime(2027, 2, 1));
  });

  test('monthly and yearly rules round-trip', () {
    for (final r in [Repeat.monthly, Repeat.yearly, Repeat.daily]) {
      final src = CalEvent(
          id: 2,
          title: 'R',
          start: DateTime(2026, 12, 7, 10),
          end: DateTime(2026, 12, 7, 11),
          repeat: r);
      final back = Ics.parse(Ics.export([src]), newId: newId, now: now).single;
      expect(back.repeat, r);
    }
  });

  test('allDay survives toJson/fromJson and old data defaults to false', () {
    final e = CalEvent(
        id: 1,
        title: 'a',
        start: DateTime(2026, 1, 1, 9),
        end: DateTime(2026, 1, 1, 10),
        allDay: true);
    expect(CalEvent.fromJson(e.toJson()).allDay, isTrue);
    final j = e.toJson()..remove('allDay');
    expect(CalEvent.fromJson(j).allDay, isFalse);
  });
}
