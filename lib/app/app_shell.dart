// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

import '../features/dashboard/dashboard_screen.dart';
import '../features/farm/farm_screen.dart';
import '../features/feed/feed_screen.dart';
import '../features/finance/finance_screen.dart';
import '../features/settings/settings_screen.dart';
import '../core/services/theme_controller.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    ThemeController.instance.load();
  }

  late final List<Widget> _pages = [
    DashboardScreen(onNavigate: (index) => setState(() => _selectedIndex = index)),
    const FarmScreen(),
    const FeedScreen(),
    const FinanceScreen(),
    const SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(index: _selectedIndex, children: _pages),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _selectedIndex,
      onDestinationSelected: (index) => setState(() => _selectedIndex = index),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.space_dashboard_rounded), selectedIcon: Icon(Icons.space_dashboard), label: 'Inicio'),
        NavigationDestination(icon: Icon(Icons.pets_outlined), selectedIcon: Icon(Icons.pets_rounded), label: 'Granja'),
        NavigationDestination(icon: Icon(Icons.grass_outlined), selectedIcon: Icon(Icons.grass_rounded), label: 'Alimento'),
        NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet_rounded), label: 'Finanzas'),
        NavigationDestination(icon: Icon(Icons.tune_rounded), label: 'Ajustes'),
      ],
    ),
  );
}
