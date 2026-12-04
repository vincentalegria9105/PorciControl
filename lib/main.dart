import 'package:flutter/material.dart';

import 'features/dashboard/dashboard_screen.dart';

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
    return MaterialApp(
      title: 'PorciControl',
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
      ),
      home: const DashboardScreen(),
    );
  }
}
