import 'dart:convert';
import 'package:intl/intl.dart';
import '../models/cal_event.dart';
import '../models/note.dart';
import 'event_store.dart';
import 'gemini_service.dart';

class NoteAnalysis {
  final String summary;
  final List<String> keyPoints;
  final bool important;
  final List<int> eventIds;
  const NoteAnalysis({
    required this.summary,
    required this.keyPoints,
    required this.important,
    required this.eventIds,
  });
}

class NoteAi {
  /// Reads a note, decides how important it is, and finds which upcoming
  /// exam / assignment / class it belongs to.
  static Future<NoteAnalysis> analyze(Note n) async {
    final now = DateTime.now();
    final cands = <(CalEvent, DateTime)>[];
    for (final e in EventStore.instance.all) {
      if (e.done || e.category == Category.birthday) continue;
      final next = e.nextStart(now);
      if (next == null || next.difference(now).inDays > 120) continue;
      cands.add((e, next));
    }
    cands.sort((a, b) => a.$2.compareTo(b.$2));
    final top = cands.take(40).toList();
    final ids = top.map((c) => c.$1.id).toSet();
    final items = top
        .map((c) => {
              'id': c.$1.id,
              'title': c.$1.title,
              'category': c.$1.category.name,
              'when': DateFormat('yyyy-MM-dd HH:mm').format(c.$2),
            })
        .toList();

    final today = DateFormat('yyyy-MM-dd (EEEE)').format(now);
    final prompt = '''
You help a planner app understand a personal note.
Today is $today.

NOTE TITLE: ${n.title}
NOTE TEXT:
${n.body}

UPCOMING ITEMS (JSON): ${jsonEncode(items)}

Return ONLY JSON in this shape:
{"summary":"string","key_points":["string"],"importance":"low|normal|high","linked_event_ids":[1]}

Rules:
- summary: one short sentence in the same language as the note, saying what to remember and why it matters (for example that the teacher said it will be in the final).
- key_points: up to 5 short bullets taken from the note.
- importance is "high" if the note says something will appear in an exam or quiz, is a deadline, or is stressed as important.
- linked_event_ids: ids from UPCOMING ITEMS that the note clearly relates to (same course or subject, or explicitly mentioned). Prefer the exam over regular classes. If unsure, return [].
''';

    final res = await GeminiService.instance.generate({
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': prompt}
          ]
        }
      ],
      'generationConfig': {
        'responseMimeType': 'application/json',
        'temperature': 0.2,
      },
    });

    final text = GeminiService.instance
        .textOf(res)
        .replaceAll(RegExp(r'^```(?:json)?'), '')
        .replaceAll('```', '')
        .trim();
    final j = jsonDecode(text);
    if (j is! Map) throw GeminiException('Could not read the analysis.');

    final linked = ((j['linked_event_ids'] as List?) ?? const [])
        .map((e) => e is num ? e.toInt() : int.tryParse('$e'))
        .whereType<int>()
        .where(ids.contains)
        .toList();

    return NoteAnalysis(
      summary: (j['summary'] ?? '').toString().trim(),
      keyPoints: ((j['key_points'] as List?) ?? const [])
          .map((e) => e.toString())
          .take(5)
          .toList(),
      important: j['importance'] == 'high',
      eventIds: linked,
    );
  }
}
