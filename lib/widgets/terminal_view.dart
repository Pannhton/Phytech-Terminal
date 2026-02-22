// lib/widgets/terminal_view.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:webview_windows/webview_windows.dart';
import 'package:xterm/xterm.dart' as xterm;
import '../themes/app_themes.dart';
import '../themes/theme_provider.dart';
import '../services/ai_service.dart';
import '../services/session_manager.dart';
import 'autocomplete_bar.dart';

String _normalizeLocalOutputText(String input) {
  if (input.isEmpty) return input;
  final sb = StringBuffer();
  int prev = 0;
  for (var i = 0; i < input.length; i++) {
    final ch = input.codeUnitAt(i);
    if (ch == 0x0A) {
      if (prev != 0x0D) sb.write('\r');
      sb.write('\n');
    } else {
      sb.writeCharCode(ch);
    }
    prev = ch;
  }
  var normalized = sb.toString();
  normalized =
      normalized.replaceAll(RegExp(r'__ct_resize\\s+\\d+\\s+\\d+'), '');
  normalized =
      normalized.replaceAll(RegExp(r'mode con: cols=\\d+ lines=\\d+'), '');
  normalized = normalized.replaceAll(RegExp(r'stty cols \\d+ rows \\d+'), '');
  normalized = normalized.replaceAll(
      RegExp(r'\\$env:COLUMNS=\\d+;?\\$env:LINES=\\d+;?'), '');
  return normalized;
}

String _buildSessionBanner(TerminalSession session) {
  final t = session.type;
  final tip = switch (t) {
    SessionType.powerShell => 'Tip: UTF-8 enabled (PowerShell bridge mode)',
    SessionType.cmd => 'Tip: UTF-8 enabled (CMD)',
    SessionType.wsl => 'Tip: UTF-8 enabled (WSL)',
    _ => null,
  };
  return [
    '\x1B[36m============================================================\x1B[0m\r\n',
    '\x1B[36m|  \x1B[1;36mCyberTerm v1.0\x1B[0m  \x1B[90m- Advanced Terminal\x1B[0m                \x1B[36m|\x1B[0m\r\n',
    '\x1B[36m============================================================\x1B[0m\r\n',
    '\x1B[33m  Thai language support enabled\x1B[0m\r\n',
    '\x1B[90m  Session: ${session.title}  |  Type: ${t.name}\x1B[0m\r\n',
    if (tip != null) '\x1B[90m  $tip\x1B[0m\r\n',
    '\r\n',
  ].join();
}

const _webTerminalHtmlAsset = 'assets/web/web_terminal.html';
const _webTerminalJsAsset = 'assets/web/xtermBundle.js';
const _webTerminalCssAsset = 'assets/web/xtermModule.css';
const _webTerminalThaiFontAsset = 'assets/fonts/NotoSansThai-Regular.ttf';

Future<void> _copyAssetToFile({
  required String assetPath,
  required String filePath,
}) async {
  final data = await rootBundle.load(assetPath);
  final file = File(filePath);
  if (!await file.parent.exists()) {
    await file.parent.create(recursive: true);
  }
  await file.writeAsBytes(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    flush: true,
  );
}

Future<String> _prepareWebTerminalRuntimeFiles() async {
  final runtimeDir = Directory(
    '${Directory.systemTemp.path}${Platform.pathSeparator}cyberterm_web_terminal',
  );

  if (!await runtimeDir.exists()) {
    await runtimeDir.create(recursive: true);
  }

  final htmlPath =
      '${runtimeDir.path}${Platform.pathSeparator}web_terminal.html';
  final jsPath = '${runtimeDir.path}${Platform.pathSeparator}xtermBundle.js';
  final cssPath = '${runtimeDir.path}${Platform.pathSeparator}xtermModule.css';
  final thaiFontPath =
      '${runtimeDir.path}${Platform.pathSeparator}NotoSansThai-Regular.ttf';

  await _copyAssetToFile(assetPath: _webTerminalHtmlAsset, filePath: htmlPath);
  await _copyAssetToFile(assetPath: _webTerminalJsAsset, filePath: jsPath);
  await _copyAssetToFile(assetPath: _webTerminalCssAsset, filePath: cssPath);
  await _copyAssetToFile(
    assetPath: _webTerminalThaiFontAsset,
    filePath: thaiFontPath,
  );

  return htmlPath;
}

class TerminalView extends StatelessWidget {
  final TerminalSession session;

  const TerminalView({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    if (Platform.isWindows) {
      return _WindowsTerminalView(session: session);
    }
    return _XtermTerminalView(session: session);
  }
}

class _XtermTerminalView extends StatefulWidget {
  final TerminalSession session;

  const _XtermTerminalView({required this.session});

  @override
  State<_XtermTerminalView> createState() => _XtermTerminalViewState();
}

class _XtermTerminalViewState extends State<_XtermTerminalView> {
  late xterm.Terminal _terminal;
  late xterm.TerminalController _controller;
  final FocusNode _terminalFocusNode = FocusNode();
  final GlobalKey<xterm.TerminalViewState> _terminalViewKey =
      GlobalKey<xterm.TerminalViewState>();
  Timer? _resizeTimer;
  int _pendingCols = 0;
  int _pendingRows = 0;
  int _pendingPw = 0;
  int _pendingPh = 0;

  @override
  void initState() {
    super.initState();
    _terminal = xterm.Terminal(maxLines: 10000);
    _controller = xterm.TerminalController();
    _configureTerminalModes();
    _setupStream();
    _setupInput();
    _printBanner();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusAndRequestKeyboard();
    });
  }

  void _focusAndRequestKeyboard() {
    _terminalFocusNode.requestFocus();
    _terminalViewKey.currentState?.requestKeyboard();
  }

  void _configureTerminalModes() {
    if (widget.session.type != SessionType.ssh) {
      // Enable linefeed mode to force LF -> CRLF so new lines start at column 0.
      _terminal.write('\x1b[20h');
    }
  }

  void _setupStream() {
    final session = widget.session;
    if (session.type != SessionType.ssh && session.localSession != null) {
      session.localSession!.outputStream.listen((data) {
        if (!mounted) return;
        _terminal.write(_normalizeLocalOutputText(data));
        if (session.localSession!.hasInteractivePty &&
            !_terminalFocusNode.hasFocus) {
          _focusAndRequestKeyboard();
        }
      });
    } else if (session.type == SessionType.ssh && session.sshSession != null) {
      session.sshSession!.outputStream.listen((bytes) {
        if (mounted) _terminal.write(utf8.decode(bytes, allowMalformed: true));
      });
    }
  }

  void _setupInput() {
    _terminal.onOutput = (data) {
      final session = widget.session;
      if (session.type == SessionType.ssh) {
        session.sshSession?.write(data);
      } else {
        session.localSession?.write(data);
      }
    };

    _terminal.onResize = (w, h, pw, ph) {
      final session = widget.session;
      if (session.type == SessionType.ssh) {
        _pendingCols = w;
        _pendingRows = h;
        _pendingPw = pw;
        _pendingPh = ph;
        _resizeTimer?.cancel();
        _resizeTimer = Timer(const Duration(milliseconds: 120), () {
          session.sshSession
              ?.resize(_pendingCols, _pendingRows, _pendingPw, _pendingPh);
        });
        return;
      }

      session.localSession?.resize(w, h);
    };

    _terminal.onTitleChange = (title) {
      final trimmed = title.trim();
      if (trimmed.isEmpty) return;
      widget.session.title = trimmed;
      if (mounted) {
        context.read<SessionManager>().refresh();
      }
    };
  }

  KeyEventResult _handleTerminalKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent) {
      final isCtrl = HardwareKeyboard.instance.isControlPressed;
      final isShift = HardwareKeyboard.instance.isShiftPressed;
      if (isCtrl && isShift && event.logicalKey == LogicalKeyboardKey.keyC) {
        final selection = _controller.selection;
        if (selection != null) {
          final text = _terminal.buffer.getText(selection);
          if (text.isNotEmpty) {
            Clipboard.setData(ClipboardData(text: text));
            return KeyEventResult.handled;
          }
        }
      }
    }
    return KeyEventResult.ignored;
  }

  void _printBanner() {
    _terminal.write(_buildSessionBanner(widget.session));
  }

  @override
  void dispose() {
    _resizeTimer?.cancel();
    _controller.dispose();
    _terminalFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeProvider>().colors;
    return Column(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => _focusAndRequestKeyboard(),
            child: xterm.TerminalView(
              key: _terminalViewKey,
              _terminal,
              controller: _controller,
              focusNode: _terminalFocusNode,
              autofocus: true,
              theme: _buildTerminalTheme(c),
              onKeyEvent: _handleTerminalKeyEvent,
              keyboardType: TextInputType.text,
              deleteDetection: Platform.isWindows,
              shortcuts: {
                ...xterm.defaultTerminalShortcuts,
                const SingleActivator(
                  LogicalKeyboardKey.keyC,
                  control: true,
                  shift: true,
                ): CopySelectionTextIntent.copy,
              },
              textStyle: const xterm.TerminalStyle(
                fontSize: 13.5,
                // Thai font fallback chain for full Unicode / Thai glyph support.
                fontFamily: 'Cascadia Code',
                fontFamilyFallback: [
                  'Cascadia Mono',
                  'Consolas',
                  'NotoSansThai', // bundled Thai font (assets/fonts/)
                  'Leelawadee UI', // Windows built-in Thai
                  'Tahoma', // Windows fallback with Thai glyphs
                  'monospace',
                ],
              ),
            ),
          ),
        ),
        // Smart Command Bar with Autocomplete
        const AutocompleteBar(),
      ],
    );
  }

  xterm.TerminalTheme _buildTerminalTheme(CyberColors c) {
    return xterm.TerminalTheme(
      cursor: c.terminalCursor,
      selection: c.terminalSelection,
      foreground: c.terminalText,
      background: c.terminalBg,
      black: const Color(0xFF000000),
      white: const Color(0xFFCCCCCC),
      red: const Color(0xFFFF3A6E),
      green: const Color(0xFF00FF88),
      yellow: const Color(0xFFFFE600),
      blue: const Color(0xFF00B8FF),
      magenta: const Color(0xFFBF00FF),
      cyan: const Color(0xFF00FFD1),
      brightBlack: const Color(0xFF666666),
      brightWhite: const Color(0xFFFFFFFF),
      brightRed: const Color(0xFFFF6B8A),
      brightGreen: const Color(0xFF55FF99),
      brightYellow: const Color(0xFFFFEF55),
      brightBlue: const Color(0xFF55CCFF),
      brightMagenta: const Color(0xFFDD55FF),
      brightCyan: const Color(0xFF55FFE8),
      searchHitBackground: const Color(0xFFFFE600),
      searchHitBackgroundCurrent: const Color(0xFFFF8800),
      searchHitForeground: const Color(0xFF000000),
    );
  }
}

class _WindowsTerminalView extends StatefulWidget {
  final TerminalSession session;

  const _WindowsTerminalView({required this.session});

  @override
  State<_WindowsTerminalView> createState() => _WindowsTerminalViewState();
}

class _WindowsTerminalViewState extends State<_WindowsTerminalView> {
  final WebviewController _webController = WebviewController();
  StreamSubscription<dynamic>? _webMessageSub;
  StreamSubscription? _localOutputSub;
  StreamSubscription? _sshOutputSub;
  Timer? _resizeTimer;
  Timer? _readyTimeout;
  Timer? _focusPulseTimer;

  bool _initialized = false;
  bool _ready = false;
  bool _bannerPrinted = false;
  bool _useFlutterFallback = false;
  String? _initError;

  final List<String> _pendingWrites = <String>[];

  int _pendingCols = 0;
  int _pendingRows = 0;
  int _pendingPw = 0;
  int _pendingPh = 0;

  @override
  void initState() {
    super.initState();
    _setupSessionStreams();
    _initializeWebView();
  }

  void _setupSessionStreams() {
    final session = widget.session;
    if (session.type != SessionType.ssh && session.localSession != null) {
      _localOutputSub = session.localSession!.outputStream.listen((data) {
        if (!mounted) return;
        _writeTerminal(_normalizeLocalOutputText(data));
      });
    } else if (session.type == SessionType.ssh && session.sshSession != null) {
      _sshOutputSub = session.sshSession!.outputStream.listen((bytes) {
        if (!mounted) return;
        _writeTerminal(utf8.decode(bytes, allowMalformed: true));
      });
    }
  }

  Future<void> _closeSessionStreams() async {
    await _localOutputSub?.cancel();
    await _sshOutputSub?.cancel();
    _localOutputSub = null;
    _sshOutputSub = null;
  }

  Future<void> _activateFlutterFallback(String reason) async {
    if (_useFlutterFallback) return;
    _resizeTimer?.cancel();
    _readyTimeout?.cancel();
    _readyTimeout = null;
    _ready = false;
    _initError = reason;
    _pendingWrites.clear();

    await _webMessageSub?.cancel();
    _webMessageSub = null;
    await _closeSessionStreams();
    await _webController.dispose();

    if (!mounted) return;
    setState(() => _useFlutterFallback = true);
  }

  Future<void> _initializeWebView() async {
    try {
      final webViewVersion = await WebviewController.getWebViewVersion();
      if (webViewVersion == null) {
        unawaited(_activateFlutterFallback(
          'WebView2 Runtime is missing. Falling back to Flutter renderer.',
        ));
        return;
      }

      await _webController.initialize();
      _webMessageSub = _webController.webMessage.listen(
        _onWebMessage,
        onError: (_) {},
      );
      final htmlPath = await _prepareWebTerminalRuntimeFiles();
      await _webController.loadUrl(Uri.file(htmlPath).toString());
      if (!mounted) return;
      setState(() => _initialized = true);
      _readyTimeout?.cancel();
      _readyTimeout = Timer(const Duration(seconds: 6), () {
        if (_ready || _useFlutterFallback) return;
        unawaited(_activateFlutterFallback(
          'Web terminal did not initialize in time. Falling back to Flutter renderer.',
        ));
      });
    } catch (e) {
      unawaited(_activateFlutterFallback(
        'Failed to initialize web terminal: $e',
      ));
    }
  }

  void _onWebMessage(dynamic message) {
    Map<dynamic, dynamic>? data;
    if (message is Map<dynamic, dynamic>) {
      data = message;
    } else if (message is String) {
      try {
        final decoded = jsonDecode(message);
        if (decoded is Map<dynamic, dynamic>) {
          data = decoded;
        }
      } catch (_) {}
    }
    if (data == null) return;

    final type = '${data['type'] ?? ''}';

    if (type == 'ready') {
      _readyTimeout?.cancel();
      _readyTimeout = null;
      _ready = true;
      _emitResizeFromMessage(data);
      _flushPendingWrites();
      _printBannerOnce();
      _focusWebTerminal();
      _scheduleFocusPulse();
      return;
    }

    if (type == 'error') {
      final message = (data['message'] ?? 'Unknown renderer error').toString();
      unawaited(_activateFlutterFallback(
        'Web terminal error: $message',
      ));
      return;
    }

    if (type == 'input') {
      final text = data['data'];
      if (text is String) {
        _sendInput(text);
      }
      return;
    }

    if (type == 'resize') {
      _emitResizeFromMessage(data);
      return;
    }

    if (type == 'title') {
      final title = (data['title'] ?? '').toString().trim();
      if (title.isEmpty) return;
      widget.session.title = title;
      if (mounted) {
        context.read<SessionManager>().refresh();
      }
    }
  }

  void _emitResizeFromMessage(Map<dynamic, dynamic> message) {
    final cols = (message['cols'] as num?)?.toInt() ?? 0;
    final rows = (message['rows'] as num?)?.toInt() ?? 0;
    final pixelWidth = (message['pixelWidth'] as num?)?.toInt() ?? 0;
    final pixelHeight = (message['pixelHeight'] as num?)?.toInt() ?? 0;
    if (cols <= 0 || rows <= 0) return;

    final session = widget.session;
    if (session.type == SessionType.ssh) {
      _pendingCols = cols;
      _pendingRows = rows;
      _pendingPw = pixelWidth;
      _pendingPh = pixelHeight;
      _resizeTimer?.cancel();
      _resizeTimer = Timer(const Duration(milliseconds: 120), () {
        session.sshSession
            ?.resize(_pendingCols, _pendingRows, _pendingPw, _pendingPh);
      });
      return;
    }

    session.localSession?.resize(cols, rows);
  }

  void _sendInput(String data) {
    final session = widget.session;
    if (session.type == SessionType.ssh) {
      session.sshSession?.write(data);
    } else {
      session.localSession?.write(data);
    }
  }

  void _printBannerOnce() {
    if (_bannerPrinted) return;
    _bannerPrinted = true;
    _writeTerminal(_buildSessionBanner(widget.session));
  }

  void _writeTerminal(String text) {
    if (_useFlutterFallback) return;
    if (!_ready) {
      _pendingWrites.add(text);
      return;
    }

    final payload = jsonEncode(text);
    unawaited(_webController.executeScript(
      'if (window.cyberterm) { window.cyberterm.write($payload); }',
    ));
  }

  void _flushPendingWrites() {
    if (!_ready || _pendingWrites.isEmpty) return;
    for (final data in _pendingWrites) {
      final payload = jsonEncode(data);
      unawaited(_webController.executeScript(
        'if (window.cyberterm) { window.cyberterm.write($payload); }',
      ));
    }
    _pendingWrites.clear();
  }

  void _focusWebTerminal() {
    if (_useFlutterFallback || !_initialized) return;
    unawaited(_webController.executeScript(
      'if (window.cyberterm) { window.cyberterm.focus(); }',
    ));
  }

  void _scheduleFocusPulse() {
    _focusPulseTimer?.cancel();
    var ticks = 0;
    _focusPulseTimer = Timer.periodic(const Duration(milliseconds: 300), (
      timer,
    ) {
      if (!mounted || _useFlutterFallback || !_initialized) {
        timer.cancel();
        return;
      }
      _focusWebTerminal();
      ticks++;
      if (ticks >= 8) {
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    _resizeTimer?.cancel();
    _readyTimeout?.cancel();
    _focusPulseTimer?.cancel();
    _webMessageSub?.cancel();
    unawaited(_closeSessionStreams());
    if (!_useFlutterFallback) {
      unawaited(_webController.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeProvider>().colors;

    if (_useFlutterFallback) {
      return _XtermTerminalView(session: widget.session);
    }

    if (_initError != null) {
      return Column(
        children: [
          Expanded(
            child: Container(
              color: c.terminalBg,
              alignment: Alignment.center,
              padding: const EdgeInsets.all(16),
              child: Text(
                _initError!,
                style: TextStyle(color: c.textPrimary, fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ),
          ),
          const AutocompleteBar(),
        ],
      );
    }

    if (!_initialized) {
      return Column(
        children: [
          Expanded(
            child: Container(
              color: c.terminalBg,
              alignment: Alignment.center,
              child: CircularProgressIndicator(color: c.primary),
            ),
          ),
          const AutocompleteBar(),
        ],
      );
    }

    return Column(
      children: [
        Expanded(
          child: Container(
            color: c.terminalBg,
            child: Webview(_webController),
          ),
        ),
        const AutocompleteBar(),
      ],
    );
  }
}

// === AI Chat View ============================================================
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
              return _ChatBubble(
                  text: msg.text, isUser: msg.role == 'user', c: c);
            },
          ),
        ),
        if (_loading)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: c.primary)),
              const SizedBox(width: 8),
              Text('กำลังคิด... Thinking...',
                  style: TextStyle(
                      color: c.textMuted,
                      fontSize: 12,
                      fontFamily: 'NotoSansThai')),
            ]),
          ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: c.surface,
              border: Border(top: BorderSide(color: c.border))),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _input,
                style: TextStyle(
                  fontFamily: 'NotoSansThai',
                  fontFamilyFallback: [c.fontFamily, 'Leelawadee UI'],
                  color: c.textPrimary,
                  fontSize: 13,
                ),
                decoration: InputDecoration(
                  hintText:
                      'ถาม ${isGemini ? "Gemini" : "Codex"}: พิมพ์ภาษาไทยได้เลย',
                  hintStyle:
                      TextStyle(color: c.textMuted, fontFamily: 'NotoSansThai'),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: c.border)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: c.border)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: c.primary)),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  filled: true,
                  fillColor: c.terminalBg,
                ),
                onSubmitted: (_) => _send(context, isGemini),
              ),
            ),
            const SizedBox(width: 8),
            _GlowButton(
                icon: Icons.send_rounded,
                color: c.primary,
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
    setState(() {
      _messages.add((role: 'user', text: text));
      _loading = true;
    });
    _scrollToBottom();
    await Future.delayed(const Duration(seconds: 1));
    setState(() {
      final ai = context.read<AiService>();
      final hasKey = isGemini ? ai.hasGeminiKey : ai.hasOpenAiKey;
      final provider = isGemini ? 'Gemini' : 'OpenAI';
      final message = hasKey
          ? '[$provider] API key configured. AI integration is not wired yet.'
          : 'Set your $provider API key in Settings to enable AI responses.';
      _messages.add((role: 'assistant', text: message));
      _loading = false;
    });
    _scrollToBottom();
  }
}

class _ChatBubble extends StatelessWidget {
  final String text;
  final bool isUser;
  final CyberColors c;
  const _ChatBubble(
      {required this.text, required this.isUser, required this.c});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.7),
        decoration: BoxDecoration(
          color: isUser ? c.primary.withOpacity(0.15) : c.surface,
          borderRadius: BorderRadius.circular(10),
          border:
              Border.all(color: isUser ? c.primary.withOpacity(0.4) : c.border),
        ),
        child: SelectableText(text,
            style: TextStyle(
              fontFamily: 'NotoSansThai',
              fontFamilyFallback: [c.fontFamily, 'Leelawadee UI'],
              color: c.textPrimary,
              fontSize: 13,
              height: 1.6,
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
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color:
                _hovered ? widget.color.withOpacity(0.2) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
                color: widget.color.withOpacity(_hovered ? 0.8 : 0.4)),
            boxShadow: _hovered
                ? [
                    BoxShadow(
                        color: widget.color.withOpacity(0.4), blurRadius: 12)
                  ]
                : [],
          ),
          child: Icon(widget.icon, color: widget.color, size: 18),
        ),
      ),
    );
  }
}
