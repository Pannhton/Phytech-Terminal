import 'local_settings_store.dart';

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
    final store = LocalSettingsStore.instance;
    _openAiKey = await store.getString(_openAiKeyPref);
    _geminiKey = await store.getString(_geminiKeyPref);
  }

  Future<void> setOpenAiKey(String? value) async {
    _openAiKey = value?.trim();
    final store = LocalSettingsStore.instance;
    if (_openAiKey == null || _openAiKey!.isEmpty) {
      await store.remove(_openAiKeyPref);
    } else {
      await store.setString(_openAiKeyPref, _openAiKey!);
    }
  }

  Future<void> setGeminiKey(String? value) async {
    _geminiKey = value?.trim();
    final store = LocalSettingsStore.instance;
    if (_geminiKey == null || _geminiKey!.isEmpty) {
      await store.remove(_geminiKeyPref);
    } else {
      await store.setString(_geminiKeyPref, _geminiKey!);
    }
  }
}
