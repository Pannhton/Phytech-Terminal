// lib/widgets/autocomplete_bar.dart
//
// Smart command input bar with:
//  • Real-time autocomplete dropdown (fuzzy match)
//  • Tab key completes to longest common prefix
//  • Arrow keys navigate suggestions
//  • Full Thai IME / Unicode input support
//  • Category badges & Thai descriptions
//  • Command history (↑↓ keys)
//  • "Example" chip shown on hover

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../themes/app_themes.dart';
import '../themes/theme_provider.dart';
import '../services/autocomplete_service.dart';
import '../services/session_manager.dart';

class AutocompleteBar extends StatefulWidget {
  const AutocompleteBar({super.key});

  @override
  State<AutocompleteBar> createState() => _AutocompleteBarState();
}

class _AutocompleteBarState extends State<AutocompleteBar> {
  final TextEditingController _ctrl   = TextEditingController();
  final FocusNode             _focus  = FocusNode();
  final ScrollController      _scroll = ScrollController();
  final LayerLink             _layer  = LayerLink();

  List<CommandSuggestion> _suggestions = [];
  int _selectedIndex = -1;
  OverlayEntry? _overlay;
  bool _overlayVisible = false;

  // ── history navigation ───────────────────────────────────────
  int _historyIdx = -1;
  String _draftText = '';

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_onTextChanged);
    _focus.addListener(() {
      if (!_focus.hasFocus) _hideOverlay();
    });
  }

  @override
  void dispose() {
    _removeOverlay();
    _ctrl.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ── Text change handler ─────────────────────────────────────
  void _onTextChanged() {
    final svc = context.read<AutocompleteService>();
    final text = _ctrl.text;
    setState(() {
      _selectedIndex = -1;
      _suggestions = svc.getSuggestions(text, limit: 12);
      _historyIdx = -1;
    });
    if (_suggestions.isNotEmpty && text.isNotEmpty) {
      _showOverlay();
    } else {
      _hideOverlay();
    }
  }

  // ── Key handling ────────────────────────────────────────────
  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;

    final key = event.logicalKey;

    // ↑ / ↓ — navigate history or suggestions
    if (key == LogicalKeyboardKey.arrowUp) {
      if (_overlayVisible && _suggestions.isNotEmpty) {
        setState(() {
          _selectedIndex = (_selectedIndex - 1).clamp(0, _suggestions.length - 1);
        });
        _scrollToSelected();
        return KeyEventResult.handled;
      } else {
        _navigateHistory(up: true);
        return KeyEventResult.handled;
      }
    }

    if (key == LogicalKeyboardKey.arrowDown) {
      if (_overlayVisible && _suggestions.isNotEmpty) {
        setState(() {
          _selectedIndex = (_selectedIndex + 1).clamp(0, _suggestions.length - 1);
        });
        _scrollToSelected();
        return KeyEventResult.handled;
      } else {
        _navigateHistory(up: false);
        return KeyEventResult.handled;
      }
    }

    // Tab — autocomplete to common prefix or selected
    if (key == LogicalKeyboardKey.tab) {
      if (_selectedIndex >= 0 && _selectedIndex < _suggestions.length) {
        _applyCompletion(_suggestions[_selectedIndex].command);
      } else {
        final svc = context.read<AutocompleteService>();
        final completed = svc.tabComplete(_ctrl.text);
        if (completed != null) _applyCompletion(completed);
      }
      return KeyEventResult.handled;
    }

    // Enter — run selected or current text
    if (key == LogicalKeyboardKey.enter) {
      if (_selectedIndex >= 0 && _selectedIndex < _suggestions.length) {
        _applyCompletion(_suggestions[_selectedIndex].command);
        Future.microtask(_submit);
      } else {
        _submit();
      }
      return KeyEventResult.handled;
    }

    // Escape — close overlay
    if (key == LogicalKeyboardKey.escape) {
      _hideOverlay();
      setState(() => _selectedIndex = -1);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void _applyCompletion(String command) {
    _ctrl.value = TextEditingValue(
      text: command,
      selection: TextSelection.collapsed(offset: command.length),
    );
    _hideOverlay();
    setState(() => _selectedIndex = -1);
  }

  void _submit() {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;

    final svc  = context.read<AutocompleteService>();
    final mgr  = context.read<SessionManager>();

    svc.addToHistory(text);
    mgr.sendToActive(text);
    _ctrl.clear();
    _hideOverlay();
    setState(() {
      _suggestions  = [];
      _selectedIndex = -1;
      _historyIdx   = -1;
    });
  }

  void _navigateHistory({bool up = true}) {
    final svc = context.read<AutocompleteService>();
    final history = svc.getSuggestions('', limit: 200)
        .where((s) => s.category == 'history')
        .map((s) => s.command)
        .toList();
    if (history.isEmpty) return;

    if (up) {
      if (_historyIdx == -1) _draftText = _ctrl.text;
      _historyIdx = (_historyIdx + 1).clamp(0, history.length - 1);
    } else {
      _historyIdx = _historyIdx - 1;
      if (_historyIdx < 0) {
        _historyIdx = -1;
        _applyCompletion(_draftText);
        return;
      }
    }

    _applyCompletion(history[_historyIdx]);
  }

  void _scrollToSelected() {
    if (_selectedIndex < 0) return;
    final itemH = 58.0;
    _scroll.animateTo(
      (_selectedIndex * itemH).clamp(0.0, _scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOut,
    );
  }

  // ── Overlay ─────────────────────────────────────────────────
  void _showOverlay() {
    if (_overlayVisible) {
      _overlay?.markNeedsBuild();
      return;
    }
    _overlayVisible = true;
    _overlay = OverlayEntry(builder: (_) => _buildOverlayWidget());
    Overlay.of(context).insert(_overlay!);
  }

  void _hideOverlay() {
    if (!_overlayVisible) return;
    _overlayVisible = false;
    _overlay?.remove();
    _overlay = null;
  }

  void _removeOverlay() {
    _overlay?.remove();
    _overlay = null;
    _overlayVisible = false;
  }

  Widget _buildOverlayWidget() {
    return _SuggestionOverlay(
      layer: _layer,
      suggestions: _suggestions,
      selectedIndex: _selectedIndex,
      scrollController: _scroll,
      onSelect: (s) {
        _applyCompletion(s.command);
        _focus.requestFocus();
      },
      onHoverIndex: (i) => setState(() => _selectedIndex = i),
    );
  }

  // ── Build ────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeProvider>().colors;

    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.border, width: 1)),
      ),
      child: Row(
        children: [
          // PS prompt indicator
          _PromptLabel(c: c),

          // ── Input field ───────────────────────────────────
          Expanded(
            child: CompositedTransformTarget(
              link: _layer,
              child: KeyboardListener(
                focusNode: FocusNode(), // wrapper for key events
                onKeyEvent: (e) => _handleKey(_focus, e),
                child: Focus(
                  onKeyEvent: _handleKey,
                  child: TextField(
                    controller: _ctrl,
                    focusNode: _focus,
                    // ─ Thai & Unicode support ─
                    // Flutter TextField natively supports Thai IME via Windows TSF
                    // No extra configuration needed — just ensure font fallback
                    style: TextStyle(
                      fontFamily: c.fontFamily,
                      fontFamilyFallback: const [
                        'NotoSansThai',    // bundled Thai font
                        'Leelawadee UI',   // Windows built-in Thai
                        'Tahoma',          // fallback with Thai glyphs
                        'monospace',
                      ],
                      color: c.textPrimary,
                      fontSize: 13.5,
                    ),
                    cursorColor: c.primary,
                    cursorWidth: 2,
                    decoration: InputDecoration(
                      hintText: 'พิมพ์คำสั่ง… (Tab=เติมอัตโนมัติ, ↑↓=ประวัติ, Thai supported)',
                      hintStyle: TextStyle(
                        color: c.textMuted,
                        fontSize: 12,
                        fontFamily: 'NotoSansThai',
                        fontFamilyFallback: const ['Leelawadee UI', 'Tahoma'],
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                ),
              ),
            ),
          ),

          // ── Controls ──────────────────────────────────────
          _BarControls(
            c: c,
            onClear: () {
              _ctrl.clear();
              _hideOverlay();
            },
            onSend: _submit,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────
//  Overlay widget (rendered in Overlay layer above terminal)
// ─────────────────────────────────────────────────────────────────

class _SuggestionOverlay extends StatelessWidget {
  final LayerLink layer;
  final List<CommandSuggestion> suggestions;
  final int selectedIndex;
  final ScrollController scrollController;
  final void Function(CommandSuggestion) onSelect;
  final void Function(int) onHoverIndex;

  const _SuggestionOverlay({
    required this.layer,
    required this.suggestions,
    required this.selectedIndex,
    required this.scrollController,
    required this.onSelect,
    required this.onHoverIndex,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeProvider>().colors;
    final maxH = (suggestions.length * 58.0).clamp(0.0, 340.0);

    return Positioned(
      width: 0, height: 0,
      child: CompositedTransformFollower(
        link: layer,
        showWhenUnlinked: false,
        offset: Offset(0, -maxH - 6),   // appears ABOVE the input bar
        child: Align(
          alignment: Alignment.bottomLeft,
          child: Material(
            color: Colors.transparent,
            child: Container(
              width: 600,
              constraints: BoxConstraints(maxHeight: maxH),
              decoration: BoxDecoration(
                color: c.surfaceAlt,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: c.primary.withOpacity(0.3), width: 1),
                boxShadow: [
                  BoxShadow(
                    color: c.primaryGlow,
                    blurRadius: 20,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: ListView.builder(
                  controller: scrollController,
                  itemCount: suggestions.length,
                  itemExtent: 58,
                  padding: EdgeInsets.zero,
                  itemBuilder: (context, i) {
                    return _SuggestionTile(
                      suggestion: suggestions[i],
                      isSelected: i == selectedIndex,
                      c: c,
                      onTap: () => onSelect(suggestions[i]),
                      onHover: (v) { if (v) onHoverIndex(i); },
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────
//  Individual suggestion tile
// ─────────────────────────────────────────────────────────────────

class _SuggestionTile extends StatefulWidget {
  final CommandSuggestion suggestion;
  final bool isSelected;
  final CyberColors c;
  final VoidCallback onTap;
  final ValueChanged<bool> onHover;

  const _SuggestionTile({
    required this.suggestion,
    required this.isSelected,
    required this.c,
    required this.onTap,
    required this.onHover,
  });

  @override
  State<_SuggestionTile> createState() => _SuggestionTileState();
}

class _SuggestionTileState extends State<_SuggestionTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c     = widget.c;
    final s     = widget.suggestion;
    final active = widget.isSelected || _hovered;

    return MouseRegion(
      onEnter: (_) { setState(() => _hovered = true);  widget.onHover(true); },
      onExit:  (_) { setState(() => _hovered = false); widget.onHover(false); },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          height: 58,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: active ? c.primary.withOpacity(0.1) : Colors.transparent,
            border: Border(
              left: BorderSide(
                color: active ? c.primary : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          child: Row(
            children: [
              // ── Category badge ───────────────────────────
              _CategoryBadge(category: s.category, c: c),
              const SizedBox(width: 10),

              // ── Command + description ────────────────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      s.command,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: c.fontFamily,
                        fontFamilyFallback: const ['NotoSansThai', 'Leelawadee UI', 'Tahoma'],
                        fontSize: 12.5,
                        color: active ? c.primary : c.textPrimary,
                        fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        // Thai font first for description
                        fontFamily: 'NotoSansThai',
                        fontFamilyFallback: [c.fontFamily, 'Leelawadee UI', 'Tahoma'],
                        fontSize: 10.5,
                        color: active ? c.textSecondary : c.textMuted,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),

              // ── Example chip ─────────────────────────────
              if (s.example != null && (active))
                _ExampleChip(example: s.example!, c: c),

              // ── Tab hint ─────────────────────────────────
              if (active)
                Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    border: Border.all(color: c.border),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text('Tab',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9,
                      color: c.textMuted,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────
//  Category badge
// ─────────────────────────────────────────────────────────────────

class _CategoryBadge extends StatelessWidget {
  final String category;
  final CyberColors c;

  const _CategoryBadge({required this.category, required this.c});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (category) {
      'ps'      => ('PS',     const Color(0xFF00B4D8)),
      'fs'      => ('FS',     const Color(0xFF48CAE4)),
      'net'     => ('NET',    const Color(0xFF0096C7)),
      'sys'     => ('SYS',    const Color(0xFF90E0EF)),
      'git'     => ('GIT',    const Color(0xFFF4845F)),
      'npm'     => ('NPM',    const Color(0xFFCB3837)),
      'python'  => ('PY',     const Color(0xFF4B8BBE)),
      'docker'  => ('🐳',     const Color(0xFF2496ED)),
      'k8s'     => ('K8S',    const Color(0xFF326CE5)),
      'ssh'     => ('SSH',    const Color(0xFF00C896)),
      'thai'    => ('🇹🇭',    const Color(0xFFFF6B6B)),
      'history' => ('⏱',     c.accent),
      _         => ('CMD',    c.textMuted),
    };

    return Container(
      width: 36, height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: label.length > 3 ? 12 : 9,
          color: color,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────
//  Example chip
// ─────────────────────────────────────────────────────────────────

class _ExampleChip extends StatelessWidget {
  final String example;
  final CyberColors c;

  const _ExampleChip({required this.example, required this.c});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      constraints: const BoxConstraints(maxWidth: 160),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: c.border),
      ),
      child: Text(
        example,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: c.fontFamily,
          fontSize: 9.5,
          color: c.textMuted,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────
//  Prompt label (left side of bar)
// ─────────────────────────────────────────────────────────────────

class _PromptLabel extends StatelessWidget {
  final CyberColors c;
  const _PromptLabel({required this.c});

  @override
  Widget build(BuildContext context) {
    final mgr = context.watch<SessionManager>();
    final session = mgr.activeSession;

    final icon = session?.icon ?? 'TERM';
    final color = switch (session?.type) {
      SessionType.powerShell => c.primary,
      SessionType.cmd => c.primary,
      SessionType.wsl => c.accent,
      SessionType.ssh => c.secondary,
      _ => c.textMuted,
    };

    return Container(
      width: 52,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: c.border)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(icon, style: const TextStyle(fontSize: 14)),
          Text('›', style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────
//  Bar controls (right side)
// ─────────────────────────────────────────────────────────────────

class _BarControls extends StatelessWidget {
  final CyberColors c;
  final VoidCallback onClear;
  final VoidCallback onSend;

  const _BarControls({
    required this.c,
    required this.onClear,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _CtrlBtn(icon: Icons.backspace_outlined, tooltip: 'ล้าง · Clear', color: c.textMuted, onTap: onClear),
        _CtrlBtn(icon: Icons.send_rounded, tooltip: 'ส่งคำสั่ง · Send (Enter)', color: c.primary, onTap: onSend),
        const SizedBox(width: 4),
      ],
    );
  }
}

class _CtrlBtn extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;
  const _CtrlBtn({required this.icon, required this.tooltip, required this.color, required this.onTap});

  @override
  State<_CtrlBtn> createState() => _CtrlBtnState();
}

class _CtrlBtnState extends State<_CtrlBtn> {
  bool _h = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _h = true),
        onExit:  (_) => setState(() => _h = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 36, height: 36,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: _h ? widget.color.withOpacity(0.15) : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: _h ? widget.color.withOpacity(0.6) : Colors.transparent),
            ),
            child: Icon(widget.icon, color: _h ? widget.color : widget.color.withOpacity(0.5), size: 16),
          ),
        ),
      ),
    );
  }
}

