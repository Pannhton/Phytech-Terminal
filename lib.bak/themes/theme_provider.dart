import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_themes.dart';

class ThemeProvider extends ChangeNotifier {
  static const _prefKey = 'cyberterm_theme';

  AppTheme _theme = AppThemes.dark;

  ThemeData get themeData => _theme.themeData;
  CyberColors get colors => _theme.colors;
  String get themeId => _theme.id;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_prefKey);
    _theme = AppThemes.byId(id);
    notifyListeners();
  }

  Future<void> setTheme(String id) async {
    _theme = AppThemes.byId(id);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, _theme.id);
  }

  Future<void> toggleTheme() async {
    final next = _theme.id == AppThemes.darkId ? AppThemes.lightId : AppThemes.darkId;
    await setTheme(next);
  }
}