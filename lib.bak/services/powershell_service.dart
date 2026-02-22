// lib/services/powershell_service.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

class PowerShellSession {
  final String id;
  final String title;
  Process? _process;
  final StreamController<String> _outputController = StreamController.broadcast();
  bool _running = false;

  Stream<String> get outputStream => _outputController.stream;
  bool get isRunning => _running;

  PowerShellSession({required this.id, required this.title});

  Future<void> start() async {
    try {
      _process = await Process.start(
        'powershell.exe',
        [
          '-NoExit',
          '-ExecutionPolicy', 'Bypass',
          '-NoLogo',
          // Auto-configure UTF-8 on launch so Thai characters display correctly
          '-Command',
          r'''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8;
[Console]::InputEncoding  = [System.Text.Encoding]::UTF8;
$OutputEncoding           = [System.Text.Encoding]::UTF8;
chcp 65001 | Out-Null;
$env:PYTHONIOENCODING     = 'utf-8';
function prompt {
  $p = (Get-Location).Path;
  "`e[36mPS`e[0m `e[33m$p`e[0m`n`e[36m❯`e[0m "
};
Write-Host ""; ''',
        ],
        mode: ProcessStartMode.normal,
        runInShell: false,
        // Set process environment for UTF-8
        environment: {
          ...Platform.environment,
          'PYTHONIOENCODING': 'utf-8',
          'LANG': 'th_TH.UTF-8',
          'LC_ALL': 'th_TH.UTF-8',
        },
      );

      _running = true;

      // Use SystemEncoding so we don't double-decode — PowerShell outputs UTF-8
      _process!.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen((data) => _outputController.add(data));

      _process!.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen((data) => _outputController.add('\x1B[31m$data\x1B[0m'));

      _process!.exitCode.then((_) {
        _running = false;
        _outputController.add('\r\n\x1B[90m[Session ended]\x1B[0m\r\n');
      });
    } catch (e) {
      _outputController.add('\x1B[31mFailed to start PowerShell: $e\x1B[0m\r\n');
    }
  }

  void sendCommand(String command) {
    if (_process != null && _running) {
      _process!.stdin.writeln(command);
    }
  }

  Future<void> kill() async {
    _running = false;
    _process?.kill();
    await _outputController.close();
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
Write-Host "═══════════════════════════════════════" -ForegroundColor Cyan;
Write-Host "  CyberTerm System Profile" -ForegroundColor Cyan;
Write-Host "═══════════════════════════════════════" -ForegroundColor Cyan;
Get-ComputerInfo | Select-Object CsName, OsName, OsArchitecture, CsProcessors, CsTotalPhysicalMemory |
  Format-List;
Write-Host "═══════════════════════════════════════" -ForegroundColor Cyan;
''';

  /// Network info
  static String get netInfo => r'''
Write-Host "═══ Network Interfaces ═══════════════" -ForegroundColor Green;
Get-NetIPAddress | Where-Object {$_.AddressFamily -eq "IPv4"} |
  Select-Object InterfaceAlias, IPAddress, PrefixLength |
  Format-Table -AutoSize;
Write-Host "═══ Active Connections ════════════════" -ForegroundColor Green;
Get-NetTCPConnection -State Established |
  Select-Object LocalAddress, LocalPort, RemoteAddress, RemotePort |
  Format-Table -AutoSize;
''';
}
