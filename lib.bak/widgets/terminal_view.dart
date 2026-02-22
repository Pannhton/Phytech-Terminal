// lib/widgets/terminal_view.dart
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:xterm/xterm.dart';
import 'package:provider/provider.dart';
import '../themes/app_themes.dart';
import '../themes/theme_provider.dart';
import '../services/session_manager.dart';
import 'autocomplete_bar.dart';

class TerminalView extends StatefulWidget {
  final TerminalSession session;
  const TerminalView({super.key, required this.session});
  @override
  State<TerminalView> createState() => _TerminalViewState();
}

class _TerminalViewState extends State<TerminalView> {
  late Terminal _terminal;
  late TerminalController _controller;

  @override
  void initState() {
    super.initState();
    _terminal = Terminal(maxLines: 10000);
    _controller = TerminalController();
    _setupStream();
    _printBanner();
  }

  void _setupStream() {
    final session = widget.session;
    if (session.type == SessionType.powerShell && session.psSession != null) {
      session.psSession!.outputStream.listen((data) {
        if (mounted) _terminal.write(data);
      });
    } else if (session.type == SessionType.ssh && session.sshSession != null) {
      session.sshSession!.outputStream.listen((bytes) {
        if (mounted) _terminal.write(String.fromCharCodes(bytes));
      });
    }
  }

  void _printBanner() {
    final t = widget.session.type;
    final isPs = t == SessionType.powerShell;
    final banner = [
      '\x1B[36m╔══════════════════════════════════════════════════════╗\x1B[0m\r\n',
      '\x1B[36m║\x1B[0m  \x1B[1;36mCyberTerm v1.0\x1B[0m  \x1B[90m— Advanced Terminal\x1B[0m                \x1B[36m║\x1B[0m\r\n',
      '\x1B[36m╚══════════════════════════════════════════════════════╝\x1B[0m\r\n',
      '\x1B[33m  รองรับภาษาไทย · Thai Language Supported ✓\x1B[0m\r\n',
      '\x1B[90m  Session: ${widget.session.title}  |  Type: ${t.name}\x1B[0m\r\n',
      if (isPs) '\x1B[90m  Tip: พิมพ์ chcp 65001 เพื่อเปิดใช้ UTF-8 รองรับภาษาไทยเต็มรูปแบบ\x1B[0m\r\n',
      '\r\n',
    ].join();
    _terminal.write(banner);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeProvider>().colors;
    return Column(
      children: [
        Expanded(
          child: TerminalView_(
            terminal: _terminal,
            controller: _controller,
            theme: _buildTerminalTheme(c),
            textStyle: TerminalStyle(
              fontSize: 13.5,
              fontFamily: c.fontFamily,
              // Thai font fallback chain for full Unicode / Thai glyph support
              fontFamilyFallback: const [
                'NotoSansThai',   // bundled Thai font (assets/fonts/)
                'Leelawadee UI',  // Windows built-in Thai
                'Tahoma',         // Windows fallback with Thai glyphs
                'Angsana New',    // Thai system font backup
                'monospace',
              ],
            ),
            onOutput: (data) {
              final session = widget.session;
              if (session.type == SessionType.powerShell) {
                session.psSession?.sendCommand(data);
              } else if (session.type == SessionType.ssh) {
                session.sshSession?.write(data);
              }
            },
          ),
        ),
        // Smart Command Bar with Autocomplete
        const AutocompleteBar(),
      ],
    );
  }

  TerminalTheme _buildTerminalTheme(CyberColors c) {
    return TerminalTheme(
      cursor:          c.terminalCursor,
      selection:       c.terminalSelection,
      foreground:      c.terminalText,
      background:      c.terminalBg,
      black:           const Color(0xFF000000),
      white:           const Color(0xFFCCCCCC),
      red:             const Color(0xFFFF3A6E),
      green:           const Color(0xFF00FF88),
      yellow:          const Color(0xFFFFE600),
      blue:            const Color(0xFF00B8FF),
      magenta:         const Color(0xFFBF00FF),
      cyan:            const Color(0xFF00FFD1),
      brightBlack:     const Color(0xFF666666),
      brightWhite:     const Color(0xFFFFFFFF),
      brightRed:       const Color(0xFFFF6B8A),
      brightGreen:     const Color(0xFF55FF99),
      brightYellow:    const Color(0xFFFFEF55),
      brightBlue:      const Color(0xFF55CCFF),
      brightMagenta:   const Color(0xFFDD55FF),
      brightCyan:      const Color(0xFF55FFE8),
      searchHitBackground:        const Color(0xFFFFE600),
      searchHitBackgroundCurrent: const Color(0xFFFF8800),
      searchHitForeground:        const Color(0xFF000000),
    );
  }
}

// ── AI Chat View ─────────────────────────────────────────────────
class AiChatView extends StatefulWidget {
  final TerminalSession session;
  const AiChatView({super.key, required this.session});
  @override
  State<AiChatView> createState() => _AiChatViewState();
}

class _AiChatViewState extends State<AiChatView> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final List<({String role, String text})> _messages = [];
  bool _loading = false;

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeProvider>().colors;
    final isGemini = widget.session.title.contains('Gemini');
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.all(16),
            itemCount: _messages.length,
            itemBuilder: (_, i) {
              final msg = _messages[i];
              return _ChatBubble(text: msg.text, isUser: msg.role == 'user', c: c);
            },
          ),
        ),
        if (_loading)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              SizedBox(width: 16, height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: c.primary)),
              const SizedBox(width: 8),
              Text('คิดอยู่… Thinking...', style: TextStyle(
                  color: c.textMuted, fontSize: 12, fontFamily: 'NotoSansThai')),
            ]),
          ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: c.surface,
              border: Border(top: BorderSide(color: c.border))),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _input,
                style: TextStyle(
                  fontFamily: 'NotoSansThai',
                  fontFamilyFallback: [c.fontFamily, 'Leelawadee UI'],
                  color: c.textPrimary, fontSize: 13,
                ),
                decoration: InputDecoration(
                  hintText: 'ถาม ${isGemini ? "Gemini" : "Codex"}… พิมพ์ภาษาไทยได้เลย',
                  hintStyle: TextStyle(color: c.textMuted, fontFamily: 'NotoSansThai'),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: c.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: c.border)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: c.primary)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  filled: true, fillColor: c.terminalBg,
                ),
                onSubmitted: (_) => _send(context, isGemini),
              ),
            ),
            const SizedBox(width: 8),
            _GlowButton(icon: Icons.send_rounded, color: c.primary,
                onTap: _loading ? null : () => _send(context, isGemini)),
          ]),
        ),
      ],
    );
  }

  void _send(BuildContext context, bool isGemini) async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    setState(() { _messages.add((role: 'user', text: text)); _loading = true; });
    _scrollToBottom();
    await Future.delayed(const Duration(seconds: 1));
    setState(() {
      _messages.add((role: 'assistant',
          text: '[${isGemini ? "Gemini" : "Codex"}] ตั้งค่า API key ใน Settings เพื่อเปิดใช้งาน AI\nSet your API key in Settings to enable AI responses.'));
      _loading = false;
    });
    _scrollToBottom();
  }
}

class _ChatBubble extends StatelessWidget {
  final String text;
  final bool isUser;
  final CyberColors c;
  const _ChatBubble({required this.text, required this.isUser, required this.c});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.7),
        decoration: BoxDecoration(
          color: isUser ? c.primary.withOpacity(0.15) : c.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isUser ? c.primary.withOpacity(0.4) : c.border),
        ),
        child: SelectableText(text, style: TextStyle(
          fontFamily: 'NotoSansThai',
          fontFamilyFallback: [c.fontFamily, 'Leelawadee UI'],
          color: c.textPrimary, fontSize: 13, height: 1.6,
        )),
      ),
    );
  }
}

class _GlowButton extends StatefulWidget {
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  const _GlowButton({required this.icon, required this.color, this.onTap});
  @override
  State<_GlowButton> createState() => _GlowButtonState();
}

class _GlowButtonState extends State<_GlowButton> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit:  (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 40, height: 40,
          decoration: BoxDecoration(
            color: _hovered ? widget.color.withOpacity(0.2) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: widget.color.withOpacity(_hovered ? 0.8 : 0.4)),
            boxShadow: _hovered ? [BoxShadow(color: widget.color.withOpacity(0.4), blurRadius: 12)] : [],
          ),
          child: Icon(widget.icon, color: widget.color, size: 18),
        ),
      ),
    );
  }
}
