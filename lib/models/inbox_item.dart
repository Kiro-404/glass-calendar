enum InboxKind { text, image, pdf, voice, document }

enum InboxStatus { fresh, processed, dismissed }

/// What the AI (or the person) proposes to turn an inbox item into.
/// Nothing is saved until the person approves it in the review sheet.
enum SuggestionType { event, task, note, studyReminder, courseAttachment }

class InboxSuggestion {
  final SuggestionType type;
  final String title;

  /// Free text detail (note body, reminder text...).
  final String body;

  /// yyyy-MM-dd and HH:mm, both optional.
  final String? date;
  final String? time;

  /// "exam", "assignment", "lesson", "general" for events/tasks.
  final String? category;

  /// Matching course title suggested by the AI (resolved to an id on review).
  final String? courseTitle;

  const InboxSuggestion({
    required this.type,
    required this.title,
    this.body = '',
    this.date,
    this.time,
    this.category,
    this.courseTitle,
  });

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'title': title,
        'body': body,
        'date': date,
        'time': time,
        'category': category,
        'courseTitle': courseTitle,
      };

  factory InboxSuggestion.fromJson(Map<String, dynamic> j) => InboxSuggestion(
        type: SuggestionType.values.firstWhere(
          (t) => t.name == j['type'],
          orElse: () => SuggestionType.note,
        ),
        title: (j['title'] as String?) ?? '',
        body: (j['body'] as String?) ?? '',
        date: j['date'] as String?,
        time: j['time'] as String?,
        category: j['category'] as String?,
        courseTitle: j['courseTitle'] as String?,
      );
}

/// Something captured quickly (text, photo, PDF, voice note, document) that
/// has not been filed yet.
class InboxItem {
  final int id;
  final InboxKind kind;
  final String text;

  /// Local copy of the captured file (app folder), if any.
  final String? filePath;
  final String? mime;
  final DateTime createdAt;
  final InboxStatus status;
  final List<InboxSuggestion> suggestions;

  const InboxItem({
    required this.id,
    required this.kind,
    this.text = '',
    this.filePath,
    this.mime,
    required this.createdAt,
    this.status = InboxStatus.fresh,
    this.suggestions = const [],
  });

  InboxItem copyWith({
    String? text,
    InboxStatus? status,
    List<InboxSuggestion>? suggestions,
  }) =>
      InboxItem(
        id: id,
        kind: kind,
        text: text ?? this.text,
        filePath: filePath,
        mime: mime,
        createdAt: createdAt,
        status: status ?? this.status,
        suggestions: suggestions ?? this.suggestions,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'text': text,
        'filePath': filePath,
        'mime': mime,
        'createdAt': createdAt.toIso8601String(),
        'status': status.name,
        'suggestions': [for (final s in suggestions) s.toJson()],
      };

  factory InboxItem.fromJson(Map<String, dynamic> j) => InboxItem(
        id: (j['id'] as num).toInt(),
        kind: InboxKind.values.firstWhere((k) => k.name == j['kind'],
            orElse: () => InboxKind.text),
        text: (j['text'] as String?) ?? '',
        filePath: j['filePath'] as String?,
        mime: j['mime'] as String?,
        createdAt: DateTime.parse(j['createdAt'] as String),
        status: InboxStatus.values.firstWhere((s) => s.name == j['status'],
            orElse: () => InboxStatus.fresh),
        suggestions: ((j['suggestions'] as List?) ?? const [])
            .map((e) => InboxSuggestion.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}
