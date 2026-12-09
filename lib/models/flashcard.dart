class Flashcard {
  final int id;
  final int noteId;
  final String q;
  final String a;

  /// Leitner box 0..4. Wrong answers go back to box 0.
  final int box;
  final DateTime due;
  final int reviews;
  final DateTime createdAt;

  static const intervalsDays = [0, 1, 3, 7, 14];

  const Flashcard({
    required this.id,
    required this.noteId,
    required this.q,
    required this.a,
    this.box = 0,
    required this.due,
    this.reviews = 0,
    required this.createdAt,
  });

  /// Due today or earlier.
  bool isDue(DateTime now) =>
      due.isBefore(DateTime(now.year, now.month, now.day + 1));

  Flashcard answered(bool correct, DateTime now) {
    final nb = correct ? (box + 1 > 4 ? 4 : box + 1) : 0;
    final nextDue = correct
        ? DateTime(now.year, now.month, now.day + intervalsDays[nb])
        : now;
    return Flashcard(
      id: id,
      noteId: noteId,
      q: q,
      a: a,
      box: nb,
      due: nextDue,
      reviews: reviews + 1,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'noteId': noteId,
        'q': q,
        'a': a,
        'box': box,
        'due': due.toIso8601String(),
        'reviews': reviews,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Flashcard.fromJson(Map<String, dynamic> j) => Flashcard(
        id: (j['id'] as num).toInt(),
        noteId: (j['noteId'] as num).toInt(),
        q: (j['q'] as String?) ?? '',
        a: (j['a'] as String?) ?? '',
        box: ((j['box'] as num?) ?? 0).toInt(),
        due: DateTime.parse(j['due'] as String),
        reviews: ((j['reviews'] as num?) ?? 0).toInt(),
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}
