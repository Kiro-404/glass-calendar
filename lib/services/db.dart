import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

/// Result of [Db.integrityReport].
class IntegrityReport {
  /// Rows whose JSON cannot be read, per table.
  final Map<String, int> unreadableRows;

  /// Human-readable problems (dangling links between records).
  final List<String> issues;
  const IntegrityReport(this.unreadableRows, this.issues);

  bool get ok => issues.isEmpty && unreadableRows.values.every((n) => n == 0);
}

/// One small SQLite database. Every record is a JSON row, so saving one
/// change writes one row instead of re-saving a whole list.
class Db {
  Db._();
  static final Db instance = Db._();

  /// Schema history (see docs/DATABASE.md):
  ///  1: events, notes, alarms, cards, focus, meta
  ///  2: + courses, semesters, inbox
  static const int schemaVersion = 2;

  static const tables = [
    'events',
    'notes',
    'alarms',
    'cards',
    'focus',
    'courses',
    'semesters',
    'inbox',
  ];
  Database? _db;

  Future<Database> get database async => _db ??= await _open();

  Future<void> open() async {
    await database;
  }

  /// Closes the connection so the next access reopens (and re-runs the
  /// migration check). For tests.
  @visibleForTesting
  Future<void> resetForTest() async {
    await _db?.close();
    _db = null;
  }

  /// Scans every table without changing anything: unreadable rows are
  /// counted (never silently dropped) and links between records are checked
  /// (note -> event, flashcard -> note, focus entry -> event).
  Future<IntegrityReport> integrityReport() async {
    final db = await database;
    final unreadable = <String, int>{};
    final decoded = <String, Map<int, Map<String, dynamic>>>{};
    for (final t in tables) {
      var bad = 0;
      final rows = <int, Map<String, dynamic>>{};
      for (final r in await db.query(t)) {
        try {
          rows[r['id'] as int] =
              Map<String, dynamic>.from(jsonDecode(r['json'] as String) as Map);
        } catch (_) {
          bad++;
        }
      }
      unreadable[t] = bad;
      decoded[t] = rows;
    }
    final issues = <String>[];
    final events = decoded['events']!.keys.toSet();
    final notes = decoded['notes']!.keys.toSet();
    decoded['notes']!.forEach((id, j) {
      for (final e in (j['eventIds'] as List?) ?? const []) {
        if (e is num && !events.contains(e.toInt())) {
          issues.add('note $id links to missing event ${e.toInt()}');
        }
      }
    });
    decoded['cards']!.forEach((id, j) {
      final n = j['noteId'];
      if (n is num && !notes.contains(n.toInt())) {
        issues.add('flashcard $id links to missing note ${n.toInt()}');
      }
    });
    decoded['focus']!.forEach((id, j) {
      final e = j['eventId'];
      if (e is num && !events.contains(e.toInt())) {
        issues.add('focus entry $id links to missing event ${e.toInt()}');
      }
    });
    final courses = decoded['courses']!.keys.toSet();
    final semesters = decoded['semesters']!.keys.toSet();
    void checkCourse(String what, int id, Object? c) {
      if (c is num && !courses.contains(c.toInt())) {
        issues.add('$what $id links to missing course ${c.toInt()}');
      }
    }
    decoded['events']!.forEach((id, j) => checkCourse('event', id, j['courseId']));
    decoded['notes']!.forEach((id, j) => checkCourse('note', id, j['courseId']));
    decoded['courses']!.forEach((id, j) {
      final sId = j['semesterId'];
      if (sId is num && !semesters.contains(sId.toInt())) {
        issues.add('course $id links to missing semester ${sId.toInt()}');
      }
    });
    return IntegrityReport(unreadable, issues);
  }

  Future<Database> _open() async {
    final dir = await getDatabasesPath();
    final db = await openDatabase(
      p.join(dir, 'glass_calendar.db'),
      version: schemaVersion,
      onCreate: (db, v) async {
        for (final t in tables) {
          await db.execute(
              'CREATE TABLE $t (id INTEGER PRIMARY KEY, json TEXT NOT NULL)');
        }
        await db.execute('CREATE TABLE meta (k TEXT PRIMARY KEY, v TEXT)');
      },
      // Upgrades only ADD tables; existing rows are never touched.
      onUpgrade: (db, from, to) async {
        if (from < 2) {
          for (final t in const ['courses', 'semesters', 'inbox']) {
            await db.execute(
                'CREATE TABLE IF NOT EXISTS $t (id INTEGER PRIMARY KEY, json TEXT NOT NULL)');
          }
        }
      },
    );
    await _migrateFromPrefs(db);
    return db;
  }

  /// Older builds kept everything as one JSON blob in SharedPreferences.
  ///
  /// Safety rules:
  /// * everything is parsed first, with no side effects;
  /// * all inserts + the "migrated" flag happen in ONE transaction, and the
  ///   row counts are verified before it commits;
  /// * the old SharedPreferences keys are removed only after the commit, and
  ///   only for sources that were migrated completely (no skipped records);
  /// * existing rows are never overwritten (ConflictAlgorithm.ignore).
  /// Any failure leaves the old data untouched and is logged, never swallowed.
  Future<void> _migrateFromPrefs(Database db) async {
    final done = await db.query('meta', where: 'k = ?', whereArgs: ['migrated']);
    if (done.isNotEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      const specs = [
        ['events', 'events_v2', 'events_next_id', 'events_next'],
        ['notes', 'notes_v1', 'notes_next_id', 'notes_next'],
        ['alarms', 'alarms_v1', 'alarms_next_id', 'alarms_next'],
      ];

      // 1) Parse everything first.
      final rowsByTable = <String, Map<int, String>>{};
      final removable = <String>[];
      for (final s in specs) {
        final table = s[0], key = s[1], nextKey = s[2];
        final raw = prefs.getString(key);
        var clean = true;
        final rows = <int, String>{};
        if (raw != null) {
          try {
            final list = jsonDecode(raw) as List;
            for (final e in list) {
              try {
                final m = Map<String, dynamic>.from(e as Map);
                rows[(m['id'] as num).toInt()] = jsonEncode(m);
              } catch (err) {
                clean = false;
                debugPrint('Migration: skipped a bad $table record: $err');
              }
            }
          } catch (err) {
            clean = false;
            debugPrint('Migration: could not decode $key: $err');
          }
        }
        rowsByTable[table] = rows;
        // Keep the legacy value whenever anything could not be migrated.
        if (clean) {
          if (raw != null) removable.add(key);
          if (prefs.containsKey(nextKey)) removable.add(nextKey);
        }
      }

      // 2) One transaction: insert, verify, set the flag.
      await db.transaction((txn) async {
        for (final s in specs) {
          final table = s[0], nextKey = s[2], metaKey = s[3];
          final rows = rowsByTable[table]!;
          for (final e in rows.entries) {
            await txn.insert(table, {'id': e.key, 'json': e.value},
                conflictAlgorithm: ConflictAlgorithm.ignore);
          }
          if (rows.isNotEmpty) {
            final found = Sqflite.firstIntValue(await txn.rawQuery(
                'SELECT COUNT(*) FROM $table WHERE id IN (${rows.keys.join(',')})'));
            if (found != rows.length) {
              throw StateError(
                  'Migration verify failed for $table: $found/${rows.length}');
            }
          }
          final next = prefs.getInt(nextKey);
          if (next != null) {
            final cur = await txn.query('meta', where: 'k = ?', whereArgs: [metaKey]);
            final curVal =
                cur.isEmpty ? 0 : (int.tryParse('${cur.first['v']}') ?? 0);
            if (next > curVal) {
              await txn.insert('meta', {'k': metaKey, 'v': '$next'},
                  conflictAlgorithm: ConflictAlgorithm.replace);
            }
          }
        }
        await txn.insert('meta', {'k': 'migrated', 'v': '1'},
            conflictAlgorithm: ConflictAlgorithm.replace);
      });

      // 3) Only now is it safe to drop the old copies.
      for (final k in removable) {
        await prefs.remove(k);
      }
    } catch (e, st) {
      // Old data is still in SharedPreferences; migration retries next launch.
      debugPrint('Migration from SharedPreferences failed: $e\n$st');
    }
  }

  Future<List<Map<String, dynamic>>> all(String table) async {
    final db = await database;
    final rows = await db.query(table);
    final out = <Map<String, dynamic>>[];
    for (final r in rows) {
      try {
        out.add(Map<String, dynamic>.from(jsonDecode(r['json'] as String) as Map));
      } catch (e) {
        debugPrint('Db.all($table): unreadable row id=${r['id']}: $e');
      }
    }
    return out;
  }

  Future<void> put(String table, int id, Map<String, dynamic> json) async {
    final db = await database;
    await db.insert(table, {'id': id, 'json': jsonEncode(json)},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> putMany(String table, Map<int, Map<String, dynamic>> rows) async {
    final db = await database;
    final batch = db.batch();
    rows.forEach((id, json) {
      batch.insert(table, {'id': id, 'json': jsonEncode(json)},
          conflictAlgorithm: ConflictAlgorithm.replace);
    });
    await batch.commit(noResult: true);
  }

  /// Atomically replaces the content of every table (and the next-id
  /// counters) in a single transaction. If anything fails, nothing changes.
  Future<void> replaceAll(
    Map<String, Map<int, Map<String, dynamic>>> data,
    Map<String, int> nextIds,
  ) async {
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final t in tables) {
        batch.delete(t);
        (data[t] ?? const {}).forEach((id, json) {
          batch.insert(t, {'id': id, 'json': jsonEncode(json)},
              conflictAlgorithm: ConflictAlgorithm.replace);
        });
      }
      nextIds.forEach((k, v) {
        batch.insert('meta', {'k': k, 'v': '$v'},
            conflictAlgorithm: ConflictAlgorithm.replace);
      });
      await batch.commit(noResult: true);
    });
  }

  Future<void> delete(String table, int id) async {
    final db = await database;
    await db.delete(table, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clear(String table) async {
    final db = await database;
    await db.delete(table);
  }

  Future<int> getInt(String key, int fallback) async {
    final db = await database;
    final rows = await db.query('meta', where: 'k = ?', whereArgs: [key]);
    if (rows.isEmpty) return fallback;
    return int.tryParse('${rows.first['v']}') ?? fallback;
  }

  Future<void> setInt(String key, int value) async {
    final db = await database;
    await db.insert('meta', {'k': key, 'v': '$value'},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Used by the notification "Done" button, possibly from a background isolate.
  Future<void> markEventDone(int id) async {
    final db = await database;
    final rows = await db.query('events', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return;
    final j = Map<String, dynamic>.from(jsonDecode(rows.first['json'] as String) as Map);
    final now = DateTime.now();
    if ((j['repeat'] ?? 'none') != 'none') {
      // Repeating item: mark only today's occurrence.
      final key =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final set = {...((j['doneDates'] as List?) ?? const []).map((e) => '$e'), key};
      final list = set.toList()..sort();
      j['doneDates'] = list.length > 400 ? list.sublist(list.length - 400) : list;
    } else {
      j['done'] = true;
      j['doneAt'] = now.toIso8601String();
    }
    await db.update('events', {'json': jsonEncode(j)},
        where: 'id = ?', whereArgs: [id]);
  }
}
