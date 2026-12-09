import 'package:flutter_test/flutter_test.dart';
import 'package:glass_calendar/services/gemini_service.dart';

void main() {
  test('default chain: primary first, then stable fallbacks, no duplicates', () {
    expect(GeminiService.modelChain(''), [
      'gemini-3.8-flash',
      'gemini-3.6-flash',
      'gemini-3.5-flash-lite',
    ]);
  });

  test('a valid override goes first and the defaults stay as fallbacks', () {
    expect(GeminiService.modelChain('gemini-3.1-flash-lite').first,
        'gemini-3.1-flash-lite');
    expect(GeminiService.modelChain('gemini-3.8-flash'),
        GeminiService.modelChain(''));
  });

  test('an invalid override is ignored (cannot inject a URL path)', () {
    expect(GeminiService.modelChain('../../evil'), GeminiService.modelChain(''));
    expect(GeminiService.modelChain('GPT 5'), GeminiService.modelChain(''));
  });

  test('the retired-for-new-keys model is not in the chain', () {
    expect(GeminiService.modelChain(''), isNot(contains('gemini-2.5-flash')));
  });
}
