import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_calendar/services/ai_provider.dart';
import 'package:glass_calendar/services/openai_adapter.dart';

void main() {
  final geminiBody = {
    'systemInstruction': {
      'parts': [
        {'text': 'You are a calendar assistant.'}
      ]
    },
    'contents': [
      {
        'role': 'user',
        'parts': [
          {'text': 'Add exam tomorrow'}
        ]
      },
      {
        'role': 'model',
        'parts': [
          {
            'functionCall': {
              'name': 'add_event',
              'args': {'title': 'Exam', 'date': '2026-12-03'}
            }
          }
        ]
      },
      {
        'role': 'user',
        'parts': [
          {
            'functionResponse': {
              'name': 'add_event',
              'response': {'status': 'ok'}
            }
          }
        ]
      },
    ],
    'tools': [
      {
        'functionDeclarations': [
          {
            'name': 'add_event',
            'description': 'Add an event',
            'parameters': {
              'type': 'object',
              'properties': {
                'title': {'type': 'string'}
              }
            }
          }
        ]
      }
    ],
    'generationConfig': {'temperature': 0.3, 'responseMimeType': 'application/json'},
  };

  test('request: system, user text, tool call and tool result are mapped', () {
    final r = OpenAiAdapter.toRequest('grok-4.7', geminiBody);
    expect(r['model'], 'grok-4.7');
    final m = r['messages'] as List;
    expect(m[0], {'role': 'system', 'content': 'You are a calendar assistant.'});
    expect(m[1], {'role': 'user', 'content': 'Add exam tomorrow'});
    expect(m[2]['role'], 'assistant');
    final call = (m[2]['tool_calls'] as List).single;
    expect(call['function']['name'], 'add_event');
    expect(jsonDecode(call['function']['arguments']), {'title': 'Exam', 'date': '2026-12-03'});
    expect(m[3]['role'], 'tool');
    expect(m[3]['tool_call_id'], call['id'], reason: 'result must reference its call');
    expect(jsonDecode(m[3]['content']), {'status': 'ok'});
    expect((r['tools'] as List).single['function']['name'], 'add_event');
    expect(r['temperature'], 0.3);
    expect(r['response_format'], {'type': 'json_object'});
  });

  test('request: images become data URLs; other files are refused', () {
    Map<String, dynamic> withMime(String mime) => {
          'contents': [
            {
              'role': 'user',
              'parts': [
                {
                  'inline_data': {'mime_type': mime, 'data': 'QUJD'}
                },
                {'text': 'read it'}
              ]
            }
          ]
        };
    final ok = OpenAiAdapter.toRequest('m', withMime('image/png'));
    final content = (ok['messages'] as List).single['content'] as List;
    expect(content.first['image_url']['url'], 'data:image/png;base64,QUJD');
    expect(() => OpenAiAdapter.toRequest('m', withMime('application/pdf')),
        throwsA(isA<FormatException>()));
  });

  test('response: text and tool calls come back in the internal shape', () {
    final out = OpenAiAdapter.fromResponse({
      'choices': [
        {
          'message': {
            'content': 'Done',
            'tool_calls': [
              {
                'id': 'x',
                'type': 'function',
                'function': {'name': 'list_events', 'arguments': '{"date_from":"2026-12-03"}'}
              }
            ]
          }
        }
      ]
    });
    final parts = out['candidates'][0]['content']['parts'] as List;
    expect(parts[0], {'text': 'Done'});
    expect(parts[1]['functionCall']['name'], 'list_events');
    expect(parts[1]['functionCall']['args'], {'date_from': '2026-12-03'});
  });

  test('response: malformed tool arguments do not crash; empty answers throw', () {
    final out = OpenAiAdapter.fromResponse({
      'choices': [
        {
          'message': {
            'content': null,
            'tool_calls': [
              {
                'function': {'name': 'add_event', 'arguments': '{oops'}
              }
            ]
          }
        }
      ]
    });
    expect(out['candidates'][0]['content']['parts'][0]['functionCall']['args'], isEmpty);
    expect(() => OpenAiAdapter.fromResponse({'choices': []}),
        throwsA(isA<FormatException>()));
    expect(() => OpenAiAdapter.fromResponse({'choices': [{'message': {'content': ''}}]}),
        throwsA(isA<FormatException>()));
  });

  test('error messages are extracted from common shapes', () {
    expect(OpenAiAdapter.errorMessage('{"error":{"message":"bad key"}}'), 'bad key');
    expect(OpenAiAdapter.errorMessage('{"error":"nope"}'), 'nope');
    expect(OpenAiAdapter.errorMessage('<html>'), isNull);
  });

  test('base URL rules: https anywhere, http only on own network', () {
    expect(AiProviders.isAllowedBaseUrl('https://api.x.ai/v1'), isTrue);
    expect(AiProviders.isAllowedBaseUrl('http://localhost:11434/v1'), isTrue);
    expect(AiProviders.isAllowedBaseUrl('http://192.168.1.5:1234/v1'), isTrue);
    expect(AiProviders.isAllowedBaseUrl('http://10.0.2.2:11434/v1'), isTrue);
    expect(AiProviders.isAllowedBaseUrl('http://api.example.com/v1'), isFalse);
    expect(AiProviders.isAllowedBaseUrl('http://8.8.8.8/v1'), isFalse);
    expect(AiProviders.isAllowedBaseUrl('ftp://x.com'), isFalse);
    expect(AiProviders.isAllowedBaseUrl(''), isFalse);
  });

  test('provider registry: gemini keeps its legacy secret name', () {
    expect(AiProviders.secretName('gemini'), 'gemini_key');
    expect(AiProviders.secretName('xai'), 'ai_key_xai');
    expect(AiProviders.byId('unknown').id, 'gemini');
  });
}
