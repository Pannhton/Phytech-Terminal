import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/session_manager.dart';
import '../themes/app_themes.dart';
import '../themes/theme_provider.dart';
import '../widgets/terminal_view.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _viewIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<SessionManager>().ensureDefaultSession();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final c = theme.colors;
    final mgr = context.watch<SessionManager>();
    final session = mgr.activeSession;

    return Scaffold(
      backgroundColor: c.background,
      body: Column(
        children: [
          _TitleBar(c: c),
          _Toolbar(
            c: c,
            sessions: mgr.sessions,
            activeIndex: mgr.activeIndex,
            viewIndex: _viewIndex,
            onSelectSession: mgr.setActiveIndex,
            onCloseSession: mgr.closeSession,
            onNewPs: mgr.createPowerShellSession,
            onNewSsh: mgr.createSshSession,
            onViewChange: (i) => setState(() => _viewIndex = i),
            onToggleTheme: theme.toggleTheme,
          ),
          Expanded(
            child: session == null
                ? _EmptyState(c: c, onNew: mgr.createPowerShellSession)
                : (_viewIndex == 0
                    ? TerminalView(session: session)
                    : AiChatView(session: session)),
          ),
        ],
      ),
    );
  }
}

class _TitleBar extends StatelessWidget {
  final CyberColors c;

  const _TitleBar({required this.c});

  @override
  Widget build(BuildContext context) {
    final buttonColors = WindowButtonColors(
      iconNormal: c.textMuted,
      iconMouseOver: c.textPrimary,
      iconMouseDown: c.textPrimary,
      mouseOver: c.surfaceAlt,
      mouseDown: c.surface,
      normal: c.surface,
    );

    return WindowTitleBarBox(
      child: Container(
        height: 36,
        color: c.surface,
        child: Row(
          children: [
            Expanded(
              child: MoveWindow(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: c.primary,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'CyberTerm',
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            MinimizeWindowButton(colors: buttonColors),
            MaximizeWindowButton(colors: buttonColors),
            CloseWindowButton(colors: buttonColors),
          ],
        ),
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  final CyberColors c;
  final List<TerminalSession> sessions;
  final int activeIndex;
  final int viewIndex;
  final ValueChanged<int> onSelectSession;
  final ValueChanged<int> onViewChange;
  final Future<void> Function(int) onCloseSession;
  final VoidCallback onNewPs;
  final VoidCallback onNewSsh;
  final VoidCallback onToggleTheme;

  const _Toolbar({
    required this.c,
    required this.sessions,
    required this.activeIndex,
    required this.viewIndex,
    required this.onSelectSession,
    required this.onViewChange,
    required this.onCloseSession,
    required this.onNewPs,
    required this.onNewSsh,
    required this.onToggleTheme,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(
          bottom: BorderSide(color: c.border),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(sessions.length, (i) {
                  final s = sessions[i];
                  return _SessionTab(
                    c: c,
                    session: s,
                    active: i == activeIndex,
                    onSelect: () => onSelectSession(i),
                    onClose: () => onCloseSession(i),
                  );
                }),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _ViewToggle(c: c, index: viewIndex, onChanged: onViewChange),
          const SizedBox(width: 6),
          _ToolButton(label: 'PS', tooltip: 'New PowerShell', onTap: onNewPs, c: c),
          _ToolButton(label: 'SSH', tooltip: 'New SSH', onTap: onNewSsh, c: c),
          _ToolButton(label: 'Theme', tooltip: 'Toggle Theme', onTap: onToggleTheme, c: c),
        ],
      ),
    );
  }
}

class _SessionTab extends StatelessWidget {
  final CyberColors c;
  final TerminalSession session;
  final bool active;
  final VoidCallback onSelect;
  final VoidCallback onClose;

  const _SessionTab({
    required this.c,
    required this.session,
    required this.active,
    required this.onSelect,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onSelect,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: active ? c.surfaceAlt : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: active ? c.primary.withOpacity(0.6) : c.border),
            ),
            child: Row(
              children: [
                Text(
                  session.icon,
                  style: TextStyle(
                    color: active ? c.primary : c.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  session.title,
                  style: TextStyle(
                    color: active ? c.textPrimary : c.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: onClose,
                  child: Icon(Icons.close, size: 14, color: c.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ViewToggle extends StatelessWidget {
  final CyberColors c;
  final int index;
  final ValueChanged<int> onChanged;

  const _ViewToggle({
    required this.c,
    required this.index,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return ToggleButtons(
      isSelected: [index == 0, index == 1],
      onPressed: onChanged,
      borderRadius: BorderRadius.circular(6),
      color: c.textMuted,
      selectedColor: c.textPrimary,
      fillColor: c.primary.withOpacity(0.15),
      borderColor: c.border,
      selectedBorderColor: c.primary.withOpacity(0.6),
      constraints: const BoxConstraints(minHeight: 28, minWidth: 76),
      children: const [
        Text('Terminal'),
        Text('AI Chat'),
      ],
    );
  }
}

class _ToolButton extends StatelessWidget {
  final CyberColors c;
  final String label;
  final String tooltip;
  final VoidCallback onTap;

  const _ToolButton({
    required this.c,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          margin: const EdgeInsets.only(left: 6),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            label,
            style: TextStyle(color: c.textSecondary, fontSize: 11),
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final CyberColors c;
  final VoidCallback onNew;

  const _EmptyState({required this.c, required this.onNew});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('No active sessions', style: TextStyle(color: c.textSecondary)),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: onNew,
            style: ElevatedButton.styleFrom(backgroundColor: c.primary),
            child: const Text('Start PowerShell'),
          ),
        ],
      ),
    );
  }
}
