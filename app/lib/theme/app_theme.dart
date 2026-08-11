import 'package:flutter/material.dart';

import 'app_colors.dart';

/// 라이트/다크 테마 (docs/DESIGN.md §4.1 토큰)
abstract class AppTheme {
  static ThemeData get light => _base(
    brightness: Brightness.light,
    primary: AppColors.green,
    ground: AppColors.ground,
    surface: AppColors.surface,
    ink: AppColors.ink,
    ink2: AppColors.ink2,
    line: AppColors.line,
  );

  static ThemeData get dark => _base(
    brightness: Brightness.dark,
    primary: AppColors.greenDark,
    ground: AppColors.groundDark,
    surface: AppColors.surfaceDark,
    ink: AppColors.inkDark,
    ink2: AppColors.ink2Dark,
    line: AppColors.lineDark,
  );

  static ThemeData _base({
    required Brightness brightness,
    required Color primary,
    required Color ground,
    required Color surface,
    required Color ink,
    required Color ink2,
    required Color line,
  }) {
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'Pretendard',
      scaffoldBackgroundColor: ground,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        brightness: brightness,
        primary: primary,
        surface: surface,
        outlineVariant: line,
      ),
      textTheme: TextTheme(
        // Count Hero 30/800 · Title 19/800 · Body 14/600 · Caption 11/700
        displaySmall: TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w700,
          color: ink,
          letterSpacing: -0.9,
        ),
        titleMedium: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: ink,
          letterSpacing: -0.4,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: ink,
        ),
        labelSmall: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: ink2,
        ),
      ),
      splashFactory: InkRipple.splashFactory,
    );
  }
}
