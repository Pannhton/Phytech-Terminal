import 'package:flutter/material.dart';

class CyberColors {
  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color primary;
  final Color secondary;
  final Color accent;
  final Color primaryGlow;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color terminalBg;
  final Color terminalText;
  final Color terminalCursor;
  final Color terminalSelection;
  final String fontFamily;

  const CyberColors({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.primaryGlow,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.terminalBg,
    required this.terminalText,
    required this.terminalCursor,
    required this.terminalSelection,
    required this.fontFamily,
  });
}

class AppTheme {
  final String id;
  final String name;
  final ThemeData themeData;
  final CyberColors colors;

  const AppTheme({
    required this.id,
    required this.name,
    required this.themeData,
    required this.colors,
  });
}

class AppThemes {
  static const String darkId = 'dark';
  static const String lightId = 'light';

  static final AppTheme dark = AppTheme(
    id: darkId,
    name: 'Cyber Dark',
    colors: const CyberColors(
      background: Color(0xFF080C10),
      surface: Color(0xFF0F1620),
      surfaceAlt: Color(0xFF111B26),
      border: Color(0xFF1F2A36),
      primary: Color(0xFF00B8FF),
      secondary: Color(0xFF00FF88),
      accent: Color(0xFFFFD166),
      primaryGlow: Color(0x3300B8FF),
      textPrimary: Color(0xFFE6EEF5),
      textSecondary: Color(0xFFB7C4D0),
      textMuted: Color(0xFF7E8C98),
      terminalBg: Color(0xFF0A0F14),
      terminalText: Color(0xFFD5E2EE),
      terminalCursor: Color(0xFF00FFD1),
      terminalSelection: Color(0x3300B8FF),
      fontFamily: 'Consolas',
    ),
    themeData: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF080C10),
      fontFamily: 'Consolas',
      colorScheme: const ColorScheme.dark(
        primary: Color(0xFF00B8FF),
        secondary: Color(0xFF00FF88),
        surface: Color(0xFF0F1620),
        background: Color(0xFF080C10),
        error: Color(0xFFFF5A5A),
        onPrimary: Color(0xFF0A0F14),
        onSecondary: Color(0xFF0A0F14),
        onSurface: Color(0xFFE6EEF5),
        onBackground: Color(0xFFE6EEF5),
        onError: Color(0xFFFFFFFF),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0F1620),
        foregroundColor: Color(0xFFE6EEF5),
        elevation: 0,
      ),
      dividerColor: const Color(0xFF1F2A36),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: Color(0xFF0F1620),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(8)),
          borderSide: BorderSide(color: Color(0xFF1F2A36)),
        ),
      ),
    ),
  );

  static final AppTheme light = AppTheme(
    id: lightId,
    name: 'Cyber Light',
    colors: const CyberColors(
      background: Color(0xFFF4F7FA),
      surface: Color(0xFFFFFFFF),
      surfaceAlt: Color(0xFFF0F4F8),
      border: Color(0xFFE0E6ED),
      primary: Color(0xFF0077CC),
      secondary: Color(0xFF00A86B),
      accent: Color(0xFFFFB703),
      primaryGlow: Color(0x330077CC),
      textPrimary: Color(0xFF1B2633),
      textSecondary: Color(0xFF3A4A5A),
      textMuted: Color(0xFF6A7A88),
      terminalBg: Color(0xFF0A0F14),
      terminalText: Color(0xFFD5E2EE),
      terminalCursor: Color(0xFF00FFD1),
      terminalSelection: Color(0x330077CC),
      fontFamily: 'Consolas',
    ),
    themeData: ThemeData(
      brightness: Brightness.light,
      scaffoldBackgroundColor: const Color(0xFFF4F7FA),
      fontFamily: 'Consolas',
      colorScheme: const ColorScheme.light(
        primary: Color(0xFF0077CC),
        secondary: Color(0xFF00A86B),
        surface: Color(0xFFFFFFFF),
        background: Color(0xFFF4F7FA),
        error: Color(0xFFD62828),
        onPrimary: Color(0xFFFFFFFF),
        onSecondary: Color(0xFFFFFFFF),
        onSurface: Color(0xFF1B2633),
        onBackground: Color(0xFF1B2633),
        onError: Color(0xFFFFFFFF),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFFFFFFF),
        foregroundColor: Color(0xFF1B2633),
        elevation: 0,
      ),
      dividerColor: const Color(0xFFE0E6ED),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: Color(0xFFFFFFFF),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(8)),
          borderSide: BorderSide(color: Color(0xFFE0E6ED)),
        ),
      ),
    ),
  );

  static final List<AppTheme> all = [dark, light];

  static AppTheme byId(String? id) {
    if (id == lightId) return light;
    return dark;
  }
}