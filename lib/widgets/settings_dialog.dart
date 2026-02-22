import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/ai_service.dart';
import '../themes/app_themes.dart';
import '../themes/theme_provider.dart';

Future<void> showSettingsDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _SettingsDialog(),
  );
}

class _SettingsDialog extends StatefulWidget {
  const _SettingsDialog();

  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  late TextEditingController _openAiCtrl;
  late TextEditingController _geminiCtrl;
  late String _themeId;

  bool _showOpenAi = false;
  bool _showGemini = false;

  @override
  void initState() {
    super.initState();
    final ai = context.read<AiService>();
    final theme = context.read<ThemeProvider>();
    _openAiCtrl = TextEditingController(text: ai.openAiKey ?? '');
    _geminiCtrl = TextEditingController(text: ai.geminiKey ?? '');
    _themeId = theme.themeId;
  }

  @override
  void dispose() {
    _openAiCtrl.dispose();
    _geminiCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final ai = context.read<AiService>();
    final theme = context.read<ThemeProvider>();

    await ai.setOpenAiKey(_openAiCtrl.text);
    await ai.setGeminiKey(_geminiCtrl.text);
    await theme.setTheme(_themeId);

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeProvider>().colors;

    return AlertDialog(
      backgroundColor: c.surface,
      title: Text('Settings', style: TextStyle(color: c.textPrimary)),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('API Keys', style: TextStyle(color: c.textSecondary, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              _KeyField(
                label: 'OpenAI API Key',
                controller: _openAiCtrl,
                show: _showOpenAi,
                onToggle: () => setState(() => _showOpenAi = !_showOpenAi),
              ),
              const SizedBox(height: 10),
              _KeyField(
                label: 'Gemini API Key',
                controller: _geminiCtrl,
                show: _showGemini,
                onToggle: () => setState(() => _showGemini = !_showGemini),
              ),
              const SizedBox(height: 16),
              Text('Theme', style: TextStyle(color: c.textSecondary, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: _themeId,
                items: AppThemes.all
                    .map((t) => DropdownMenuItem(value: t.id, child: Text(t.name)))
                    .toList(),
                onChanged: (v) => setState(() => _themeId = v ?? AppThemes.darkId),
                decoration: const InputDecoration(labelText: 'App Theme'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancel', style: TextStyle(color: c.textSecondary)),
        ),
        ElevatedButton(
          onPressed: _save,
          style: ElevatedButton.styleFrom(backgroundColor: c.primary),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _KeyField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final bool show;
  final VoidCallback onToggle;

  const _KeyField({
    required this.label,
    required this.controller,
    required this.show,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeProvider>().colors;

    return TextField(
      controller: controller,
      obscureText: !show,
      style: TextStyle(color: c.textPrimary, fontSize: 13),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: c.textSecondary),
        suffixIcon: IconButton(
          onPressed: onToggle,
          icon: Icon(show ? Icons.visibility_off : Icons.visibility, size: 18, color: c.textMuted),
        ),
      ),
    );
  }
}
