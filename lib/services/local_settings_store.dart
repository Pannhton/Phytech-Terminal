import 'dart:convert';
import 'dart:io';

class LocalSettingsStore {
  LocalSettingsStore._();

  static final LocalSettingsStore instance = LocalSettingsStore._();

  final Map<String, dynamic> _data = <String, dynamic>{};
  bool _loaded = false;

  Future<String?> getString(String key) async {
    await _ensureLoaded();
    final value = _data[key];
    return value is String ? value : null;
  }

  Future<void> setString(String key, String value) async {
    await _ensureLoaded();
    _data[key] = value;
    await _save();
  }

  Future<void> remove(String key) async {
    await _ensureLoaded();
    if (_data.remove(key) != null) {
      await _save();
    }
  }

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    final file = _settingsFile;
    try {
      if (await file.exists()) {
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _data
            ..clear()
            ..addAll(decoded);
        }
      }
    } catch (_) {
      // Ignore malformed file and keep defaults in memory.
    }
    _loaded = true;
  }

  Future<void> _save() async {
    final file = _settingsFile;
    await file.parent.create(recursive: true);
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(_data),
      flush: true,
    );
  }

  File get _settingsFile {
    final appData = Platform.environment['APPDATA'];
    if (appData != null && appData.isNotEmpty) {
      return File('$appData\\CyberTerm\\settings.json');
    }

    final userProfile = Platform.environment['USERPROFILE'];
    if (userProfile != null && userProfile.isNotEmpty) {
      return File('$userProfile\\.cyberterm\\settings.json');
    }

    return File('settings.json');
  }
}
