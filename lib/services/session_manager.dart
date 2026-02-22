import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import 'powershell_service.dart';

enum SessionType { powerShell, cmd, wsl, ssh }

class TerminalSession {
  final String id;
  final SessionType type;
  String title;
  String icon;
  LocalShellSession? localSession;
  SshSession? sshSession;

  TerminalSession({
    required this.id,
    required this.type,
    required this.title,
    required this.icon,
    this.localSession,
    this.sshSession,
  });
}

class SessionManager extends ChangeNotifier {
  final List<TerminalSession> _sessions = [];
  final Uuid _uuid = const Uuid();
  int _activeIndex = -1;

  List<TerminalSession> get sessions => List.unmodifiable(_sessions);
  int get activeIndex => _activeIndex;
  TerminalSession? get activeSession {
    if (_activeIndex < 0 || _activeIndex >= _sessions.length) return null;
    return _sessions[_activeIndex];
  }

  void refresh() => notifyListeners();

  void ensureDefaultSession() {
    if (_sessions.isNotEmpty) return;
    createPowerShellSession();
  }

  void setActiveIndex(int index) {
    if (index < 0 || index >= _sessions.length) return;
    _activeIndex = index;
    notifyListeners();
  }

  TerminalSession createPowerShellSession({String? title}) {
    final id = _uuid.v4();
    final shell = LocalShellSession.powerShell(
      id: id,
      title: title,
      onStateChanged: notifyListeners,
    );
    final session = TerminalSession(
      id: id,
      type: SessionType.powerShell,
      title: shell.title,
      icon: shell.icon,
      localSession: shell,
    );
    _sessions.add(session);
    _activeIndex = _sessions.length - 1;
    notifyListeners();
    shell.start();
    return session;
  }

  TerminalSession createCmdSession({String? title}) {
    final id = _uuid.v4();
    final shell = LocalShellSession.cmd(
      id: id,
      title: title,
      onStateChanged: notifyListeners,
    );
    final session = TerminalSession(
      id: id,
      type: SessionType.cmd,
      title: shell.title,
      icon: shell.icon,
      localSession: shell,
    );
    _sessions.add(session);
    _activeIndex = _sessions.length - 1;
    notifyListeners();
    shell.start();
    return session;
  }

  TerminalSession createWslSession({String? title, String? distro}) {
    final id = _uuid.v4();
    final shell = LocalShellSession.wsl(
      id: id,
      title: title,
      distro: distro,
      onStateChanged: notifyListeners,
    );
    final session = TerminalSession(
      id: id,
      type: SessionType.wsl,
      title: shell.title,
      icon: shell.icon,
      localSession: shell,
    );
    _sessions.add(session);
    _activeIndex = _sessions.length - 1;
    notifyListeners();
    shell.start();
    return session;
  }

  TerminalSession createSshSession({
    required String host,
    int port = 22,
    required String username,
    String? password,
    String? title,
    bool allowInsecure = true,
  }) {
    final id = _uuid.v4();
    final displayTitle =
        (title ?? '').trim().isNotEmpty ? title!.trim() : '$username@$host';
    final ssh = SshSession(
      id: id,
      title: displayTitle,
      host: host,
      port: port,
      username: username,
      password: password,
      allowInsecure: allowInsecure,
      onStateChanged: notifyListeners,
    );
    final session = TerminalSession(
      id: id,
      type: SessionType.ssh,
      title: ssh.title,
      icon: 'SSH',
      sshSession: ssh,
    );
    _sessions.add(session);
    _activeIndex = _sessions.length - 1;
    notifyListeners();
    ssh.connect();
    return session;
  }

  Future<void> closeSession(int index) async {
    if (index < 0 || index >= _sessions.length) return;
    final s = _sessions.removeAt(index);
    if (s.type == SessionType.ssh) {
      await s.sshSession?.close();
    } else {
      await s.localSession?.kill();
    }

    if (_sessions.isEmpty) {
      _activeIndex = -1;
    } else if (_activeIndex >= _sessions.length) {
      _activeIndex = _sessions.length - 1;
    }
    notifyListeners();
  }

  void sendToActive(String text) {
    final session = activeSession;
    if (session == null) return;
    if (session.type == SessionType.ssh) {
      session.sshSession?.write(text);
    } else {
      session.localSession?.sendCommand(text);
    }
  }

  void launchCodex() {
    final session = _ensurePowerShellSession();
    session.localSession?.sendCommand('codex');
  }

  void launchGemini() {
    final session = _ensurePowerShellSession();
    session.localSession?.sendCommand('gemini');
  }

  TerminalSession _ensurePowerShellSession() {
    final current = activeSession;
    if (current != null &&
        current.type == SessionType.powerShell &&
        current.localSession != null) {
      return current;
    }

    for (var i = 0; i < _sessions.length; i++) {
      final candidate = _sessions[i];
      if (candidate.type == SessionType.powerShell &&
          candidate.localSession != null) {
        _activeIndex = i;
        notifyListeners();
        return candidate;
      }
    }

    return createPowerShellSession();
  }
}

class SshSession {
  final String id;
  final String title;
  final String host;
  final int port;
  final String username;
  final String? password;
  final bool allowInsecure;
  final VoidCallback? onStateChanged;

  final List<Uint8List> _pendingOutput = [];
  late final StreamController<Uint8List> _outputController =
      StreamController.broadcast(
    onListen: _flushPending,
  );

  SSHClient? _client;
  SSHSession? _shell;
  bool _running = false;
  bool _connecting = false;
  String _status = 'disconnected';

  Stream<Uint8List> get outputStream => _outputController.stream;
  bool get isRunning => _running;
  bool get isConnecting => _connecting;
  String get status => _status;

  SshSession({
    required this.id,
    required this.title,
    required this.host,
    required this.port,
    required this.username,
    required this.password,
    required this.allowInsecure,
    this.onStateChanged,
  });

  String get endpoint => '$username@$host:$port';

  Future<void> connect() async {
    if (_running || _connecting) return;
    _connecting = true;
    _setStatus('connecting');
    emit('Connecting to $host:$port as $username...\r\n');

    try {
      final socket = await SSHSocket.connect(
        host,
        port,
        timeout: const Duration(seconds: 10),
      );

      final client = SSHClient(
        socket,
        username: username,
        onPasswordRequest: () => password,
        onUserauthBanner: (banner) {
          if (banner.trim().isNotEmpty) {
            emit('\r\n$banner\r\n');
          }
        },
        onVerifyHostKey: allowInsecure ? (_, __) => true : null,
      );

      _client = client;

      final shell = await client.shell(
        pty: const SSHPtyConfig(type: 'xterm-256color', width: 80, height: 24),
        environment: const {'TERM': 'xterm-256color'},
      );

      _shell = shell;
      _running = true;
      _connecting = false;
      _setStatus('connected');

      shell.stdout.listen(
        (data) => _emitBytes(data),
        onDone: () => _handleDisconnect('Session closed'),
      );

      shell.stderr.listen(
        (data) => _emitBytes(data),
      );

      client.done.then((_) => _handleDisconnect('Disconnected'));
      emit('Connected.\r\n');
    } catch (e) {
      _running = false;
      _connecting = false;
      _setStatus('error');
      emit('Connection failed: $e\r\n');
    }
  }

  void write(String data) {
    if (!_running || _shell == null) return;
    final bytes = Uint8List.fromList(utf8.encode(data));
    _shell!.write(bytes);
  }

  void resize(int width, int height, int pixelWidth, int pixelHeight) {
    if (!_running || _shell == null) return;
    _shell!.resizeTerminal(width, height, pixelWidth, pixelHeight);
  }

  void emit(String text) {
    _emitBytes(Uint8List.fromList(utf8.encode(text)));
  }

  Future<void> close() async {
    _running = false;
    _connecting = false;
    _setStatus('disconnected');
    try {
      _shell?.close();
    } catch (_) {}
    try {
      _client?.close();
    } catch (_) {}
    await _outputController.close();
  }

  void _setStatus(String value) {
    _status = value;
    onStateChanged?.call();
  }

  void _emitBytes(Uint8List bytes) {
    if (_outputController.isClosed) return;
    if (_outputController.hasListener) {
      _outputController.add(bytes);
    } else {
      _pendingOutput.add(bytes);
    }
  }

  void _flushPending() {
    if (_pendingOutput.isEmpty) return;
    for (final data in _pendingOutput) {
      _outputController.add(data);
    }
    _pendingOutput.clear();
  }

  void _handleDisconnect(String message) {
    if (!_running && _status == 'disconnected') return;
    _running = false;
    _connecting = false;
    _setStatus('disconnected');
    emit('$message\r\n');
  }
}
