# CyberTerm v1.0 - Flutter Windows Terminal

## Added Features

### Thai Language Support
- PowerShell: UTF-8 + `chcp 65001` set automatically on every session start
- xterm font chain: NotoSansThai -> Leelawadee UI -> Tahoma -> Angsana New
- Command bar: Flutter TextField with full Windows IME / Thai keyboard support
- AI Chat: All bubbles use NotoSansThai font with Thai fallback chain
- Locale: App locale set to `th_TH` with full `flutter_localizations`
- Run `.\setup_thai_fonts.ps1` once to download the bundled NotoSansThai font

### Smart Command Autocomplete Bar
- Persistent bar at the bottom of every terminal tab
- 200+ commands with Thai descriptions across 11 categories
- Real-time fuzzy filtering as you type
- `Tab` -> complete to longest common prefix
- `Up/Down` -> navigate suggestions OR recall history
- `Enter` -> run selected / current command
- `Esc` -> dismiss suggestions
- Commands sent directly to active PowerShell / SSH session

### SSH Connect
- Click `SSH` in the toolbar to open the connect dialog
- Supports host / port / username / password
- Auto-accepts host key for now (no key store yet)

### Settings
- Store OpenAI / Gemini API keys locally
- Toggle Cyber Dark / Cyber Light theme

## Quick Start

```powershell
# Download Thai fonts (once)
.\setup_thai_fonts.ps1

# Install & run
flutter pub get
flutter run -d windows
```

## New Files

| File | Description |
|---|---|
| `lib/services/autocomplete_service.dart` | 200+ command database with Thai descriptions |
| `lib/widgets/autocomplete_bar.dart` | Smart input bar + dropdown overlay widget |
| `lib/services/session_manager.dart` | Session lifecycle (PowerShell + SSH) |
| `lib/widgets/ssh_connect_dialog.dart` | SSH connect dialog |
| `lib/widgets/settings_dialog.dart` | Settings (API keys + theme) |
| `lib/screens/main_screen.dart` | Main UI shell + toolbar + status bar |
| `lib/themes/app_themes.dart` | Cyber Dark / Light theme definitions |
| `lib/themes/theme_provider.dart` | Persisted theme state |
| `setup_thai_fonts.ps1` | Downloads NotoSansThai font for Thai rendering |
