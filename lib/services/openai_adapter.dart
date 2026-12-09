import 'dart:convert';

/// Translates between the app's internal request/response shape (Gemini's
/// `contents` / `parts` / `functionCall` format, which every AI feature
/// already uses) and the OpenAI chat-completions protocol. Pure functions,
/// no I/O, so every conversion is unit-testable and the rest of the app does
/// not care which provider is active.
class OpenAiAdapter {
  /// Builds the JSON body for `POST {base}/chat/completions`.
  /// Throws [FormatException] for input this protocol cannot carry
  /// (for example a PDF), with a message that is safe to show.
  static Map<String, dynamic> toRequest(String model, Map<String, dynamic> g) {
    final messages = <Map<String, dynamic>>[];

    final sys = g['systemInstruction'] ?? g['system_instruction'];
    if (sys is Map) {
      final text = _textOfParts(sys['parts']);
      if (text.isNotEmpty) messages.add({'role': 'system', 'content': text});
    }

    // Function calls get ids in order; the responses that follow use them.
    var callCounter = 0;
    var pendingIds = <String>[];

    for (final raw in (g['contents'] as List? ?? const [])) {
      final c = Map<String, dynamic>.from(raw as Map);
      final role = c['role'] == 'model' ? 'assistant' : 'user';
      final parts = ((c['parts'] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      if (role == 'assistant') {
        final text = _textOfParts(parts);
        final calls = <Map<String, dynamic>>[];
        pendingIds = [];
        for (final p in parts) {
          final fc = p['functionCall'];
          if (fc is Map) {
            final id = 'call_${callCounter++}';
            pendingIds.add(id);
            calls.add({
              'id': id,
              'type': 'function',
              'function': {
                'name': fc['name'],
                'arguments': jsonEncode(fc['args'] ?? {}),
              },
            });
          }
        }
        messages.add({
          'role': 'assistant',
          'content': text.isEmpty ? null : text,
          if (calls.isNotEmpty) 'tool_calls': calls,
        });
        continue;
      }

      // user turn: tool results, text and images
      var respIndex = 0;
      final content = <Map<String, dynamic>>[];
      for (final p in parts) {
        final fr = p['functionResponse'];
        if (fr is Map) {
          final id = respIndex < pendingIds.length
              ? pendingIds[respIndex]
              : 'call_${callCounter++}';
          respIndex++;
          messages.add({
            'role': 'tool',
            'tool_call_id': id,
            'content': jsonEncode(fr['response'] ?? {}),
          });
        } else if (p['text'] != null) {
          content.add({'type': 'text', 'text': '${p['text']}'});
        } else if (p['inline_data'] is Map || p['inlineData'] is Map) {
          final d = Map<String, dynamic>.from(
              (p['inline_data'] ?? p['inlineData']) as Map);
          final mime = '${d['mime_type'] ?? d['mimeType'] ?? ''}';
          if (!mime.startsWith('image/')) {
            throw const FormatException(
                'This AI service can only read images, not other file types.');
          }
          content.add({
            'type': 'image_url',
            'image_url': {'url': 'data:$mime;base64,${d['data']}'},
          });
        }
      }
      if (content.isNotEmpty) {
        // Plain string when it is only text (widest compatibility).
        final onlyText = content.every((e) => e['type'] == 'text');
        messages.add({
          'role': 'user',
          'content': onlyText
              ? content.map((e) => e['text']).join('\n')
              : content,
        });
      }
    }

    final out = <String, dynamic>{'model': model, 'messages': messages};

    final tools = <Map<String, dynamic>>[];
    for (final t in (g['tools'] as List? ?? const [])) {
      for (final d in ((t as Map)['functionDeclarations'] as List? ?? const [])) {
        final decl = Map<String, dynamic>.from(d as Map);
        tools.add({
          'type': 'function',
          'function': {
            'name': decl['name'],
            'description': decl['description'] ?? '',
            'parameters':
                decl['parameters'] ?? {'type': 'object', 'properties': {}},
          },
        });
      }
    }
    if (tools.isNotEmpty) out['tools'] = tools;

    final gc = g['generationConfig'];
    if (gc is Map) {
      if (gc['temperature'] is num) out['temperature'] = gc['temperature'];
      if (gc['maxOutputTokens'] is num) out['max_tokens'] = gc['maxOutputTokens'];
      if (gc['responseMimeType'] == 'application/json') {
        out['response_format'] = {'type': 'json_object'};
      }
    }
    return out;
  }

  /// Converts an OpenAI-style response into the Gemini shape the app reads:
  /// `{candidates: [{content: {role: model, parts: [...]}}]}`.
  /// Throws [FormatException] if the response has no usable message.
  static Map<String, dynamic> fromResponse(Map<String, dynamic> r) {
    final choices = r['choices'];
    if (choices is! List || choices.isEmpty || choices.first is! Map) {
      throw const FormatException('The AI service returned no answer.');
    }
    final msg = (choices.first as Map)['message'];
    if (msg is! Map) {
      throw const FormatException('The AI service returned no answer.');
    }
    final parts = <Map<String, dynamic>>[];
    final content = msg['content'];
    if (content is String && content.trim().isNotEmpty) {
      parts.add({'text': content});
    } else if (content is List) {
      final t = content
          .whereType<Map>()
          .map((e) => e['text'])
          .whereType<String>()
          .join();
      if (t.trim().isNotEmpty) parts.add({'text': t});
    }
    for (final tc in (msg['tool_calls'] as List? ?? const [])) {
      if (tc is! Map) continue;
      final fn = tc['function'];
      if (fn is! Map || fn['name'] is! String) continue;
      Map<String, dynamic> args = {};
      final a = fn['arguments'];
      try {
        if (a is String && a.trim().isNotEmpty) {
          args = Map<String, dynamic>.from(jsonDecode(a) as Map);
        } else if (a is Map) {
          args = Map<String, dynamic>.from(a);
        }
      } catch (_) {
        // Malformed arguments: pass none; the tool validates and reports.
      }
      parts.add({
        'functionCall': {'name': fn['name'], 'args': args}
      });
    }
    if (parts.isEmpty) {
      throw const FormatException('The AI service returned no answer.');
    }
    return {
      'candidates': [
        {
          'content': {'role': 'model', 'parts': parts}
        }
      ]
    };
  }

  /// A readable message from an error body such as
  /// `{"error":{"message":"..."}}` or `{"error":"..."}`.
  static String? errorMessage(String body) {
    try {
      final j = jsonDecode(body);
      final e = j is Map ? j['error'] : null;
      if (e is String && e.isNotEmpty) return e;
      if (e is Map && e['message'] is String) return e['message'] as String;
    } catch (_) {}
    return null;
  }

  static String _textOfParts(Object? parts) => ((parts as List?) ?? const [])
      .whereType<Map>()
      .map((p) => p['text'])
      .whereType<String>()
      .join('\n')
      .trim();
}
