class Note {
  final int id;
  final String title;
  final String body;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Events (exams, assignments, classes...) this note belongs to.
  final List<int> eventIds;

  /// The course this note belongs to. null = none.
  final int? courseId;

  /// High-yield: something that will show up in an exam, a deadline, etc.
  final bool important;

  /// True once the user edits the links by hand; the AI then leaves them alone.
  final bool lockLinks;

  /// AI-written one-liner: what to remember and why it matters.
  final String? summary;
  final List<String> keyPoints;

  const Note({
    required this.id,
    this.title = '',
    required this.body,
    required this.createdAt,
    required this.updatedAt,
    this.eventIds = const [],
    this.courseId,
    this.important = false,
    this.lockLinks = false,
    this.summary,
    this.keyPoints = const [],
  });

  bool get hasSummary => (summary ?? '').trim().isNotEmpty;

  String get displayTitle {
    final t = title.trim();
    if (t.isNotEmpty) return t;
    final first = body.trim().split('\n').first.trim();
    if (first.isEmpty) return 'Untitled';
    return first.length > 60 ? '${first.substring(0, 60)}…' : first;
  }

  /// What to show as the "remember this" line.
  String get gist => hasSummary ? summary!.trim() : displayTitle;

  Note copyWith({
    String? title,
    String? body,
    DateTime? updatedAt,
    List<int>? eventIds,
    int? courseId,
    bool clearCourse = false,
    bool? important,
    bool? lockLinks,
    String? summary,
    List<String>? keyPoints,
  }) =>
      Note(
        id: id,
        title: title ?? this.title,
        body: body ?? this.body,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        eventIds: eventIds ?? this.eventIds,
        courseId: clearCourse ? null : (courseId ?? this.courseId),
        important: important ?? this.important,
        lockLinks: lockLinks ?? this.lockLinks,
        summary: summary ?? this.summary,
        keyPoints: keyPoints ?? this.keyPoints,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'eventIds': eventIds,
        'courseId': courseId,
        'important': important,
        'lockLinks': lockLinks,
        'summary': summary,
        'keyPoints': keyPoints,
      };

  factory Note.fromJson(Map<String, dynamic> j) => Note(
        id: (j['id'] as num).toInt(),
        title: (j['title'] as String?) ?? '',
        body: (j['body'] as String?) ?? '',
        createdAt: DateTime.parse(j['createdAt'] as String),
        updatedAt: DateTime.parse(j['updatedAt'] as String),
        eventIds: ((j['eventIds'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        courseId: (j['courseId'] as num?)?.toInt(),
        important: j['important'] == true,
        lockLinks: j['lockLinks'] == true,
        summary: j['summary'] as String?,
        keyPoints: ((j['keyPoints'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
}
