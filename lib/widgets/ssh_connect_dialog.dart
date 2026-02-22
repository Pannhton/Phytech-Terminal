import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../themes/theme_provider.dart';

class SshConnectResult {
  final String host;
  final int port;
  final String username;
  final String? password;
  final String? title;
  final bool allowInsecure;

  const SshConnectResult({
    required this.host,
    required this.port,
    required this.username,
    required this.password,
    required this.title,
    required this.allowInsecure,
  });
}

Future<SshConnectResult?> showSshConnectDialog(BuildContext context) {
  return showDialog<SshConnectResult>(
    context: context,
    builder: (_) => const _SshConnectDialog(),
  );
}

class _SshConnectDialog extends StatefulWidget {
  const _SshConnectDialog();

  @override
  State<_SshConnectDialog> createState() => _SshConnectDialogState();
}

class _SshConnectDialogState extends State<_SshConnectDialog> {
  final _formKey = GlobalKey<FormState>();
  final _hostCtrl = TextEditingController();
  final _portCtrl = TextEditingController(text: '22');
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();

  bool _showPassword = false;
  bool _allowInsecure = true;

  @override
  void dispose() {
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    _titleCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final host = _hostCtrl.text.trim();
    final port = int.parse(_portCtrl.text.trim());
    final user = _userCtrl.text.trim();
    final password = _passCtrl.text.isEmpty ? null : _passCtrl.text;
    final title = _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim();

    Navigator.of(context).pop(SshConnectResult(
      host: host,
      port: port,
      username: user,
      password: password,
      title: title,
      allowInsecure: _allowInsecure,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeProvider>().colors;

    return AlertDialog(
      backgroundColor: c.surface,
      title: Text('New SSH Connection', style: TextStyle(color: c.textPrimary)),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Field(
                  label: 'Host',
                  controller: _hostCtrl,
                  hint: 'example.com or 192.168.1.10',
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Host is required' : null,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _Field(
                        label: 'Port',
                        controller: _portCtrl,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        validator: (v) {
                          final value = v?.trim() ?? '';
                          final parsed = int.tryParse(value);
                          if (parsed == null) return 'Invalid port';
                          if (parsed <= 0 || parsed > 65535) return 'Port 1-65535';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Field(
                        label: 'Username',
                        controller: _userCtrl,
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Username is required' : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _Field(
                  label: 'Password',
                  controller: _passCtrl,
                  obscureText: !_showPassword,
                  suffix: IconButton(
                    onPressed: () => setState(() => _showPassword = !_showPassword),
                    icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility, size: 18, color: c.textMuted),
                  ),
                  hint: 'Optional if server allows key auth',
                ),
                const SizedBox(height: 10),
                _Field(
                  label: 'Tab Title (optional)',
                  controller: _titleCtrl,
                  hint: 'e.g. Prod Server',
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  value: _allowInsecure,
                  onChanged: (v) => setState(() => _allowInsecure = v ?? true),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text('Trust host key (insecure)', style: TextStyle(color: c.textSecondary, fontSize: 12)),
                  subtitle: Text('Host key verification is not stored yet', style: TextStyle(color: c.textMuted, fontSize: 11)),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancel', style: TextStyle(color: c.textSecondary)),
        ),
        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(backgroundColor: c.primary),
          child: const Text('Connect'),
        ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  final String label;
  final String? hint;
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final bool obscureText;
  final List<TextInputFormatter>? inputFormatters;
  final Widget? suffix;

  const _Field({
    required this.label,
    required this.controller,
    this.hint,
    this.validator,
    this.obscureText = false,
    this.inputFormatters,
    this.suffix,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeProvider>().colors;
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      validator: validator,
      inputFormatters: inputFormatters,
      style: TextStyle(color: c.textPrimary, fontSize: 13),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: c.textSecondary),
        hintText: hint,
        hintStyle: TextStyle(color: c.textMuted),
        suffixIcon: suffix,
      ),
    );
  }
}