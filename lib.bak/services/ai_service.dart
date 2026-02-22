import 'package:shared_preferences/shared_preferences.dart';

class AiService {
  static const _openAiKeyPref = 'openai_api_key';
  static const _geminiKeyPref = 'gemini_api_key';

  String? _openAiKey;
  String? _geminiKey;

  String? get openAiKey => _openAiKey;
  String? get geminiKey => _geminiKey;

  bool get hasOpenAiKey => _openAiKey != null && _openAiKey!.isNotEmpty;
  bool get hasGeminiKey => _geminiKey != null && _geminiKey!.isNotEmpty;

  Future<void> loadKeys() async {
    final prefs = await SharedPreferences.getInstance();
    _openAiKey = prefs.getString(_openAiKeyPref);
    _geminiKey = prefs.getString(_geminiKeyPref);
  }

  Future<void> setOpenAiKey(String? value) async {
    _openAiKey = value?.trim();
    final prefs = await SharedPreferences.getInstance();
    if (_openAiKey == null || _openAiKey!.isEmpty) {
      await prefs.remove(_openAiKeyPref);
    } else {
      await prefs.setString(_openAiKeyPref, _openAiKey!);
    }
  }

  Future<void> setGeminiKey(String? value) async {
    _geminiKey = value?.trim();
    final prefs = await SharedPreferences.getInstance();
    if (_geminiKey == null || _geminiKey!.isEmpty) {
      await prefs.remove(_geminiKeyPref);
    } else {
      await prefs.setString(_geminiKeyPref, _geminiKey!);
    }
  }
}