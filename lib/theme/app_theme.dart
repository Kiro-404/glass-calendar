import 'package:flutter/material.dart';
import '../models/cal_event.dart';

class AppColors {
  static const ink = Color(0xFF1F2A44);
  static const muted = Color(0xFF6B7690);
  static const faint = Color(0xFFA6AEC4);
  static const accent = Color(0xFF5B73F0);
  static const accentSoft = Color(0xFFE4E9FF);
  static const high = Color(0xFFE5707E);
  static const normal = Color(0xFF6C8EF5);
  static const low = Color(0xFF9AA7BD);
  static const gold = Color(0xFFF2B33D);
  static const mint = Color(0xFF4DBF9D);
  static const rose = Color(0xFFEE86AC);
  static const glassTop = Color(0xCCFFFFFF);
  static const glassBottom = Color(0x80FFFFFF);
  static const glassBorder = Color(0xE6FFFFFF);
  static const shadow = Color(0x121F2A44);
}

Color priorityColor(TaskPriority p) => switch (p) {
      TaskPriority.high => AppColors.high,
      TaskPriority.normal => AppColors.normal,
      TaskPriority.low => AppColors.low,
    };

Color categoryColor(Category c) => switch (c) {
      Category.exam => AppColors.high,
      Category.assignment => AppColors.accent,
      Category.lesson => AppColors.mint,
      Category.birthday => AppColors.rose,
      Category.general => AppColors.normal,
    };

IconData categoryIcon(Category c) => switch (c) {
      Category.exam => Icons.school_rounded,
      Category.assignment => Icons.assignment_rounded,
      Category.lesson => Icons.menu_book_rounded,
      Category.birthday => Icons.cake_rounded,
      Category.general => Icons.check_circle_outline_rounded,
    };

ThemeData buildTheme() => _buildTheme(dark: false);

ThemeData buildDarkTheme() => _buildTheme(dark: true);

ThemeData _buildTheme({required bool dark}) {
  final background = dark ? const Color(0xFF10131B) : const Color(0xFFF7F8FC);
  final surface = dark ? const Color(0xFF1A2030) : Colors.white;
  final foreground = dark ? const Color(0xFFF3F5FA) : AppColors.ink;
  final muted = dark ? const Color(0xFFAAB3C5) : AppColors.muted;
  final accent = dark ? const Color(0xFF8C9BFF) : AppColors.accent;
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: dark ? Brightness.dark : Brightness.light,
    surface: surface,
  ).copyWith(
    primary: accent,
    onPrimary: dark ? const Color(0xFF10131B) : Colors.white,
    surface: surface,
    onSurface: foreground,
    onSurfaceVariant: muted,
    error: dark ? const Color(0xFFFF8290) : AppColors.high,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    canvasColor: background,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: foreground, displayColor: foreground),
    iconTheme: IconThemeData(color: muted),
    dividerColor: dark ? const Color(0xFF30394B) : const Color(0xFFE6EAF2),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF293247) : AppColors.ink,
      contentTextStyle: const TextStyle(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF252D3E) : const Color(0xB3FFFFFF),
      hintStyle: TextStyle(color: muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    ),
  );
}
