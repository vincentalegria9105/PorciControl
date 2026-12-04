// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

import 'app/app_shell.dart';
import 'core/services/theme_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PorciControlApp());
}

class PorciControlApp extends StatelessWidget {
  const PorciControlApp({super.key});

  static const Color forest = Color(0xFF173F35);
  static const Color gold = Color(0xFFD6A84F);
  static const Color canvas = Color(0xFFF6F5F0);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(valueListenable: ThemeController.instance.mode, builder: (context, themeMode, _) => MaterialApp(
      title: 'PorciControl',
      themeMode: themeMode,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: canvas,
        colorScheme: ColorScheme.fromSeed(
          seedColor: forest,
          primary: forest,
          secondary: gold,
          surface: Colors.white,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: forest,
          foregroundColor: Colors.white,
          centerTitle: false,
          elevation: 0,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFEAE9E2)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF7F7F3),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE4E5DE)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE4E5DE)),
          ),
        ),
      ),
      darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark, scaffoldBackgroundColor: Colors.black,
        colorScheme: const ColorScheme.dark(primary: Color(0xFFD6A84F), secondary: Color(0xFFD6A84F), surface: Color(0xFF101010)),
        appBarTheme: const AppBarTheme(backgroundColor: Colors.black, foregroundColor: Colors.white, elevation: 0),
        cardTheme: CardThemeData(color: const Color(0xFF101010), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFF292929)))),
        inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: const Color(0xFF121212), border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF333333)))),
        navigationBarTheme: const NavigationBarThemeData(backgroundColor: Colors.black, indicatorColor: Color(0xFF292216))),
      home: const AppShell(),
    ));
  }
}
