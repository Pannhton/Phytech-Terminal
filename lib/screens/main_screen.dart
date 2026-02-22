import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/session_manager.dart';
import '../themes/app_themes.dart';
import '../themes/theme_provider.dart';
import '../widgets/settings_dialog.dart';
import '../widgets/ssh_connect_dialog.dart';
import '../widgets/split_pane.dart';
import '../widgets/terminal_view.dart';

enum SplitMode { none, vertical, horizontal }

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _viewIndex = 0;
  SplitMode _splitMode = SplitMode.none;
  String? _splitSessionId;

  Future<void> _openSshDialog() async {
    final result = await showSshConnectDialog(context);
    if (!mounted) return;
    if (result == null) return;
    context.read<SessionManager>().createSshSession(
          host: result.host,
          port: result.port,
          username: result.username,
          password: result.password,
          title: result.title,
          allowInsecure: result.allowInsecure,
        );
  }

  void _openSettings() {
    showSettingsDialog(context);
  }

  void _launchCodex() {
    context.read<SessionManager>().launchCodex();
    setState(() => _viewIndex = 0);
  }

  void _launchGemini() {
    context.read<SessionManager>().launchGemini();
    setState(() => _viewIndex = 0);
  }

  TerminalSession? _findSessionById(
      List<TerminalSession> sessions, String? id) {
    if (id == null) return null;
    for (final s in sessions) {
      if (s.id == id) return s;
    }
    return null;
  }

  TerminalSession? _pickSplitCandidate(SessionManager mgr) {
    final activeId = mgr.activeSession?.id;
    for (final s in mgr.sessions) {
      if (s.id != activeId) return s;
    }
    return null;
  }

  TerminalSession _createSplitSession(SessionManager mgr) {
    final activeType = mgr.activeSession?.type;
    if (activeType == SessionType.cmd) {
      return mgr.createCmdSession();
    }
    if (activeType == SessionType.wsl) {
      return mgr.createWslSession();
    }
    return mgr.createPowerShellSession();
  }

  void _toggleSplit(SplitMode mode) {
    final mgr = context.read<SessionManager>();
    setState(() {
      if (_splitMode == mode) {
        _splitMode = SplitMode.none;
        _splitSessionId = null;
        return;
      }
      _splitMode = mode;
      final existing = _findSessionById(mgr.sessions, _splitSessionId) ??
          _pickSplitCandidate(mgr);
      final split = existing ?? _createSplitSession(mgr);
      _splitSessionId = split.id;
    });
  }

  void _setSplitSession(String? id) {
    setState(() => _splitSessionId = id);
  }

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
    final splitCandidates =
        mgr.sessions.where((s) => s.id != session?.id).toList();
    final splitSession = _splitMode == SplitMode.none
        ? null
        : (_findSessionById(mgr.sessions, _splitSessionId) ??
            (splitCandidates.isNotEmpty ? splitCandidates.first : null));

    if (_splitMode != SplitMode.none && splitSession == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _splitMode = SplitMode.none;
          _splitSessionId = null;
        });
      });
    } else if (_splitMode != SplitMode.none &&
        splitSession != null &&
        splitSession.id != _splitSessionId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _splitSessionId = splitSession.id);
      });
    }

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
            splitMode: _splitMode,
            splitCandidates: splitCandidates,
            splitSessionId: _splitSessionId,
            onSelectSession: mgr.setActiveIndex,
            onCloseSession: mgr.closeSession,
            onNewPs: mgr.createPowerShellSession,
            onNewCmd: mgr.createCmdSession,
            onNewWsl: mgr.createWslSession,
            onNewSsh: () => _openSshDialog(),
            onLaunchCodex: _launchCodex,
            onLaunchGemini: _launchGemini,
            onViewChange: (i) => setState(() => _viewIndex = i),
            onSplitMode: _toggleSplit,
            onSplitSessionChanged: _setSplitSession,
            onToggleTheme: theme.toggleTheme,
            onOpenSettings: _openSettings,
          ),
          _StatusStrip(c: c, session: session),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: session == null
                  ? _EmptyState(c: c, onNew: mgr.createPowerShellSession)
                  : (_viewIndex == 0
                      ? (_splitMode != SplitMode.none && splitSession != null
                          ? SplitPane(
                              axis: _splitMode == SplitMode.vertical
                                  ? Axis.horizontal
                                  : Axis.vertical,
                              dividerColor: c.border,
                              first: TerminalView(
                                  key: ValueKey('left-${session.id}'),
                                  session: session),
                              second: TerminalView(
                                  key: ValueKey('right-${splitSession.id}'),
                                  session: splitSession),
                            )
                          : TerminalView(
                              key: ValueKey(session.id), session: session))
                      : AiChatView(
                          key: ValueKey('ai-${session.id}'), session: session)),
            ),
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
  final SplitMode splitMode;
  final List<TerminalSession> splitCandidates;
  final String? splitSessionId;
  final ValueChanged<int> onSelectSession;
  final ValueChanged<int> onViewChange;
  final Future<void> Function(int) onCloseSession;
  final VoidCallback onNewPs;
  final VoidCallback onNewCmd;
  final VoidCallback onNewWsl;
  final VoidCallback onNewSsh;
  final VoidCallback onLaunchCodex;
  final VoidCallback onLaunchGemini;
  final ValueChanged<SplitMode> onSplitMode;
  final ValueChanged<String?> onSplitSessionChanged;
  final VoidCallback onToggleTheme;
  final VoidCallback onOpenSettings;

  const _Toolbar({
    required this.c,
    required this.sessions,
    required this.activeIndex,
    required this.viewIndex,
    required this.splitMode,
    required this.splitCandidates,
    required this.splitSessionId,
    required this.onSelectSession,
    required this.onViewChange,
    required this.onCloseSession,
    required this.onNewPs,
    required this.onNewCmd,
    required this.onNewWsl,
    required this.onNewSsh,
    required this.onLaunchCodex,
    required this.onLaunchGemini,
    required this.onSplitMode,
    required this.onSplitSessionChanged,
    required this.onToggleTheme,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 88,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(
          bottom: BorderSide(color: c.border),
        ),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 34,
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
              ],
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 34,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _ToolButton(
                    icon: Icons.vertical_split,
                    label: 'Split V',
                    tooltip: 'Split vertical',
                    onTap: () => onSplitMode(SplitMode.vertical),
                    c: c,
                    selected: splitMode == SplitMode.vertical,
                  ),
                  _ToolButton(
                    icon: Icons.horizontal_split,
                    label: 'Split H',
                    tooltip: 'Split horizontal',
                    onTap: () => onSplitMode(SplitMode.horizontal),
                    c: c,
                    selected: splitMode == SplitMode.horizontal,
                  ),
                  if (splitMode != SplitMode.none && splitCandidates.isNotEmpty)
                    _SplitPicker(
                      c: c,
                      sessions: splitCandidates,
                      selectedId: splitSessionId,
                      onChanged: onSplitSessionChanged,
                    ),
                  _ToolButton(
                      icon: Icons.terminal,
                      label: 'PS',
                      tooltip: 'New PowerShell',
                      onTap: onNewPs,
                      c: c),
                  _ToolButton(
                      icon: Icons.code,
                      label: 'CMD',
                      tooltip: 'New Command Prompt',
                      onTap: onNewCmd,
                      c: c),
                  _ToolButton(
                      icon: Icons.laptop_windows,
                      label: 'WSL',
                      tooltip: 'New WSL',
                      onTap: onNewWsl,
                      c: c),
                  _ToolButton(
                      icon: Icons.link,
                      label: 'SSH',
                      tooltip: 'New SSH',
                      onTap: onNewSsh,
                      c: c),
                  _ToolButton(
                    icon: Icons.smart_toy_outlined,
                    label: 'Codex',
                    tooltip: 'Launch Codex CLI (PowerShell)',
                    onTap: onLaunchCodex,
                    c: c,
                  ),
                  _ToolButton(
                    icon: Icons.auto_awesome_outlined,
                    label: 'Gemini',
                    tooltip: 'Launch Gemini CLI (PowerShell)',
                    onTap: onLaunchGemini,
                    c: c,
                  ),
                  _ToolButton(
                      icon: Icons.brightness_6_outlined,
                      label: 'Theme',
                      tooltip: 'Toggle Theme',
                      onTap: onToggleTheme,
                      c: c),
                  _ToolButton(
                      icon: Icons.settings,
                      label: 'Settings',
                      tooltip: 'Open Settings',
                      onTap: onOpenSettings,
                      c: c),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusStrip extends StatelessWidget {
  final CyberColors c;
  final TerminalSession? session;

  const _StatusStrip({required this.c, required this.session});

  @override
  Widget build(BuildContext context) {
    String label = 'No active session';
    Color dot = c.textMuted;

    if (session != null) {
      if (session!.type == SessionType.ssh) {
        final ssh = session!.sshSession;
        final status = ssh?.status ?? 'offline';
        label = 'SSH ${ssh?.endpoint ?? session!.title} · $status';
        if (ssh?.isRunning == true) {
          dot = c.secondary;
        } else if (ssh?.isConnecting == true) {
          dot = c.accent;
        } else {
          dot = c.textMuted;
        }
      } else if (session!.type == SessionType.cmd) {
        label = 'Command Prompt ready';
        dot = c.secondary;
      } else if (session!.type == SessionType.wsl) {
        label = 'WSL ready';
        dot = c.secondary;
      } else {
        label = 'PowerShell bridge ready';
        dot = c.secondary;
      }
    }

    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                  color: dot, borderRadius: BorderRadius.circular(4))),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label,
                style: TextStyle(color: c.textMuted, fontSize: 11),
                overflow: TextOverflow.ellipsis),
          ),
          Text('UTF-8 · th_TH',
              style: TextStyle(color: c.textMuted, fontSize: 10)),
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
    final isSsh = session.type == SessionType.ssh;
    final ssh = session.sshSession;
    final isConnecting = ssh?.isConnecting == true;
    final isOnline = ssh?.isRunning == true;
    final statusColor = isSsh
        ? (isOnline ? c.secondary : (isConnecting ? c.accent : c.textMuted))
        : c.secondary;
    final statusLabel = isSsh
        ? (isOnline ? 'Connected' : (isConnecting ? 'Connecting' : 'Offline'))
        : 'Ready';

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
              border: Border.all(
                  color: active ? c.primary.withOpacity(0.6) : c.border),
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: statusColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 6),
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
                Text(
                  statusLabel,
                  style: TextStyle(color: c.textMuted, fontSize: 10),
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
  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback onTap;
  final bool selected;

  const _ToolButton({
    required this.c,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
    this.selected = false,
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
            color: selected ? c.primary.withOpacity(0.15) : Colors.transparent,
            border: Border.all(
                color: selected ? c.primary.withOpacity(0.6) : c.border),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Icon(icon,
                  size: 14, color: selected ? c.textPrimary : c.textSecondary),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                    color: selected ? c.textPrimary : c.textSecondary,
                    fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SplitPicker extends StatelessWidget {
  final CyberColors c;
  final List<TerminalSession> sessions;
  final String? selectedId;
  final ValueChanged<String?> onChanged;

  const _SplitPicker({
    required this.c,
    required this.sessions,
    required this.selectedId,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final current = sessions.any((s) => s.id == selectedId)
        ? selectedId
        : (sessions.isNotEmpty ? sessions.first.id : null);

    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(6),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: current,
          dropdownColor: c.surface,
          style: TextStyle(color: c.textSecondary, fontSize: 11),
          items: sessions
              .map((s) => DropdownMenuItem<String>(
                    value: s.id,
                    child: Text('${s.icon} ${s.title}',
                        overflow: TextOverflow.ellipsis),
                  ))
              .toList(),
          onChanged: onChanged,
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
