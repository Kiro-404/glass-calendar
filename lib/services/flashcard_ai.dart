import 'dart:convert';
import '../models/flashcard.dart';
import '../models/note.dart';
import 'card_store.dart';
import 'gemini_service.dart';

class FlashcardAi {
  /// Turns a note into up to 8 question/answer cards, due right away.
  static Future<List<Flashcard>> generate(Note n) async {
    final prompt = '''
Create study flashcards from this note.

NOTE TITLE: ${n.title}
NOTE TEXT:
${n.body}

Return ONLY JSON: {"cards":[{"q":"question","a":"short answer"}]}

Rules:
- At most 8 cards, only about facts that are in the note.
- Write in the same language as the note.
- Questions are specific and answerable in a few words; answers are short.
- If the note has nothing to study, return {"cards":[]}.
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
        'temperature': 0.3,
      },
    });
    final text = GeminiService.instance
        .textOf(res)
        .replaceAll(RegExp(r'^```(?:json)?'), '')
        .replaceAll('```', '')
        .trim();
    final j = jsonDecode(text);
    final list = j is Map ? (j['cards'] as List? ?? const []) : const [];
    final now = DateTime.now();
    final store = CardStore.instance;
    final out = <Flashcard>[];
    for (final c in list.take(8)) {
      if (c is! Map) continue;
      final q = '${c['q'] ?? ''}'.trim();
      final a = '${c['a'] ?? ''}'.trim();
      if (q.isEmpty || a.isEmpty) continue;
      out.add(Flashcard(
        id: store.newId(),
        noteId: n.id,
        q: q,
        a: a,
        due: now,
        createdAt: now,
      ));
    }
    return out;
  }
}
