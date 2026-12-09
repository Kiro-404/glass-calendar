import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glass_calendar/theme/app_theme.dart';

void main() {
  group('Glass Calendar themes', () {
    test('light theme exposes a light palette', () {
      final theme = buildTheme();

      expect(theme.brightness, Brightness.light);
      expect(theme.scaffoldBackgroundColor, const Color(0xFFF7F8FC));
      expect(theme.colorScheme.surface, Colors.white);
    });

    test('dark theme exposes an independent dark palette', () {
      final theme = buildDarkTheme();

      expect(theme.brightness, Brightness.dark);
      expect(theme.scaffoldBackgroundColor, const Color(0xFF10131B));
      expect(theme.colorScheme.surface, const Color(0xFF1A2030));
      expect(theme.colorScheme.onSurface, const Color(0xFFF3F5FA));
    });
  });
}
