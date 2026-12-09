import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_calendar/services/db.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Map<String, dynamic> ev(int id, String title) => {
      'id': id,
      'title': title,
      'start': '2026-12-10T09:00:00.000',
      'end': '2026-12-10T10:00:00.000',
    };

// Needs the native sqlite3 library (installed on most Linux/macOS dev
// machines and CI images). It uses a real SQLite file in a temp folder.
void main() {
  late Directory dir;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('gc_db_test');
    await databaseFactory.setDatabasesPath(dir.path);
    await Db.instance.resetForTest();
  });

  tearDown(() async {
    await Db.instance.resetForTest();
    await dir.delete(recursive: true);
  });

  Future<SharedPreferences> prefs(Map<String, Object> v) async {
    SharedPreferences.setMockInitialValues(v);
    return SharedPreferences.getInstance();
  }

  test('clean legacy data is migrated, counted, then removed', () async {
    final p = await prefs({
      'events_v2': jsonEncode([ev(1, 'A'), ev(2, 'B')]),
      'events_next_id': 3,
    });
    await Db.instance.open();
    final rows = await Db.instance.all('events');
    expect(rows.map((e) => e['id']), unorderedEquals([1, 2]));
    expect(await Db.instance.getInt('events_next', 0), 3);
    expect(p.containsKey('events_v2'), isFalse);
  });

  test('CORRUPT JSON never causes data loss: the old value is kept', () async {
    final p = await prefs({'events_v2': '[{"id":1,"title":"A"', 'notes_v1': '[]'});
    await Db.instance.open();
    expect(await Db.instance.all('events'), isEmpty);
    expect(p.getString('events_v2'), '[{"id":1,"title":"A"',
        reason: 'unreadable legacy data must stay in SharedPreferences');
  });

  test('a bad record among good ones: good rows migrate, the source is kept',
      () async {
    final p = await prefs({
      'events_v2': jsonEncode([ev(1, 'A'), 'garbage', ev(2, 'B')]),
    });
    await Db.instance.open();
    expect((await Db.instance.all('events')).length, 2);
    expect(p.containsKey('events_v2'), isTrue,
        reason: 'not everything was migrated, so the original must remain');
  });

  test('existing database rows are never overwritten by a retry', () async {
    await prefs({});
    await Db.instance.open();
    await Db.instance.put('events', 1, ev(1, 'edited in new db'));
    // Simulate an interrupted earlier migration: flag missing, prefs still there.
    final db = await Db.instance.database;
    await db.delete('meta', where: 'k = ?', whereArgs: ['migrated']);
    final p = await prefs({'events_v2': jsonEncode([ev(1, 'old'), ev(2, 'B')])});
    await Db.instance.resetForTest();
    await Db.instance.open();
    final rows = {
      for (final r in await Db.instance.all('events')) r['id'] as int: r['title']
    };
    expect(rows[1], 'edited in new db');
    expect(rows[2], 'B');
    expect(p.containsKey('events_v2'), isFalse);
  });

  test('migration runs once: a second open does not re-import', () async {
    await prefs({'events_v2': jsonEncode([ev(1, 'A')])});
    await Db.instance.open();
    await Db.instance.delete('events', 1);
    await Db.instance.resetForTest();
    await prefs({'events_v2': jsonEncode([ev(1, 'A')])});
    await Db.instance.open();
    expect(await Db.instance.all('events'), isEmpty);
  });

  test('replaceAll is atomic: a failing restore leaves old data intact',
      () async {
    await prefs({});
    await Db.instance.open();
    await Db.instance.put('events', 1, ev(1, 'keep me'));
    // An unserialisable value makes the transaction fail midway.
    final Map<String, Map<int, Map<String, dynamic>>> bad = {
      'events': {
        5: {'id': 5, 'x': Object()}
      }
    };
    await expectLater(Db.instance.replaceAll(bad, {}), throwsA(anything));
    final rows = await Db.instance.all('events');
    expect(rows.map((e) => e['title']), ['keep me']);
  });

  test('integrity report counts unreadable rows and dangling links', () async {
    await prefs({});
    await Db.instance.open();
    final db = await Db.instance.database;
    await db.insert('events', {'id': 9, 'json': '{broken'});
    await Db.instance.put('notes', 1, {
      'id': 1,
      'eventIds': [404],
    });
    final r = await Db.instance.integrityReport();
    expect(r.ok, isFalse);
    expect(r.unreadableRows['events'], 1);
    expect(r.issues.single, contains('missing event 404'));
  });
}
