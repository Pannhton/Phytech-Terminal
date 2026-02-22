// lib/main.dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import 'themes/theme_provider.dart';
import 'services/session_manager.dart';
import 'services/ai_service.dart';
import 'services/autocomplete_service.dart';
import 'screens/main_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Configure window (frameless, custom title bar)
  await windowManager.ensureInitialized();
  const options = WindowOptions(
    size: Size(1280, 800),
    minimumSize: Size(900, 600),
    center: true,
    backgroundColor: Color(0xFF080C10),
    skipTaskbar: false,
    titleBarStyle: TitleBarStyle.hidden,
    title: 'CyberTerm',
  );
  await windowManager.waitUntilReadyToShow(options, () async {
    await windowManager.show();
    await windowManager.focus();
  });

  // Initialize providers
  final themeProvider = ThemeProvider();
  await themeProvider.load();

  final aiService = AiService();
  await aiService.loadKeys();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: themeProvider),
        ChangeNotifierProvider(create: (_) => SessionManager()),
        Provider.value(value: aiService),
        // AutocompleteService — single instance, shared across all tabs
        Provider(create: (_) => AutocompleteService()),
      ],
      child: const CyberTermApp(),
    ),
  );
}

class CyberTermApp extends StatelessWidget {
  const CyberTermApp({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();

    return MaterialApp(
      title: 'CyberTerm',
      debugShowCheckedModeBanner: false,
      theme: theme.themeData,

      // ── Thai + Internationalisation support ─────────────────────
      // Enables Thai locale, date formats, text direction, etc.
      locale: const Locale('th', 'TH'),
      supportedLocales: const [
        Locale('th', 'TH'),   // Thai (primary)
        Locale('en', 'US'),   // English (fallback)
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],

      home: const MainScreen(),
    );
  }
}
