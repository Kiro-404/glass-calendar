import 'package:flutter_test/flutter_test.dart';
import 'package:glass_calendar/utils/format.dart';

void main() {
  test('fraction is always 15 femtosecond digits', () {
    final p = femtoPartsFromDuration(const Duration(seconds: 65, microseconds: 123456));
    expect(p.main, '01:05');
    expect(p.fraction, '123456000000000');
    expect(p.fraction.length, 15);
  });

  test('ticks at 1 ns per tick', () {
    final p = femtoPartsFromTicks(2000000123, 1000000000);
    expect(p.main, '00:02');
    expect(p.fraction, '000000123000000');
  });

  test('hours and negatives', () {
    expect(femtoPartsFromDuration(const Duration(hours: 1, minutes: 2), hours: true).main, '1:02:00');
    expect(femtoPartsFromDuration(const Duration(seconds: -3)).toString(), '00:00.000000000000000');
  });
}
