import 'package:flutter/material.dart';

import '../services/local_settings_store.dart';
import 'app_themes.dart';

class ThemeProvider extends ChangeNotifier {
  static const _prefKey = 'cyberterm_theme';

  AppTheme _theme = AppThemes.dark;

  ThemeData get themeData => _theme.themeData;
  CyberColors get colors => _theme.colors;
  String get themeId => _theme.id;

  Future<void> load() async {
    final id = await LocalSettingsStore.instance.getString(_prefKey);
    _theme = AppThemes.byId(id);
    notifyListeners();
  }

  Future<void> setTheme(String id) async {
    _theme = AppThemes.byId(id);
    notifyListeners();
    await LocalSettingsStore.instance.setString(_prefKey, _theme.id);
  }

  Future<void> toggleTheme() async {
    final next = _theme.id == AppThemes.darkId ? AppThemes.lightId : AppThemes.darkId;
    await setTheme(next);
  }
}
