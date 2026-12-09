/// A school term, e.g. "Fall 2026". Courses belong to at most one semester.
class Semester {
  final int id;
  final String title;
  final DateTime start;
  final DateTime end;

  /// Free text such as "2026/2027".
  final String academicYear;

  const Semester({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    this.academicYear = '',
  });

  /// Whole days count: both [start] and [end] are inside the semester.
  bool containsDay(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    return !day.isBefore(DateTime(start.year, start.month, start.day)) &&
        !day.isAfter(DateTime(end.year, end.month, end.day));
  }

  /// 0..1 through the semester (clamped).
  double progressAt(DateTime now) {
    final total = end.difference(start).inMinutes;
    if (total <= 0) return 1;
    return (now.difference(start).inMinutes / total).clamp(0.0, 1.0);
  }

  Semester copyWith({
    String? title,
    DateTime? start,
    DateTime? end,
    String? academicYear,
  }) =>
      Semester(
        id: id,
        title: title ?? this.title,
        start: start ?? this.start,
        end: end ?? this.end,
        academicYear: academicYear ?? this.academicYear,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
        'academicYear': academicYear,
      };

  factory Semester.fromJson(Map<String, dynamic> j) => Semester(
        id: (j['id'] as num).toInt(),
        title: (j['title'] as String?) ?? '',
        start: DateTime.parse(j['start'] as String),
        end: DateTime.parse(j['end'] as String),
        academicYear: (j['academicYear'] as String?) ?? '',
      );
}

/// A file the person attached to a course (stored in the app's own folder).
class CourseAttachment {
  final String name;
  final String path;
  final String mime;
  final DateTime addedAt;
  const CourseAttachment({
    required this.name,
    required this.path,
    this.mime = '',
    required this.addedAt,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'path': path,
        'mime': mime,
        'addedAt': addedAt.toIso8601String(),
      };

  factory CourseAttachment.fromJson(Map<String, dynamic> j) => CourseAttachment(
        name: (j['name'] as String?) ?? '',
        path: (j['path'] as String?) ?? '',
        mime: (j['mime'] as String?) ?? '',
        addedAt: DateTime.tryParse('${j['addedAt']}') ?? DateTime.now(),
      );
}

/// A course (subject). Its lectures, exams, assignments, notes and study
/// sessions are linked by id: events and notes carry a `courseId`.
class Course {
  final int id;
  final String title;
  final String description;
  final String instructor;

  /// ARGB colour value shown on the course's items.
  final int colorValue;
  final int? semesterId;

  /// 1 = normal, 2 = important, 3 = critical. Used by the study planner to
  /// give more time to the courses that matter most.
  final int importance;
  final List<CourseAttachment> attachments;
  final bool archived;
  final DateTime createdAt;

  const Course({
    required this.id,
    required this.title,
    this.description = '',
    this.instructor = '',
    this.colorValue = 0xFF5B73F0,
    this.semesterId,
    this.importance = 1,
    this.attachments = const [],
    this.archived = false,
    required this.createdAt,
  });

  Course copyWith({
    String? title,
    String? description,
    String? instructor,
    int? colorValue,
    int? semesterId,
    bool clearSemester = false,
    int? importance,
    List<CourseAttachment>? attachments,
    bool? archived,
  }) =>
      Course(
        id: id,
        title: title ?? this.title,
        description: description ?? this.description,
        instructor: instructor ?? this.instructor,
        colorValue: colorValue ?? this.colorValue,
        semesterId: clearSemester ? null : (semesterId ?? this.semesterId),
        importance: importance ?? this.importance,
        attachments: attachments ?? this.attachments,
        archived: archived ?? this.archived,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'instructor': instructor,
        'color': colorValue,
        'semesterId': semesterId,
        'importance': importance,
        'attachments': [for (final a in attachments) a.toJson()],
        'archived': archived,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Course.fromJson(Map<String, dynamic> j) => Course(
        id: (j['id'] as num).toInt(),
        title: (j['title'] as String?) ?? '',
        description: (j['description'] as String?) ?? '',
        instructor: (j['instructor'] as String?) ?? '',
        colorValue: (j['color'] as num?)?.toInt() ?? 0xFF5B73F0,
        semesterId: (j['semesterId'] as num?)?.toInt(),
        importance: ((j['importance'] as num?)?.toInt() ?? 1).clamp(1, 3),
        attachments: ((j['attachments'] as List?) ?? const [])
            .map((e) => CourseAttachment.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        archived: j['archived'] == true,
        createdAt: DateTime.tryParse('${j['createdAt']}') ?? DateTime.now(),
      );
}
