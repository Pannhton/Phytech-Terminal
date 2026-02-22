import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import 'powershell_service.dart';

enum SessionType { powerShell, ssh }

class TerminalSession {
  final String id;
  final SessionType type;
  String title;
  String icon;
  PowerShellSession? psSession;
  SshSession? sshSession;

  TerminalSession({
    required this.id,
    required this.type,
    required this.title,
    required this.icon,
    this.psSession,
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
    final ps = PowerShellSession(id: id, title: title ?? 'PowerShell');
    final session = TerminalSession(
      id: id,
      type: SessionType.powerShell,
      title: ps.title,
      icon: 'PS',
      psSession: ps,
    );
    _sessions.add(session);
    _activeIndex = _sessions.length - 1;
    notifyListeners();
    ps.start();
    return session;
  }

  TerminalSession createSshSession({String? title}) {
    final id = _uuid.v4();
    final ssh = SshSession(id: id, title: title ?? 'SSH');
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
    ssh.emit('SSH session is not configured yet.\r\n');
    return session;
  }

  Future<void> closeSession(int index) async {
    if (index < 0 || index >= _sessions.length) return;
    final s = _sessions.removeAt(index);
    if (s.type == SessionType.powerShell) {
      await s.psSession?.kill();
    } else if (s.type == SessionType.ssh) {
      await s.sshSession?.close();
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
    if (session.type == SessionType.powerShell) {
      session.psSession?.sendCommand(text);
    } else if (session.type == SessionType.ssh) {
      session.sshSession?.write(text);
    }
  }
}

class SshSession {
  final String id;
  final String title;
  final StreamController<Uint8List> _outputController = StreamController.broadcast();
  bool _running = false;

  Stream<Uint8List> get outputStream => _outputController.stream;
  bool get isRunning => _running;

  SshSession({required this.id, required this.title});

  void emit(String text) {
    _outputController.add(Uint8List.fromList(text.codeUnits));
  }

  void write(String data) {
    if (!_running) return;
  }

  Future<void> close() async {
    _running = false;
    await _outputController.close();
  }
}
