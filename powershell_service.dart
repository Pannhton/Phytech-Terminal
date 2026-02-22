// lib/services/powershell_service.dart
//
// FIX: PTY size mismatch — PowerShell ไม่รู้ terminal width จริง
//      ทำให้ text wrap ผิดตำแหน่ง + prompt เริ่มผิดซ้าย
//
// SOLUTION:
//   1. ตั้ง BufferSize / WindowSize ตอน start (default 220 cols)
//   2. resize(cols, rows) — ส่ง PS command เพื่ออัปเดตเมื่อ widget resize

import 'dart:async';
import 'dart:convert';
import 'dart:io';

class PowerShellSession {
  final String id;
  final String title;
  Process? _process;
  final StreamController<String> _outputController =
      StreamController.broadcast();
  bool _running = false;

  // เก็บ cols/rows ปัจจุบันไว้ sync กับ PS
  int _currentCols = 220;
  int _currentRows = 50;

  Stream<String> get outputStream => _outputController.stream;
  bool get isRunning => _running;

  PowerShellSession({required this.id, required this.title});

  // ─────────────────────────────────────────────────────────────
  //  start() — สั่งเปิด PowerShell พร้อม UTF-8 + buffer size
  // ─────────────────────────────────────────────────────────────
  Future<void> start({int cols = 220, int rows = 50}) async {
    _currentCols = cols;
    _currentRows = rows;

    // PowerShell init script:
    //   - UTF-8 encoding (Thai support)
    //   - Buffer / Window size ตรง widget จริง (fix text wrapping)
    //   - Custom prompt ที่ไม่ยาวเกิน
    final initScript = '''
\$ErrorActionPreference = 'Continue';
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8;
[Console]::InputEncoding  = [System.Text.Encoding]::UTF8;
\$OutputEncoding           = [System.Text.Encoding]::UTF8;
chcp 65001 | Out-Null;
\$env:PYTHONIOENCODING = 'utf-8';

# ── Fix PTY size: ตั้ง buffer ให้ตรงกับ xterm widget ──────────
try {
  \$bufSize = New-Object System.Management.Automation.Host.Size($cols, 9999);
  \$winSize = New-Object System.Management.Automation.Host.Size($cols, $rows);
  \$Host.UI.RawUI.BufferSize = \$bufSize;
  \$Host.UI.RawUI.WindowSize = \$winSize;
} catch {}

# ── Short prompt (ป้องกัน prompt ยาวเกิน wrap) ────────────────
function prompt {
  \$short = (Get-Location).Path;
  # ถ้า path ยาวเกิน ให้ตัดให้สั้น
  if (\$short.Length -gt 40) {
    \$parts = \$short -split '\\\\';
    \$short  = '..\\' + (\$parts[-2..-1] -join '\\');
  }
  "`e[36mPS`e[0m `e[33m\$short`e[0m`n`e[36m>`e[0m ";
};
Write-Host "";
''';

    try {
      _process = await Process.start(
        'powershell.exe',
        [
          '-NoExit',
          '-ExecutionPolicy', 'Bypass',
          '-NoLogo',
          '-Command', initScript,
        ],
        mode: ProcessStartMode.normal,
        runInShell: false,
        environment: {
          ...Platform.environment,
          'PYTHONIOENCODING': 'utf-8',
          // hint ให้ program ที่รันใน PS รู้ขนาด terminal
          'COLUMNS': '$cols',
          'LINES':   '$rows',
          'TERM':    'xterm-256color',
        },
      );

      _running = true;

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
      _outputController
          .add('\x1B[31mFailed to start PowerShell: $e\x1B[0m\r\n');
    }
  }

  // ─────────────────────────────────────────────────────────────
  //  resize() — เรียกเมื่อ terminal widget เปลี่ยนขนาด
  //  ส่ง PS command เพื่ออัปเดต BufferSize / WindowSize + env vars
  // ─────────────────────────────────────────────────────────────
  void resize(int cols, int rows) {
    if (!_running) return;
    // ไม่ส่งซ้ำถ้าขนาดไม่เปลี่ยน
    if (cols == _currentCols && rows == _currentRows) return;
    _currentCols = cols;
    _currentRows = rows;

    // ส่ง PS command เพื่ออัปเดต buffer size แบบ silent
    final cmd = '''
try {
  \$b = New-Object System.Management.Automation.Host.Size($cols, 9999);
  \$w = New-Object System.Management.Automation.Host.Size($cols, $rows);
  \$Host.UI.RawUI.BufferSize = \$b;
  \$Host.UI.RawUI.WindowSize = \$w;
  \$env:COLUMNS = '$cols';
  \$env:LINES   = '$rows';
} catch {}
''';
    sendRaw(cmd);
  }

  // ─────────────────────────────────────────────────────────────
  //  sendCommand() — ส่ง command จาก autocomplete bar
  // ─────────────────────────────────────────────────────────────
  void sendCommand(String command) {
    if (_process != null && _running) {
      _process!.stdin.writeln(command);
    }
  }

  // sendRaw — ส่ง PS code โดยตรง (ไม่แสดงใน history)
  void sendRaw(String psCode) {
    if (_process != null && _running) {
      _process!.stdin.writeln(psCode);
    }
  }

  Future<void> kill() async {
    _running = false;
    _process?.kill();
    await _outputController.close();
  }
}

// ─────────────────────────────────────────────────────────────────
//  AI / Quick-launch commands
// ─────────────────────────────────────────────────────────────────

class AILaunchCommands {
  static String get codex => r'''
Write-Host "[CyberTerm] Launching OpenAI Codex CLI..." -ForegroundColor Cyan;
if (Get-Command codex -ErrorAction SilentlyContinue) {
    codex
} elseif (Get-Command npx -ErrorAction SilentlyContinue) {
    Write-Host "[CyberTerm] Using npx @openai/codex..." -ForegroundColor Yellow;
    npx @openai/codex
} else {
    Write-Host "[CyberTerm] Codex not found." -ForegroundColor Red;
    Write-Host "Install: npm install -g @openai/codex" -ForegroundColor Yellow;
}
''';

  static String get gemini => r'''
Write-Host "[CyberTerm] Launching Google Gemini CLI..." -ForegroundColor Magenta;
if (Get-Command gemini -ErrorAction SilentlyContinue) {
    gemini
} elseif (Get-Command npx -ErrorAction SilentlyContinue) {
    Write-Host "[CyberTerm] Using npx @google/gemini-cli..." -ForegroundColor Yellow;
    npx @google/gemini-cli
} else {
    Write-Host "[CyberTerm] Gemini CLI not found." -ForegroundColor Red;
    Write-Host "Install: npm install -g @google/generative-ai" -ForegroundColor Yellow;
}
''';

  static String get sysInfo => r'''
Write-Host "═══════════════════════════════" -ForegroundColor Cyan;
Write-Host "  CyberTerm  System Profile"    -ForegroundColor Cyan;
Write-Host "═══════════════════════════════" -ForegroundColor Cyan;
Get-ComputerInfo | Select-Object CsName,OsName,OsArchitecture,CsProcessors,CsTotalPhysicalMemory | Format-List;
Write-Host "═══════════════════════════════" -ForegroundColor Cyan;
''';

  static String get netInfo => r'''
Write-Host "═══ Network Interfaces ═══════" -ForegroundColor Green;
Get-NetIPAddress | Where-Object {$_.AddressFamily -eq "IPv4"} |
  Select-Object InterfaceAlias,IPAddress,PrefixLength | Format-Table -AutoSize;
Write-Host "═══ Active Connections ════════" -ForegroundColor Green;
Get-NetTCPConnection -State Established |
  Select-Object LocalAddress,LocalPort,RemoteAddress,RemotePort | Format-Table -AutoSize;
''';
}
