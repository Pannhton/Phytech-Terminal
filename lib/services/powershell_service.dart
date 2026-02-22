// lib/services/powershell_service.dart
import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_pty/flutter_pty.dart';

enum LocalShellType { powerShell, cmd, wsl }

String _resolveWindowsPowerShellExe() {
  if (!Platform.isWindows) return 'powershell.exe';
  final systemRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
  final candidate =
      '$systemRoot\\System32\\WindowsPowerShell\\v1.0\\powershell.exe';
  return File(candidate).existsSync() ? candidate : 'powershell.exe';
}

class LocalShellSession {
  final String id;
  final LocalShellType type;
  final String title;
  final String icon;
  final String _executable;
  final List<String> _args;
  final Map<String, String> _environment;
  final String _displayName;
  final bool _backgroundPowerShellBridge;
  final void Function()? _onStateChanged;

  Process? _process;
  Process? _activeCommandProcess;
  Pty? _interactivePty;
  StreamSubscription<Uint8List>? _interactivePtyOutputSub;
  final Queue<String> _powerShellQueue = Queue<String>();

  final List<String> _pendingOutput = <String>[];
  late final StreamController<String> _outputController =
      StreamController<String>.broadcast(onListen: _flushPendingOutput);

  bool _running = false;
  bool _runningBridgeQueue = false;
  bool _preferClassicRenderer = false;
  String _workingDirectory = Directory.current.path;
  String _lineBuffer = '';
  int _terminalRows = 24;
  int _terminalCols = 80;

  static const Set<String> _interactiveCliCommands = <String>{
    'codex',
    'gemini',
  };

  Stream<String> get outputStream => _outputController.stream;
  bool get isRunning => _running;
  bool get hasInteractivePty => _interactivePty != null;
  bool get prefersClassicRenderer => _preferClassicRenderer;

  LocalShellSession._({
    required this.id,
    required this.type,
    required this.title,
    required this.icon,
    required String executable,
    required List<String> args,
    required Map<String, String> environment,
    required String displayName,
    required bool backgroundPowerShellBridge,
    void Function()? onStateChanged,
  })  : _executable = executable,
        _args = args,
        _environment = environment,
        _displayName = displayName,
        _backgroundPowerShellBridge = backgroundPowerShellBridge,
        _onStateChanged = onStateChanged;

  factory LocalShellSession.powerShell({
    required String id,
    String? title,
    void Function()? onStateChanged,
  }) {
    final script = r'''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8;
[Console]::InputEncoding  = [System.Text.Encoding]::UTF8;
$OutputEncoding           = [System.Text.Encoding]::UTF8;
chcp 65001 | Out-Null;
$env:PYTHONIOENCODING     = 'utf-8';
$esc = [char]27;
function prompt {
  $p = (Get-Location).Path;
  $leaf = Split-Path -Path $p -Leaf;
  if ([string]::IsNullOrWhiteSpace($leaf)) { $leaf = $p };
  $prefix = 'PS ';
  $bar = "${esc}[30;46m $prefix$leaf ${esc}[0m";
  $right = "${esc}[36m$([char]0x25B6)${esc}[0m";
  "$bar$right "
};
Write-Host ""; ''';

    final useBridge = Platform.isWindows;

    return LocalShellSession._(
      id: id,
      type: LocalShellType.powerShell,
      title: title ?? 'PowerShell',
      icon: 'PS',
      executable: _resolveWindowsPowerShellExe(),
      args: useBridge
          ? const <String>[]
          : <String>[
              '-NoExit',
              '-ExecutionPolicy',
              'Bypass',
              '-NoLogo',
              '-Command',
              script,
            ],
      environment: {
        ...Platform.environment,
        'PYTHONIOENCODING': 'utf-8',
        'LANG': 'th_TH.UTF-8',
        'LC_ALL': 'th_TH.UTF-8',
        'LC_CTYPE': 'th_TH.UTF-8',
        'TERM': 'xterm-256color',
        'COLORTERM': 'truecolor',
        'WT_SESSION': 'cyberterm',
      },
      displayName: 'PowerShell',
      backgroundPowerShellBridge: useBridge,
      onStateChanged: onStateChanged,
    );
  }

  factory LocalShellSession.cmd({
    required String id,
    String? title,
    void Function()? onStateChanged,
  }) {
    return LocalShellSession._(
      id: id,
      type: LocalShellType.cmd,
      title: title ?? 'Command Prompt',
      icon: 'CMD',
      executable: 'cmd.exe',
      args: ['/k', 'chcp 65001 >nul'],
      environment: {
        ...Platform.environment,
        'PYTHONIOENCODING': 'utf-8',
      },
      displayName: 'Command Prompt',
      backgroundPowerShellBridge: false,
      onStateChanged: onStateChanged,
    );
  }

  factory LocalShellSession.wsl({
    required String id,
    String? title,
    String? distro,
    void Function()? onStateChanged,
  }) {
    final args = <String>[];
    final trimmed = distro?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      args.addAll(['-d', trimmed]);
    }
    return LocalShellSession._(
      id: id,
      type: LocalShellType.wsl,
      title: title ??
          (trimmed != null && trimmed.isNotEmpty ? 'WSL:$trimmed' : 'WSL'),
      icon: 'WSL',
      executable: 'wsl.exe',
      args: args,
      environment: {
        ...Platform.environment,
      },
      displayName: 'WSL',
      backgroundPowerShellBridge: false,
      onStateChanged: onStateChanged,
    );
  }

  Future<void> start() async {
    if (_backgroundPowerShellBridge) {
      _running = true;
      _emitOutput('\x1B[90m[PowerShell bridge mode]\x1B[0m\r\n');
      _writePowerShellPrompt();
      return;
    }

    try {
      _process = await Process.start(
        _executable,
        _args,
        mode: ProcessStartMode.normal,
        runInShell: false,
        environment: _environment,
      );

      _running = true;

      _process!.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen((data) => _emitOutput(data));

      _process!.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen((data) => _emitOutput('\x1B[31m$data\x1B[0m'));

      _process!.exitCode.then((_) {
        _running = false;
        _emitOutput('\r\n\x1B[90m[Session ended]\x1B[0m\r\n');
      });
    } catch (e) {
      _emitOutput('\x1B[31mFailed to start $_displayName: $e\x1B[0m\r\n');
    }
  }

  void sendCommand(String command) {
    if (!_running) return;

    if (_backgroundPowerShellBridge) {
      if (_interactivePty != null) {
        _writeToInteractivePty('$command\r');
        return;
      }

      final normalized = command.replaceAll('\r\n', '\n').trim();
      if (normalized.isEmpty) {
        _writePowerShellPrompt();
        return;
      }
      _dispatchBridgeCommand(normalized, alreadyEchoed: false);
      return;
    }

    _process?.stdin.writeln(command);
  }

  void runScript(String script, {String? displayText}) {
    if (!_running) return;

    if (_backgroundPowerShellBridge) {
      if (_interactivePty != null) {
        _writeToInteractivePty('$script\r');
        return;
      }

      final normalized = script.replaceAll('\r\n', '\n').trim();
      if (normalized.isEmpty) {
        _writePowerShellPrompt();
        return;
      }
      final display = (displayText ?? '').trim();
      if (display.isNotEmpty) {
        _emitOutput('$display\r\n');
      }
      _enqueuePowerShellCommand(normalized);
      return;
    }

    _process?.stdin.writeln(script);
  }

  void write(String data) {
    if (!_running) return;

    if (_backgroundPowerShellBridge) {
      if (_interactivePty != null) {
        _writeToInteractivePty(data);
        return;
      }
      _handlePowerShellBridgeInput(data);
      return;
    }

    _process?.stdin.write(data);
  }

  void resize(int cols, int rows) {
    if (rows > 0) _terminalRows = rows;
    if (cols > 0) _terminalCols = cols;

    final interactivePty = _interactivePty;
    if (interactivePty != null) {
      interactivePty.resize(_terminalRows, _terminalCols);
      return;
    }

    if (_process == null || !_running) return;
    // No-op for non-PTY local shells to avoid echoing resize commands in output.
  }

  Future<void> kill() async {
    _running = false;
    _setPreferClassicRenderer(false);
    _lineBuffer = '';
    _powerShellQueue.clear();
    await _closeInteractivePty();
    try {
      _activeCommandProcess?.kill();
    } catch (_) {}
    _activeCommandProcess = null;

    _process?.kill();
    if (!_outputController.isClosed) {
      await _outputController.close();
    }
  }

  void _writeToInteractivePty(String data) {
    final interactivePty = _interactivePty;
    if (interactivePty == null) return;
    interactivePty.write(Uint8List.fromList(utf8.encode(data)));
  }

  Future<void> _closeInteractivePty() async {
    final interactivePty = _interactivePty;
    if (interactivePty == null) return;

    try {
      interactivePty.kill(ProcessSignal.sigterm);
    } catch (_) {}

    try {
      await _interactivePtyOutputSub?.cancel();
    } catch (_) {}

    _interactivePtyOutputSub = null;
    _interactivePty = null;
    _setPreferClassicRenderer(false);
  }

  void _enqueuePowerShellCommand(String command) {
    _powerShellQueue.add(command);
    if (_runningBridgeQueue) return;
    unawaited(_drainPowerShellQueue());
  }

  Future<void> _drainPowerShellQueue() async {
    if (_runningBridgeQueue) return;
    _runningBridgeQueue = true;

    try {
      while (_running && _powerShellQueue.isNotEmpty) {
        final command = _powerShellQueue.removeFirst();
        await _executePowerShellCommand(command);
        if (_running) {
          _writePowerShellPrompt();
        }
      }
    } finally {
      _runningBridgeQueue = false;
    }
  }

  Future<void> _executePowerShellCommand(String command) async {
    final marker = '__CYBERTERM_PWD_${DateTime.now().microsecondsSinceEpoch}__';
    final script = _buildBridgeScript(command, marker);

    try {
      final process = await Process.start(
        _executable,
        [
          '-NoProfile',
          '-ExecutionPolicy',
          'Bypass',
          '-Command',
          script,
        ],
        mode: ProcessStartMode.normal,
        runInShell: false,
        environment: _environment,
        workingDirectory: _workingDirectory,
      );

      _activeCommandProcess = process;
      var expectingDirectory = false;

      final stdoutFuture = process.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .forEach((line) {
        final trimmed = line.trim();
        if (expectingDirectory) {
          if (trimmed.isNotEmpty) {
            _workingDirectory = trimmed;
          }
          expectingDirectory = false;
          return;
        }

        if (trimmed == marker) {
          expectingDirectory = true;
          return;
        }

        _emitOutput('$line\r\n');
      });

      final stderrFuture = process.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .forEach((line) {
        if (line.isEmpty) {
          _emitOutput('\r\n');
          return;
        }
        _emitOutput('\x1B[31m$line\x1B[0m\r\n');
      });

      await Future.wait<dynamic>([
        stdoutFuture,
        stderrFuture,
        process.exitCode,
      ]);
    } catch (e) {
      _emitOutput('\x1B[31mFailed to execute command: $e\x1B[0m\r\n');
    } finally {
      _activeCommandProcess = null;
    }
  }

  String _buildBridgeScript(String command, String marker) {
    final escapedDirectory = _escapePowerShellSingleQuoted(_workingDirectory);
    return '''
\$ErrorActionPreference = 'Continue';
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8;
[Console]::InputEncoding  = [System.Text.Encoding]::UTF8;
\$OutputEncoding           = [System.Text.Encoding]::UTF8;
chcp 65001 | Out-Null;
\$env:LANG               = 'th_TH.UTF-8';
\$env:LC_ALL             = 'th_TH.UTF-8';
\$env:LC_CTYPE           = 'th_TH.UTF-8';
\$env:TERM               = 'xterm-256color';
\$env:COLORTERM          = 'truecolor';
Set-Location -LiteralPath '$escapedDirectory';
try {
$command
} catch {
  Write-Error \$_
}
Write-Output '$marker';
Write-Output (Get-Location).Path;
''';
  }

  void _handlePowerShellBridgeInput(String data) {
    var i = 0;
    while (i < data.length) {
      final code = data.codeUnitAt(i);

      if (code == 0x1B) {
        // Skip ANSI escape sequences from arrows/home/end so they don't pollute input.
        i++;
        if (i < data.length && data.codeUnitAt(i) == 0x5B) {
          i++;
          while (i < data.length) {
            final c = data.codeUnitAt(i);
            if (c >= 0x40 && c <= 0x7E) break;
            i++;
          }
        }
      } else if (code == 0x0D) {
        _emitOutput('\r\n');
        _submitBridgeLine();
      } else if (code == 0x0A) {
        // Ignore LF. Enter arrives as CRLF.
      } else if (code == 0x08 || code == 0x7F) {
        if (_lineBuffer.isNotEmpty) {
          _lineBuffer = _lineBuffer.substring(0, _lineBuffer.length - 1);
          _emitOutput('\b \b');
        }
      } else if (code == 0x03) {
        _handlePowerShellInterrupt();
      } else if (code >= 0x20) {
        final ch = String.fromCharCode(code);
        _lineBuffer += ch;
        _emitOutput(ch);
      }

      i++;
    }
  }

  void _submitBridgeLine() {
    final command = _lineBuffer.trim();
    _lineBuffer = '';

    if (command.isEmpty) {
      _writePowerShellPrompt();
      return;
    }

    _dispatchBridgeCommand(command, alreadyEchoed: true);
  }

  void _handlePowerShellInterrupt() {
    _lineBuffer = '';
    _powerShellQueue.clear();

    final runningProcess = _activeCommandProcess;
    _emitOutput('^C\r\n');

    if (runningProcess != null) {
      runningProcess.kill();
      return;
    }

    _writePowerShellPrompt();
  }

  void _dispatchBridgeCommand(
    String command, {
    required bool alreadyEchoed,
  }) {
    if (!alreadyEchoed) {
      _emitOutput('${command.replaceAll('\n', '\r\n')}\r\n');
    }

    if (_isClearCommand(command)) {
      _clearTerminalViewport();
      _writePowerShellPrompt();
      return;
    }

    if (_isInteractiveCliCommand(command)) {
      unawaited(_runInteractiveCliCommand(command));
      return;
    }

    _enqueuePowerShellCommand(command);
  }

  bool _isClearCommand(String command) {
    final normalized = command.trim().toLowerCase();
    return normalized == 'clear' || normalized == 'cls';
  }

  void _clearTerminalViewport() {
    _emitOutput('\x1B[2J\x1B[3J\x1B[H');
  }

  bool _isInteractiveCliCommand(String command) {
    final match = RegExp(r'^\s*([^\s|;&]+)').firstMatch(command);
    final token = (match?.group(1) ?? '').trim().toLowerCase();
    return _interactiveCliCommands.contains(token);
  }

  Future<void> _runInteractiveCliCommand(String command) async {
    if (_interactivePty != null) {
      _emitOutput(
        '\x1B[33m[CyberTerm] An interactive command is already running.\x1B[0m\r\n',
      );
      return;
    }

    final started = _startInteractivePtyCommand(command);
    if (!started) {
      _emitOutput(
        '\x1B[31m[CyberTerm] Failed to start in-app PTY. Falling back to bridge mode.\x1B[0m\r\n',
      );
      _enqueuePowerShellCommand(command);
      return;
    }

    _emitOutput(
      '\x1B[33m[CyberTerm] "$command" started in in-app PTY mode.\x1B[0m\r\n',
    );
  }

  bool _startInteractivePtyCommand(String command) {
    final script = _buildInteractivePtyScript(command);
    try {
      final pty = Pty.start(
        _executable,
        arguments: [
          '-NoLogo',
          '-NoProfile',
          '-ExecutionPolicy',
          'Bypass',
          '-Command',
          script,
        ],
        workingDirectory: _workingDirectory,
        environment: _environment,
        rows: _terminalRows,
        columns: _terminalCols,
      );

      _interactivePty = pty;
      _interactivePtyOutputSub = pty.output.listen(
        (data) => _emitOutput(utf8.decode(data, allowMalformed: true)),
      );

      unawaited(() async {
        final exitCode = await pty.exitCode;
        if (!identical(_interactivePty, pty)) return;
        await _closeInteractivePty();
        if (!_running) return;
        if (exitCode != 0) {
          _emitOutput(
            '\x1B[31m[CyberTerm] Command exited with code $exitCode.\x1B[0m\r\n',
          );
        }
        _writePowerShellPrompt();
      }());

      return true;
    } catch (e) {
      _interactivePty = null;
      _interactivePtyOutputSub = null;
      _setPreferClassicRenderer(false);
      _emitOutput('\x1B[31mFailed to start PTY: $e\x1B[0m\r\n');
      return false;
    }
  }

  void _setPreferClassicRenderer(bool value) {
    if (_preferClassicRenderer == value) return;
    _preferClassicRenderer = value;
    _onStateChanged?.call();
  }

  String _buildInteractivePtyScript(String command) {
    final escapedDirectory = _escapePowerShellSingleQuoted(_workingDirectory);
    return '''
\$ErrorActionPreference = 'Continue';
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8;
[Console]::InputEncoding  = [System.Text.Encoding]::UTF8;
\$OutputEncoding           = [System.Text.Encoding]::UTF8;
chcp 65001 | Out-Null;
\$env:LANG               = 'th_TH.UTF-8';
\$env:LC_ALL             = 'th_TH.UTF-8';
\$env:LC_CTYPE           = 'th_TH.UTF-8';
\$env:TERM               = 'xterm-256color';
\$env:COLORTERM          = 'truecolor';
Set-Location -LiteralPath '$escapedDirectory';
$command
''';
  }

  void _writePowerShellPrompt() {
    final leaf = _pathLeaf(_workingDirectory);
    const prefix = 'PS ';
    final bar = '\x1B[30;46m $prefix$leaf \x1B[0m';
    const right = '\x1B[36m\u25B6\x1B[0m';
    _emitOutput('$bar$right ');
  }

  String _pathLeaf(String path) {
    final normalized = path.replaceAll('\\', '/');
    final parts = normalized.split('/');
    for (var i = parts.length - 1; i >= 0; i--) {
      final value = parts[i].trim();
      if (value.isNotEmpty) return value;
    }
    return path;
  }

  String _escapePowerShellSingleQuoted(String value) {
    return value.replaceAll("'", "''");
  }

  void _emitOutput(String data) {
    if (_outputController.isClosed) return;
    if (_outputController.hasListener) {
      _outputController.add(data);
    } else {
      _pendingOutput.add(data);
    }
  }

  void _flushPendingOutput() {
    if (_pendingOutput.isEmpty || _outputController.isClosed) return;
    for (final data in _pendingOutput) {
      _outputController.add(data);
    }
    _pendingOutput.clear();
  }
}

class AILaunchCommands {
  /// Launch OpenAI Codex / ChatGPT CLI
  static String get codex => r'''
Write-Host "[CyberTerm] Launching OpenAI Codex CLI..." -ForegroundColor Cyan;
if (Get-Command codex -ErrorAction SilentlyContinue) {
    codex
} elseif (Get-Command npx -ErrorAction SilentlyContinue) {
    Write-Host "[CyberTerm] Using npx openai-codex..." -ForegroundColor Yellow;
    npx @openai/codex
} else {
    Write-Host "[CyberTerm] Codex not found. Install with: npm install -g @openai/codex" -ForegroundColor Red;
    Write-Host "Or set OPENAI_API_KEY and run: pip install openai" -ForegroundColor Yellow;
}
''';

  /// Launch Google Gemini CLI
  static String get gemini => r'''
Write-Host "[CyberTerm] Launching Google Gemini CLI..." -ForegroundColor Magenta;
if (Get-Command gemini -ErrorAction SilentlyContinue) {
    gemini
} elseif (Get-Command npx -ErrorAction SilentlyContinue) {
    Write-Host "[CyberTerm] Using npx @google/gemini-cli..." -ForegroundColor Yellow;
    npx @google/gemini-cli
} else {
    Write-Host "[CyberTerm] Gemini CLI not found." -ForegroundColor Red;
    Write-Host "Install with: npm install -g @google/generative-ai" -ForegroundColor Yellow;
    Write-Host "Or pip install google-generativeai" -ForegroundColor Yellow;
}
''';

  /// Quick system info
  static String get sysInfo => r'''
Write-Host "========================================" -ForegroundColor Cyan;
Write-Host "  CyberTerm System Profile" -ForegroundColor Cyan;
Write-Host "========================================" -ForegroundColor Cyan;
Get-ComputerInfo | Select-Object CsName, OsName, OsArchitecture, CsProcessors, CsTotalPhysicalMemory |
  Format-List;
Write-Host "========================================" -ForegroundColor Cyan;
''';

  /// Network info
  static String get netInfo => r'''
Write-Host "====== Network Interfaces ======" -ForegroundColor Green;
Get-NetIPAddress | Where-Object {$_.AddressFamily -eq "IPv4"} |
  Select-Object InterfaceAlias, IPAddress, PrefixLength |
  Format-Table -AutoSize;
Write-Host "====== Active Connections ======" -ForegroundColor Green;
Get-NetTCPConnection -State Established |
  Select-Object LocalAddress, LocalPort, RemoteAddress, RemotePort |
  Format-Table -AutoSize;
''';
}
