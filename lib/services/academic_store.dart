import 'package:flutter/foundation.dart';
import '../models/course.dart';
import 'db.dart';
import 'event_store.dart';
import 'note_store.dart';

/// Courses and semesters (the academic structure). Local SQLite only.
class AcademicStore extends ChangeNotifier {
  AcademicStore._();
  static final AcademicStore instance = AcademicStore._();

  final List<Semester> _semesters = [];
  final List<Course> _courses = [];
  int _nextSemesterId = 1;
  int _nextCourseId = 1;

  /// Newest semester first.
  List<Semester> get semesters {
    final l = List<Semester>.from(_semesters);
    l.sort((a, b) => b.start.compareTo(a.start));
    return l;
  }

  List<Course> get courses {
    final l = List<Course>.from(_courses);
    l.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return l;
  }

  int newSemesterId() => _nextSemesterId++;
  int newCourseId() => _nextCourseId++;

  Course? courseById(int? id) {
    if (id == null) return null;
    for (final c in _courses) {
      if (c.id == id) return c;
    }
    return null;
  }

  Semester? semesterById(int? id) {
    if (id == null) return null;
    for (final s in _semesters) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// Courses of one semester; pass null for courses without a semester.
  List<Course> coursesIn(int? semesterId, {bool includeArchived = false}) =>
      courses
          .where((c) => c.semesterId == semesterId && (includeArchived || !c.archived))
          .toList();

  /// The semester that contains [now], or the next one that starts, or the
  /// most recent one.
  Semester? currentSemester(DateTime now) {
    final list = semesters;
    for (final s in list) {
      if (s.containsDay(now)) return s;
    }
    final upcoming = list.where((s) => s.start.isAfter(now)).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    if (upcoming.isNotEmpty) return upcoming.first;
    return list.isEmpty ? null : list.first;
  }

  Future<void> load() async {
    try {
      _nextSemesterId = await Db.instance.getInt('semesters_next', 1);
      _nextCourseId = await Db.instance.getInt('courses_next', 1);
      _semesters
        ..clear()
        ..addAll((await Db.instance.all('semesters')).map(Semester.fromJson));
      _courses
        ..clear()
        ..addAll((await Db.instance.all('courses')).map(Course.fromJson));
      final maxS = _semesters.fold<int>(0, (m, e) => e.id > m ? e.id : m);
      final maxC = _courses.fold<int>(0, (m, e) => e.id > m ? e.id : m);
      if (_nextSemesterId <= maxS) _nextSemesterId = maxS + 1;
      if (_nextCourseId <= maxC) _nextCourseId = maxC + 1;
    } catch (e) {
      debugPrint('Could not read courses: $e');
    }
    notifyListeners();
  }

  Future<void> upsertSemester(Semester s) async {
    final i = _semesters.indexWhere((x) => x.id == s.id);
    if (i < 0) {
      _semesters.add(s);
    } else {
      _semesters[i] = s;
    }
    notifyListeners();
    await Db.instance.put('semesters', s.id, s.toJson());
    await Db.instance.setInt('semesters_next', _nextSemesterId);
  }

  /// Removing a semester keeps its courses (they become "no semester").
  Future<void> removeSemester(int id) async {
    _semesters.removeWhere((s) => s.id == id);
    for (final c in List<Course>.from(_courses)) {
      if (c.semesterId == id) await upsertCourse(c.copyWith(clearSemester: true));
    }
    notifyListeners();
    await Db.instance.delete('semesters', id);
  }

  Future<void> upsertCourse(Course c) async {
    final i = _courses.indexWhere((x) => x.id == c.id);
    if (i < 0) {
      _courses.add(c);
    } else {
      _courses[i] = c;
    }
    notifyListeners();
    await Db.instance.put('courses', c.id, c.toJson());
    await Db.instance.setInt('courses_next', _nextCourseId);
  }

  /// Deleting a course never deletes the person's events or notes: they just
  /// stop being linked to it.
  Future<void> removeCourse(int id) async {
    _courses.removeWhere((c) => c.id == id);
    notifyListeners();
    await Db.instance.delete('courses', id);
    for (final e in EventStore.instance.all.where((e) => e.courseId == id)) {
      await EventStore.instance.update(e.copyWith(clearCourse: true));
    }
    for (final n in NoteStore.instance.all.where((n) => n.courseId == id)) {
      await NoteStore.instance.upsert(n.copyWith(clearCourse: true));
    }
  }

  /// Finds a course by (case-insensitive) title, so AI-suggested names can be
  /// matched to what already exists.
  Course? findByTitle(String? title) {
    final t = (title ?? '').trim().toLowerCase();
    if (t.isEmpty) return null;
    for (final c in _courses) {
      final ct = c.title.trim().toLowerCase();
      if (ct == t || ct.contains(t) || t.contains(ct)) return c;
    }
    return null;
  }
}
