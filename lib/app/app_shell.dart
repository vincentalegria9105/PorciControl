import 'package:flutter/material.dart';

import '../features/dashboard/dashboard_screen.dart';
import '../features/settings/settings_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;

  static const _pages = <Widget>[
    DashboardScreen(),
    _PlaceholderPage(
      title: 'Granja',
      subtitle: 'Aquí administrarás tus lotes y animales.',
      icon: Icons.pets_rounded,
    ),
    _PlaceholderPage(
      title: 'Inventario',
      subtitle: 'Existencias, compras y consumo de alimento en kg.',
      icon: Icons.inventory_2_rounded,
    ),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Inicio'),
          NavigationDestination(icon: Icon(Icons.pets_rounded), label: 'Granja'),
          NavigationDestination(icon: Icon(Icons.inventory_2_rounded), label: 'Stock'),
          NavigationDestination(icon: Icon(Icons.tune_rounded), label: 'Ajustes'),
        ],
      ),
    );
  }
}

class _PlaceholderPage extends StatelessWidget {
  const _PlaceholderPage({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 54, color: const Color(0xFFD6A84F)),
              const SizedBox(height: 16),
              Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(subtitle, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              const Text('Módulo en desarrollo', style: TextStyle(color: Colors.black54)),
            ],
          ),
        ),
      ),
    );
  }
}
