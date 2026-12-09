import 'package:flutter_test/flutter_test.dart';
import 'package:glass_calendar/services/backup_service.dart';

void main() {
  group('BackupService.validate', () {
    test('rejects foreign files', () {
      expect(() => BackupService.validate({'app': 'other'}),
          throwsA(isA<FormatException>()));
    });

    test('rejects unsupported version', () {
      expect(
          () => BackupService.validate({'app': 'glass_calendar', 'version': 99}),
          throwsA(isA<FormatException>()));
    });

    test('rejects a table that is not a list', () {
      expect(
          () => BackupService.validate(
              {'app': 'glass_calendar', 'version': 1, 'events': 'oops'}),
          throwsA(isA<FormatException>()));
    });

    test('rejects records without an id', () {
      expect(
          () => BackupService.validate({
                'app': 'glass_calendar',
                'version': 1,
                'events': [
                  {'title': 'no id'}
                ],
              }),
          throwsA(isA<FormatException>()));
    });

    test('rejects duplicate ids', () {
      expect(
          () => BackupService.validate({
                'app': 'glass_calendar',
                'version': 1,
                'focus': [
                  {'id': 1},
                  {'id': 1}
                ],
              }),
          throwsA(isA<FormatException>()));
    });

    test('accepts an empty backup', () {
      final out =
          BackupService.validate({'app': 'glass_calendar', 'version': 1});
      expect(out.values.every((t) => t.isEmpty), isTrue);
    });
  });
}
