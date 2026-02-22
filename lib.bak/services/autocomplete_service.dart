// lib/services/autocomplete_service.dart
//
// Provides real-time command suggestions for the Smart Command Bar.
// Supports: PowerShell cmdlets, aliases, Git, npm, pip, Docker, kubectl,
//           history-based recall, and Thai-language command descriptions.

import 'dart:math' show min;

// ─────────────────────────────────────────────────────────────────
//  Data model
// ─────────────────────────────────────────────────────────────────

class CommandSuggestion {
  final String command;       // actual command text
  final String description;   // Thai + English description
  final String category;      // 'ps', 'git', 'npm', 'docker', 'history', etc.
  final String? example;      // optional usage example
  final int priority;         // higher = appears first (history = 100, exact = 50)

  const CommandSuggestion({
    required this.command,
    required this.description,
    required this.category,
    this.example,
    this.priority = 0,
  });
}

// ─────────────────────────────────────────────────────────────────
//  Autocomplete Service
// ─────────────────────────────────────────────────────────────────

class AutocompleteService {
  final List<String> _history = [];
  final int maxHistory = 200;

  // ── Public API ──────────────────────────────────────────────────

  /// Add a command to history when user submits it
  void addToHistory(String command) {
    final trimmed = command.trim();
    if (trimmed.isEmpty) return;
    _history.remove(trimmed);           // remove duplicate
    _history.insert(0, trimmed);        // add to front
    if (_history.length > maxHistory) _history.removeLast();
  }

  /// Get filtered suggestions for [query]. Returns up to [limit] results.
  List<CommandSuggestion> getSuggestions(String query, {int limit = 10}) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return _recentHistory(limit);

    final results = <CommandSuggestion>[];
    final seen = <String>{};

    // 1. History matches (highest priority)
    for (final h in _history) {
      if (h.toLowerCase().startsWith(q) && seen.add(h)) {
        results.add(CommandSuggestion(
          command: h,
          description: 'ประวัติคำสั่ง · Command history',
          category: 'history',
          priority: 100,
        ));
      }
    }

    // 2. Exact prefix matches from database
    for (final s in _allCommands) {
      if (s.command.toLowerCase().startsWith(q) && seen.add(s.command)) {
        results.add(CommandSuggestion(
          command: s.command,
          description: s.description,
          category: s.category,
          example: s.example,
          priority: 50 + s.priority,
        ));
      }
    }

    // 3. Fuzzy / contains matches
    for (final s in _allCommands) {
      if (s.command.toLowerCase().contains(q) && seen.add(s.command)) {
        results.add(CommandSuggestion(
          command: s.command,
          description: s.description,
          category: s.category,
          example: s.example,
          priority: s.priority,
        ));
      }
    }

    // Sort by priority desc, then alphabetical
    results.sort((a, b) {
      final p = b.priority.compareTo(a.priority);
      return p != 0 ? p : a.command.compareTo(b.command);
    });

    return results.take(limit).toList();
  }

  /// Complete a partial command to the longest common prefix of suggestions
  String? tabComplete(String query) {
    final suggestions = getSuggestions(query, limit: 20);
    if (suggestions.isEmpty) return null;
    if (suggestions.length == 1) return suggestions.first.command;

    // Find longest common prefix
    String prefix = suggestions.first.command;
    for (final s in suggestions.skip(1)) {
      int i = 0;
      while (i < prefix.length && i < s.command.length &&
             prefix[i].toLowerCase() == s.command[i].toLowerCase()) {
        i++;
      }
      prefix = prefix.substring(0, i);
      if (prefix.isEmpty) break;
    }
    return prefix.length > query.length ? prefix : null;
  }

  List<CommandSuggestion> _recentHistory(int limit) {
    return _history.take(limit).map((h) => CommandSuggestion(
      command: h,
      description: 'ประวัติล่าสุด · Recent command',
      category: 'history',
      priority: 100,
    )).toList();
  }

  // ── Command Database ────────────────────────────────────────────

  static final List<CommandSuggestion> _allCommands = [
    // ══ PowerShell Core ══════════════════════════════════════════
    ..._ps,
    // ══ File System ══════════════════════════════════════════════
    ..._fs,
    // ══ Network ══════════════════════════════════════════════════
    ..._net,
    // ══ System Info ══════════════════════════════════════════════
    ..._sys,
    // ══ Git ══════════════════════════════════════════════════════
    ..._git,
    // ══ npm / yarn ═══════════════════════════════════════════════
    ..._npm,
    // ══ Python / pip ═════════════════════════════════════════════
    ..._python,
    // ══ Docker ═══════════════════════════════════════════════════
    ..._docker,
    // ══ kubectl ══════════════════════════════════════════════════
    ..._kubectl,
    // ══ SSH ══════════════════════════════════════════════════════
    ..._ssh,
    // ══ Thai everyday aliases ════════════════════════════════════
    ..._thaiAliases,
  ];

  // ── PowerShell Core ──────────────────────────────────────────
  static const _ps = [
    CommandSuggestion(command: 'Get-ChildItem', description: 'แสดงรายการไฟล์และโฟลเดอร์ · List files/dirs', category: 'ps', example: 'Get-ChildItem -Path . -Recurse', priority: 10),
    CommandSuggestion(command: 'Get-ChildItem -Recurse', description: 'แสดงรายการแบบวนซ้ำ · Recursive list', category: 'ps', priority: 8),
    CommandSuggestion(command: 'Set-Location', description: 'เปลี่ยนไดเรกทอรี · Change directory', category: 'ps', example: 'Set-Location C:\\Users', priority: 10),
    CommandSuggestion(command: 'Get-Content', description: 'อ่านเนื้อหาไฟล์ · Read file content', category: 'ps', example: 'Get-Content file.txt', priority: 9),
    CommandSuggestion(command: 'Set-Content', description: 'เขียนเนื้อหาลงไฟล์ · Write to file', category: 'ps', example: 'Set-Content file.txt "hello"', priority: 7),
    CommandSuggestion(command: 'Add-Content', description: 'ต่อท้ายเนื้อหาในไฟล์ · Append to file', category: 'ps', priority: 6),
    CommandSuggestion(command: 'Copy-Item', description: 'คัดลอกไฟล์/โฟลเดอร์ · Copy file/folder', category: 'ps', example: 'Copy-Item src.txt dst.txt', priority: 9),
    CommandSuggestion(command: 'Move-Item', description: 'ย้ายหรือเปลี่ยนชื่อ · Move or rename', category: 'ps', priority: 9),
    CommandSuggestion(command: 'Remove-Item', description: 'ลบไฟล์/โฟลเดอร์ · Delete file/folder', category: 'ps', example: 'Remove-Item -Recurse -Force folder', priority: 9),
    CommandSuggestion(command: 'Remove-Item -Recurse -Force', description: 'ลบแบบ force วนซ้ำ · Force recursive delete', category: 'ps', priority: 7),
    CommandSuggestion(command: 'New-Item', description: 'สร้างไฟล์หรือโฟลเดอร์ใหม่ · Create file or folder', category: 'ps', example: 'New-Item -ItemType Directory -Name myfolder', priority: 8),
    CommandSuggestion(command: 'New-Item -ItemType Directory', description: 'สร้างโฟลเดอร์ใหม่ · Create directory', category: 'ps', priority: 7),
    CommandSuggestion(command: 'Get-Process', description: 'แสดงรายการโปรเซส · List running processes', category: 'ps', priority: 9),
    CommandSuggestion(command: 'Stop-Process', description: 'หยุดโปรเซส · Kill a process', category: 'ps', example: 'Stop-Process -Name notepad', priority: 8),
    CommandSuggestion(command: 'Start-Process', description: 'รันโปรแกรม · Start a program', category: 'ps', example: 'Start-Process notepad.exe', priority: 8),
    CommandSuggestion(command: 'Get-Service', description: 'แสดงรายการบริการ Windows · List Windows services', category: 'ps', priority: 8),
    CommandSuggestion(command: 'Start-Service', description: 'เริ่มบริการ Windows · Start a service', category: 'ps', priority: 7),
    CommandSuggestion(command: 'Stop-Service', description: 'หยุดบริการ Windows · Stop a service', category: 'ps', priority: 7),
    CommandSuggestion(command: 'Restart-Service', description: 'รีสตาร์ทบริการ · Restart a service', category: 'ps', priority: 7),
    CommandSuggestion(command: 'Get-Variable', description: 'แสดงตัวแปรทั้งหมด · List all variables', category: 'ps', priority: 6),
    CommandSuggestion(command: 'Set-Variable', description: 'กำหนดค่าตัวแปร · Set a variable', category: 'ps', priority: 6),
    CommandSuggestion(command: 'Write-Host', description: 'แสดงข้อความ · Print to console', category: 'ps', example: 'Write-Host "สวัสดี" -ForegroundColor Cyan', priority: 8),
    CommandSuggestion(command: 'Write-Output', description: 'ส่งออกข้อมูล · Write to output stream', category: 'ps', priority: 7),
    CommandSuggestion(command: 'Write-Error', description: 'แสดงข้อความ error · Write error message', category: 'ps', priority: 5),
    CommandSuggestion(command: 'Read-Host', description: 'รับอินพุตจากผู้ใช้ · Read user input', category: 'ps', example: 'Read-Host "กรุณาใส่ชื่อ"', priority: 7),
    CommandSuggestion(command: 'Select-Object', description: 'เลือก property ที่ต้องการ · Select properties', category: 'ps', example: 'Get-Process | Select-Object Name, CPU', priority: 8),
    CommandSuggestion(command: 'Where-Object', description: 'กรองข้อมูล · Filter objects', category: 'ps', example: 'Get-Process | Where-Object {$_.CPU -gt 10}', priority: 8),
    CommandSuggestion(command: 'ForEach-Object', description: 'วนลูปแต่ละรายการ · Iterate each item', category: 'ps', priority: 8),
    CommandSuggestion(command: 'Sort-Object', description: 'จัดเรียงข้อมูล · Sort objects', category: 'ps', priority: 7),
    CommandSuggestion(command: 'Format-Table', description: 'แสดงผลเป็นตาราง · Format as table', category: 'ps', example: 'Get-Process | Format-Table -AutoSize', priority: 7),
    CommandSuggestion(command: 'Format-List', description: 'แสดงผลเป็นรายการ · Format as list', category: 'ps', priority: 7),
    CommandSuggestion(command: 'Out-File', description: 'บันทึกผลลัพธ์ลงไฟล์ · Save output to file', category: 'ps', example: 'Get-Process | Out-File procs.txt', priority: 7),
    CommandSuggestion(command: 'Out-GridView', description: 'แสดงผลในตารางกราฟิก · Show in grid view', category: 'ps', priority: 6),
    CommandSuggestion(command: 'Invoke-WebRequest', description: 'ดาวน์โหลด URL / HTTP request · Web request', category: 'ps', example: 'Invoke-WebRequest https://example.com', priority: 8),
    CommandSuggestion(command: 'Invoke-Expression', description: 'รันสตริงเป็นคำสั่ง · Execute string as command', category: 'ps', priority: 6),
    CommandSuggestion(command: 'Import-Module', description: 'โหลดโมดูล · Import PowerShell module', category: 'ps', priority: 7),
    CommandSuggestion(command: 'Get-Module', description: 'แสดงโมดูลที่โหลด · List loaded modules', category: 'ps', priority: 6),
    CommandSuggestion(command: 'Get-Help', description: 'ดูความช่วยเหลือ · Get help for a command', category: 'ps', example: 'Get-Help Get-ChildItem -Full', priority: 9),
    CommandSuggestion(command: 'Get-Command', description: 'ค้นหาคำสั่ง · Find available commands', category: 'ps', example: 'Get-Command *process*', priority: 8),
    CommandSuggestion(command: 'Get-Alias', description: 'แสดงนามแฝงทั้งหมด · Show all aliases', category: 'ps', priority: 6),
    CommandSuggestion(command: 'Set-Alias', description: 'กำหนดนามแฝงคำสั่ง · Create command alias', category: 'ps', priority: 5),
    CommandSuggestion(command: 'Clear-Host', description: 'ล้างหน้าจอ terminal · Clear screen', category: 'ps', priority: 9),
    CommandSuggestion(command: 'Exit', description: 'ออกจาก PowerShell · Exit PowerShell', category: 'ps', priority: 8),
    CommandSuggestion(command: 'chcp 65001', description: 'ตั้งค่า encoding เป็น UTF-8 (รองรับภาษาไทย) · Set UTF-8 encoding', category: 'ps', priority: 10),
    CommandSuggestion(command: r'[Console]::OutputEncoding = [System.Text.Encoding]::UTF8', description: 'ตั้งค่า PowerShell output เป็น UTF-8 · Set PS output to UTF-8', category: 'ps', priority: 8),
    CommandSuggestion(command: r'$env:PATH', description: 'แสดงตัวแปร PATH · Show PATH variable', category: 'ps', priority: 7),
    CommandSuggestion(command: r'$PSVersionTable', description: 'แสดงเวอร์ชัน PowerShell · Show PS version', category: 'ps', priority: 7),
  ];

  // ── File system shortcuts / aliases ─────────────────────────
  static const _fs = [
    CommandSuggestion(command: 'ls', description: 'แสดงไฟล์ (alias ย่อ) · List files (alias)', category: 'fs', priority: 10),
    CommandSuggestion(command: 'ls -la', description: 'แสดงไฟล์แบบละเอียด · Detailed list', category: 'fs', priority: 9),
    CommandSuggestion(command: 'ls -lh', description: 'แสดงขนาดไฟล์แบบอ่านได้ง่าย · Human-readable sizes', category: 'fs', priority: 8),
    CommandSuggestion(command: 'cd', description: 'เปลี่ยนไดเรกทอรี · Change directory', category: 'fs', priority: 10),
    CommandSuggestion(command: 'cd ..', description: 'ขึ้นไปโฟลเดอร์บน · Go up one level', category: 'fs', priority: 9),
    CommandSuggestion(command: 'cd ~', description: 'ไปโฟลเดอร์ home · Go to home directory', category: 'fs', priority: 8),
    CommandSuggestion(command: 'pwd', description: 'แสดงเส้นทางปัจจุบัน · Print working directory', category: 'fs', priority: 9),
    CommandSuggestion(command: 'mkdir', description: 'สร้างโฟลเดอร์ · Make directory', category: 'fs', priority: 9),
    CommandSuggestion(command: 'cat', description: 'แสดงเนื้อหาไฟล์ · Show file content', category: 'fs', priority: 9),
    CommandSuggestion(command: 'cp', description: 'คัดลอก · Copy', category: 'fs', priority: 9),
    CommandSuggestion(command: 'mv', description: 'ย้าย/เปลี่ยนชื่อ · Move/rename', category: 'fs', priority: 9),
    CommandSuggestion(command: 'rm', description: 'ลบไฟล์ · Remove file', category: 'fs', priority: 9),
    CommandSuggestion(command: 'rm -rf', description: 'ลบแบบบังคับทั้งหมด ⚠️ ใช้ระวัง · Force remove all', category: 'fs', priority: 7),
    CommandSuggestion(command: 'touch', description: 'สร้างไฟล์เปล่า · Create empty file', category: 'fs', priority: 8),
    CommandSuggestion(command: 'echo', description: 'พิมพ์ข้อความ · Print text', category: 'fs', priority: 8),
    CommandSuggestion(command: 'type', description: 'แสดงเนื้อหาไฟล์ (Windows) · Show file (Windows)', category: 'fs', priority: 7),
    CommandSuggestion(command: 'dir', description: 'แสดงรายการ (Windows) · List directory (Windows)', category: 'fs', priority: 8),
    CommandSuggestion(command: 'tree', description: 'แสดงโครงสร้างโฟลเดอร์ · Show folder tree', category: 'fs', example: 'tree /f', priority: 7),
    CommandSuggestion(command: 'find . -name', description: 'ค้นหาไฟล์ · Search for file', category: 'fs', example: 'find . -name "*.txt"', priority: 8),
  ];

  // ── Network ──────────────────────────────────────────────────
  static const _net = [
    CommandSuggestion(command: 'ping', description: 'ทดสอบการเชื่อมต่อ · Ping a host', category: 'net', example: 'ping google.com', priority: 9),
    CommandSuggestion(command: 'ping -t', description: 'ping แบบต่อเนื่อง · Continuous ping', category: 'net', priority: 8),
    CommandSuggestion(command: 'ipconfig', description: 'แสดงข้อมูล IP · Show IP config', category: 'net', priority: 9),
    CommandSuggestion(command: 'ipconfig /all', description: 'แสดงข้อมูล IP แบบละเอียด · Full IP info', category: 'net', priority: 8),
    CommandSuggestion(command: 'ipconfig /flushdns', description: 'ล้างแคช DNS · Flush DNS cache', category: 'net', priority: 7),
    CommandSuggestion(command: 'nslookup', description: 'ค้นหา DNS · DNS lookup', category: 'net', example: 'nslookup google.com', priority: 8),
    CommandSuggestion(command: 'netstat -an', description: 'แสดงพอร์ตที่เปิดอยู่ · Show open ports', category: 'net', priority: 8),
    CommandSuggestion(command: 'netstat -b', description: 'แสดงโปรแกรมที่ใช้เน็ต · Show processes using network', category: 'net', priority: 7),
    CommandSuggestion(command: 'tracert', description: 'ติดตามเส้นทาง network · Trace route', category: 'net', example: 'tracert google.com', priority: 7),
    CommandSuggestion(command: 'curl', description: 'HTTP request (curl) · Make HTTP request', category: 'net', example: 'curl https://api.example.com', priority: 8),
    CommandSuggestion(command: 'wget', description: 'ดาวน์โหลดไฟล์ · Download file', category: 'net', example: 'wget https://example.com/file.zip', priority: 8),
    CommandSuggestion(command: 'ssh', description: 'เชื่อมต่อ SSH · Connect via SSH', category: 'net', example: 'ssh user@hostname', priority: 9),
    CommandSuggestion(command: 'scp', description: 'คัดลอกไฟล์ผ่าน SSH · Copy file via SSH', category: 'net', example: 'scp file.txt user@host:/path', priority: 7),
    CommandSuggestion(command: 'sftp', description: 'เชื่อมต่อ SFTP · Connect via SFTP', category: 'net', example: 'sftp user@hostname', priority: 7),
    CommandSuggestion(command: 'Test-NetConnection', description: 'ทดสอบ network (PowerShell) · Test network connection', category: 'net', example: 'Test-NetConnection google.com -Port 443', priority: 8),
  ];

  // ── System Info ─────────────────────────────────────────────
  static const _sys = [
    CommandSuggestion(command: 'systeminfo', description: 'ข้อมูลระบบทั้งหมด · Full system info', category: 'sys', priority: 8),
    CommandSuggestion(command: 'tasklist', description: 'แสดงรายการโปรเซส · List processes', category: 'sys', priority: 8),
    CommandSuggestion(command: 'taskkill /F /IM', description: 'ฆ่าโปรเซส · Kill process by name', category: 'sys', example: 'taskkill /F /IM notepad.exe', priority: 7),
    CommandSuggestion(command: 'wmic cpu get name', description: 'แสดงข้อมูล CPU · Show CPU info', category: 'sys', priority: 7),
    CommandSuggestion(command: 'wmic memorychip get capacity', description: 'แสดงข้อมูล RAM · Show RAM info', category: 'sys', priority: 6),
    CommandSuggestion(command: 'Get-ComputerInfo', description: 'ข้อมูลคอมพิวเตอร์ (PS) · Computer info (PS)', category: 'sys', priority: 8),
    CommandSuggestion(command: 'Get-Disk', description: 'ข้อมูลดิสก์ · Disk info', category: 'sys', priority: 7),
    CommandSuggestion(command: 'Get-WmiObject Win32_OperatingSystem', description: 'ข้อมูล OS · OS info', category: 'sys', priority: 6),
    CommandSuggestion(command: 'whoami', description: 'แสดงผู้ใช้ปัจจุบัน · Show current user', category: 'sys', priority: 8),
    CommandSuggestion(command: 'hostname', description: 'แสดงชื่อเครื่อง · Show computer name', category: 'sys', priority: 8),
    CommandSuggestion(command: 'date', description: 'แสดงวันที่และเวลา · Show date/time', category: 'sys', priority: 7),
    CommandSuggestion(command: 'ver', description: 'แสดงเวอร์ชัน Windows · Windows version', category: 'sys', priority: 7),
    CommandSuggestion(command: 'cls', description: 'ล้างหน้าจอ · Clear screen', category: 'sys', priority: 10),
    CommandSuggestion(command: 'clear', description: 'ล้างหน้าจอ · Clear screen', category: 'sys', priority: 10),
    CommandSuggestion(command: 'history', description: 'แสดงประวัติคำสั่ง · Show command history', category: 'sys', priority: 8),
    CommandSuggestion(command: 'set', description: 'แสดงตัวแปรสภาพแวดล้อม · Show env vars', category: 'sys', priority: 7),
    CommandSuggestion(command: r'$env:', description: 'เข้าถึงตัวแปร env (PS) · Access env var (PS)', category: 'sys', example: r'$env:USERPROFILE', priority: 7),
  ];

  // ── Git ──────────────────────────────────────────────────────
  static const _git = [
    CommandSuggestion(command: 'git init', description: 'เริ่มต้น Git repository · Initialize git repo', category: 'git', priority: 9),
    CommandSuggestion(command: 'git clone', description: 'โคลน repository · Clone a repository', category: 'git', example: 'git clone https://github.com/user/repo.git', priority: 10),
    CommandSuggestion(command: 'git status', description: 'ตรวจสอบสถานะ · Check git status', category: 'git', priority: 10),
    CommandSuggestion(command: 'git add .', description: 'เพิ่มทุกไฟล์ · Stage all files', category: 'git', priority: 10),
    CommandSuggestion(command: 'git add', description: 'เพิ่มไฟล์ที่ต้องการ · Stage specific files', category: 'git', priority: 9),
    CommandSuggestion(command: 'git commit -m', description: 'บันทึก commit พร้อม message · Commit with message', category: 'git', example: 'git commit -m "แก้ไข bug การแสดงผล"', priority: 10),
    CommandSuggestion(command: 'git push', description: 'อัปโหลดไปยัง remote · Push to remote', category: 'git', priority: 10),
    CommandSuggestion(command: 'git push origin main', description: 'push ไปยัง branch main · Push to main', category: 'git', priority: 9),
    CommandSuggestion(command: 'git pull', description: 'ดึงการเปลี่ยนแปลงล่าสุด · Pull latest changes', category: 'git', priority: 10),
    CommandSuggestion(command: 'git pull origin main', description: 'pull จาก branch main · Pull from main', category: 'git', priority: 9),
    CommandSuggestion(command: 'git fetch', description: 'ดึงข้อมูล remote โดยไม่ merge · Fetch without merge', category: 'git', priority: 8),
    CommandSuggestion(command: 'git branch', description: 'แสดงรายการ branch · List branches', category: 'git', priority: 9),
    CommandSuggestion(command: 'git branch -a', description: 'แสดง branch ทั้งหมด · List all branches', category: 'git', priority: 8),
    CommandSuggestion(command: 'git checkout', description: 'สลับ branch · Switch branch', category: 'git', priority: 9),
    CommandSuggestion(command: 'git checkout -b', description: 'สร้างและสลับไป branch ใหม่ · Create + switch branch', category: 'git', priority: 9),
    CommandSuggestion(command: 'git switch', description: 'สลับ branch (คำสั่งใหม่) · Switch branch (new cmd)', category: 'git', priority: 8),
    CommandSuggestion(command: 'git switch -c', description: 'สร้าง branch ใหม่ · Create new branch', category: 'git', priority: 8),
    CommandSuggestion(command: 'git merge', description: 'รวม branch · Merge branch', category: 'git', priority: 9),
    CommandSuggestion(command: 'git rebase', description: 'ย้าย commit ไปบน branch อื่น · Rebase commits', category: 'git', priority: 7),
    CommandSuggestion(command: 'git log', description: 'ดูประวัติ commit · View commit history', category: 'git', priority: 9),
    CommandSuggestion(command: 'git log --oneline', description: 'ดูประวัติแบบย่อ · Compact history', category: 'git', priority: 8),
    CommandSuggestion(command: 'git log --graph --oneline', description: 'ดูกราฟ branch · Branch graph', category: 'git', priority: 7),
    CommandSuggestion(command: 'git diff', description: 'ดูการเปลี่ยนแปลง · View changes', category: 'git', priority: 9),
    CommandSuggestion(command: 'git stash', description: 'เก็บการเปลี่ยนแปลงชั่วคราว · Stash changes', category: 'git', priority: 8),
    CommandSuggestion(command: 'git stash pop', description: 'นำการเปลี่ยนแปลงที่เก็บไว้กลับมา · Restore stash', category: 'git', priority: 8),
    CommandSuggestion(command: 'git reset --hard HEAD', description: 'ยกเลิกการเปลี่ยนแปลงทั้งหมด ⚠️ · Reset all changes', category: 'git', priority: 7),
    CommandSuggestion(command: 'git remote -v', description: 'แสดง remote URL · Show remote URLs', category: 'git', priority: 7),
    CommandSuggestion(command: 'git remote add origin', description: 'เพิ่ม remote · Add remote', category: 'git', priority: 7),
    CommandSuggestion(command: 'git tag', description: 'แสดง tag ทั้งหมด · List tags', category: 'git', priority: 6),
    CommandSuggestion(command: 'git tag -a', description: 'สร้าง annotated tag · Create annotated tag', category: 'git', priority: 6),
    CommandSuggestion(command: 'git config --global user.name', description: 'ตั้งชื่อผู้ใช้ Git · Set git username', category: 'git', priority: 6),
    CommandSuggestion(command: 'git config --global user.email', description: 'ตั้งอีเมล Git · Set git email', category: 'git', priority: 6),
    CommandSuggestion(command: 'git config --list', description: 'แสดงการตั้งค่า Git · Show git config', category: 'git', priority: 6),
  ];

  // ── npm / yarn ───────────────────────────────────────────────
  static const _npm = [
    CommandSuggestion(command: 'npm init', description: 'สร้าง package.json ใหม่ · Init package.json', category: 'npm', priority: 8),
    CommandSuggestion(command: 'npm init -y', description: 'สร้าง package.json อัตโนมัติ · Auto init', category: 'npm', priority: 8),
    CommandSuggestion(command: 'npm install', description: 'ติดตั้ง dependencies ทั้งหมด · Install all deps', category: 'npm', priority: 10),
    CommandSuggestion(command: 'npm install -g', description: 'ติดตั้ง package แบบ global · Install globally', category: 'npm', priority: 8),
    CommandSuggestion(command: 'npm install --save-dev', description: 'ติดตั้ง dev dependency · Install dev dep', category: 'npm', priority: 7),
    CommandSuggestion(command: 'npm uninstall', description: 'ถอนการติดตั้ง package · Uninstall package', category: 'npm', priority: 7),
    CommandSuggestion(command: 'npm run', description: 'รัน script · Run npm script', category: 'npm', example: 'npm run dev', priority: 9),
    CommandSuggestion(command: 'npm run dev', description: 'รัน dev server · Start dev server', category: 'npm', priority: 9),
    CommandSuggestion(command: 'npm run build', description: 'build โปรเจค · Build project', category: 'npm', priority: 9),
    CommandSuggestion(command: 'npm run start', description: 'รันโปรเจค · Start project', category: 'npm', priority: 8),
    CommandSuggestion(command: 'npm run test', description: 'รัน tests · Run tests', category: 'npm', priority: 8),
    CommandSuggestion(command: 'npm list', description: 'แสดง packages ที่ติดตั้ง · List installed', category: 'npm', priority: 7),
    CommandSuggestion(command: 'npm update', description: 'อัปเดต packages · Update packages', category: 'npm', priority: 7),
    CommandSuggestion(command: 'npm audit', description: 'ตรวจสอบช่องโหว่ · Security audit', category: 'npm', priority: 7),
    CommandSuggestion(command: 'npm audit fix', description: 'แก้ไขช่องโหว่อัตโนมัติ · Auto-fix vulnerabilities', category: 'npm', priority: 7),
    CommandSuggestion(command: 'npm cache clean --force', description: 'ล้าง npm cache · Clear npm cache', category: 'npm', priority: 6),
    CommandSuggestion(command: 'npx', description: 'รัน package โดยไม่ต้องติดตั้ง · Run without install', category: 'npm', example: 'npx create-react-app myapp', priority: 8),
    CommandSuggestion(command: 'yarn install', description: 'ติดตั้ง dependencies (yarn) · Yarn install', category: 'npm', priority: 8),
    CommandSuggestion(command: 'yarn add', description: 'เพิ่ม package (yarn) · Add package (yarn)', category: 'npm', priority: 7),
    CommandSuggestion(command: 'yarn dev', description: 'รัน dev server (yarn) · Yarn dev', category: 'npm', priority: 8),
  ];

  // ── Python / pip ─────────────────────────────────────────────
  static const _python = [
    CommandSuggestion(command: 'python', description: 'เปิด Python REPL · Start Python REPL', category: 'python', priority: 9),
    CommandSuggestion(command: 'python --version', description: 'แสดงเวอร์ชัน Python · Python version', category: 'python', priority: 7),
    CommandSuggestion(command: 'python -m venv venv', description: 'สร้าง virtual environment · Create venv', category: 'python', priority: 8),
    CommandSuggestion(command: '.\\venv\\Scripts\\Activate.ps1', description: 'เปิดใช้ venv (Windows PS) · Activate venv', category: 'python', priority: 8),
    CommandSuggestion(command: 'pip install', description: 'ติดตั้ง Python package · Install package', category: 'python', example: 'pip install requests', priority: 9),
    CommandSuggestion(command: 'pip install -r requirements.txt', description: 'ติดตั้งจาก requirements · Install from file', category: 'python', priority: 9),
    CommandSuggestion(command: 'pip list', description: 'แสดง packages ที่ติดตั้ง · List packages', category: 'python', priority: 7),
    CommandSuggestion(command: 'pip freeze', description: 'แสดง packages พร้อมเวอร์ชัน · Freeze packages', category: 'python', priority: 7),
    CommandSuggestion(command: 'pip freeze > requirements.txt', description: 'บันทึก dependencies · Save requirements', category: 'python', priority: 7),
    CommandSuggestion(command: 'pip uninstall', description: 'ถอน Python package · Uninstall package', category: 'python', priority: 7),
    CommandSuggestion(command: 'python -m pip install --upgrade pip', description: 'อัปเดต pip · Upgrade pip', category: 'python', priority: 6),
    CommandSuggestion(command: 'python manage.py', description: 'Django management · Django manage.py', category: 'python', example: 'python manage.py runserver', priority: 7),
    CommandSuggestion(command: 'python manage.py runserver', description: 'รัน Django server · Start Django', category: 'python', priority: 7),
    CommandSuggestion(command: 'python manage.py migrate', description: 'รัน database migrations · Run migrations', category: 'python', priority: 7),
  ];

  // ── Docker ───────────────────────────────────────────────────
  static const _docker = [
    CommandSuggestion(command: 'docker ps', description: 'แสดง containers ที่ทำงานอยู่ · List running containers', category: 'docker', priority: 9),
    CommandSuggestion(command: 'docker ps -a', description: 'แสดง containers ทั้งหมด · List all containers', category: 'docker', priority: 8),
    CommandSuggestion(command: 'docker images', description: 'แสดง images ทั้งหมด · List images', category: 'docker', priority: 8),
    CommandSuggestion(command: 'docker pull', description: 'ดาวน์โหลด image · Pull image', category: 'docker', example: 'docker pull nginx', priority: 8),
    CommandSuggestion(command: 'docker run', description: 'รัน container · Run container', category: 'docker', example: 'docker run -it ubuntu bash', priority: 9),
    CommandSuggestion(command: 'docker run -d', description: 'รัน container แบบ background · Run detached', category: 'docker', priority: 8),
    CommandSuggestion(command: 'docker run -p', description: 'รัน container พร้อม port mapping · Run with port', category: 'docker', example: 'docker run -p 8080:80 nginx', priority: 8),
    CommandSuggestion(command: 'docker stop', description: 'หยุด container · Stop container', category: 'docker', priority: 8),
    CommandSuggestion(command: 'docker start', description: 'เริ่ม container · Start container', category: 'docker', priority: 7),
    CommandSuggestion(command: 'docker rm', description: 'ลบ container · Remove container', category: 'docker', priority: 7),
    CommandSuggestion(command: 'docker rmi', description: 'ลบ image · Remove image', category: 'docker', priority: 7),
    CommandSuggestion(command: 'docker exec -it', description: 'เข้า container ที่กำลังทำงาน · Exec into container', category: 'docker', example: 'docker exec -it mycontainer bash', priority: 8),
    CommandSuggestion(command: 'docker logs', description: 'ดู logs ของ container · View logs', category: 'docker', priority: 8),
    CommandSuggestion(command: 'docker logs -f', description: 'ดู logs แบบ real-time · Follow logs', category: 'docker', priority: 8),
    CommandSuggestion(command: 'docker build -t', description: 'build image จาก Dockerfile · Build image', category: 'docker', example: 'docker build -t myapp:latest .', priority: 8),
    CommandSuggestion(command: 'docker-compose up', description: 'รัน services ทั้งหมด · Start all services', category: 'docker', priority: 9),
    CommandSuggestion(command: 'docker-compose up -d', description: 'รัน services แบบ background · Detached compose', category: 'docker', priority: 9),
    CommandSuggestion(command: 'docker-compose down', description: 'หยุดและลบ services · Stop and remove', category: 'docker', priority: 8),
    CommandSuggestion(command: 'docker-compose logs', description: 'ดู logs ทุก service · All service logs', category: 'docker', priority: 7),
    CommandSuggestion(command: 'docker system prune', description: 'ล้าง resources ที่ไม่ใช้ · Clean unused resources', category: 'docker', priority: 7),
  ];

  // ── kubectl ──────────────────────────────────────────────────
  static const _kubectl = [
    CommandSuggestion(command: 'kubectl get pods', description: 'แสดง pods ทั้งหมด · List pods', category: 'k8s', priority: 9),
    CommandSuggestion(command: 'kubectl get nodes', description: 'แสดง nodes · List nodes', category: 'k8s', priority: 8),
    CommandSuggestion(command: 'kubectl get services', description: 'แสดง services · List services', category: 'k8s', priority: 8),
    CommandSuggestion(command: 'kubectl describe pod', description: 'รายละเอียด pod · Describe pod', category: 'k8s', priority: 7),
    CommandSuggestion(command: 'kubectl logs', description: 'ดู logs ของ pod · View pod logs', category: 'k8s', priority: 8),
    CommandSuggestion(command: 'kubectl apply -f', description: 'ใช้งาน config ไฟล์ · Apply config file', category: 'k8s', priority: 8),
    CommandSuggestion(command: 'kubectl delete', description: 'ลบ resource · Delete resource', category: 'k8s', priority: 7),
    CommandSuggestion(command: 'kubectl exec -it', description: 'เข้า pod · Exec into pod', category: 'k8s', priority: 7),
    CommandSuggestion(command: 'kubectl port-forward', description: 'port forward จาก pod · Port forward', category: 'k8s', priority: 7),
    CommandSuggestion(command: 'kubectl get all', description: 'แสดง resources ทั้งหมด · Get all resources', category: 'k8s', priority: 8),
  ];

  // ── SSH shortcuts ────────────────────────────────────────────
  static const _ssh = [
    CommandSuggestion(command: 'ssh-keygen -t rsa', description: 'สร้าง SSH key · Generate SSH key', category: 'ssh', priority: 7),
    CommandSuggestion(command: 'ssh-keygen -t ed25519', description: 'สร้าง SSH key แบบ ed25519 · Generate ed25519 key', category: 'ssh', priority: 7),
    CommandSuggestion(command: 'ssh-copy-id', description: 'คัดลอก key ไปยัง server · Copy key to server', category: 'ssh', priority: 7),
    CommandSuggestion(command: 'ssh -L', description: 'Local port forwarding · Local tunnel', category: 'ssh', example: 'ssh -L 8080:localhost:80 user@host', priority: 6),
    CommandSuggestion(command: 'ssh -R', description: 'Remote port forwarding · Remote tunnel', category: 'ssh', priority: 5),
    CommandSuggestion(command: 'ssh -i', description: 'ใช้ private key ที่กำหนด · Use specific key', category: 'ssh', example: 'ssh -i ~/.ssh/mykey user@host', priority: 7),
  ];

  // ── Thai everyday aliases ────────────────────────────────────
  static const _thaiAliases = [
    CommandSuggestion(command: 'chcp 65001', description: '🇹🇭 เปิดใช้งานภาษาไทยใน terminal · Enable Thai in terminal', category: 'thai', priority: 15),
    CommandSuggestion(command: 'chcp 874', description: '🇹🇭 เปลี่ยนเป็น code page ภาษาไทย · Thai codepage 874', category: 'thai', priority: 10),
    CommandSuggestion(command: r'[System.Console]::OutputEncoding = [System.Text.Encoding]::UTF8', description: '🇹🇭 ตั้งค่า encoding UTF-8 สำหรับภาษาไทย · UTF-8 for Thai text', category: 'thai', priority: 12),
  ];
}
