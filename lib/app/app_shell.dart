// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/dashboard/dashboard_screen.dart';
import '../features/farm/farm_screen.dart';
import '../features/feed/feed_screen.dart';
import '../features/finance/finance_screen.dart';
import '../features/ai/ai_screen.dart';
import '../features/settings/settings_screen.dart';
import '../core/services/theme_controller.dart';
import '../core/services/currency_controller.dart';
import '../core/services/el_toque_rate_service.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  StreamSubscription<dynamic>? _connectivitySubscription;
  static const _secureStorage = FlutterSecureStorage();

  Future<void> _refreshRateSilently() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = await _secureStorage.read(key: 'eltoque_api_token');
      if (token == null || token.trim().isEmpty) return;
      final today = DateTime.now();
      final dayKey = '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
      if (prefs.getString('eltoque_last_auto_refresh_day') == dayKey) return;
      final rate = await ElToqueRateService().fetchUsdCup(token);
      await prefs.setDouble('eltoque_usd_cup', rate.cupPerUsd);
      await prefs.setString('eltoque_rate_date', rate.fetchedAt.toIso8601String());
      await prefs.setString('eltoque_last_auto_refresh_day', dayKey);
      if (mounted) setState(() {});
    } catch (_) {
      // Keep the last cached/manual rate when offline or the API is unavailable.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshRateSilently();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connectivitySubscription?.cancel();
    super.dispose();
  }
  int _selectedIndex = 0;
  int _dashboardRefreshToken = 0;
  int _financeRefreshToken = 0;
  int _aiRefreshToken = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ThemeController.instance.load();
    CurrencyController.instance.load();
    _refreshRateSilently();
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((dynamic result) {
      final connected = result is List ? result.any((item) => item != ConnectivityResult.none) : result != ConnectivityResult.none;
      if (connected) _refreshRateSilently();
    });
  }

  List<Widget> _pages(String currency) => [
    DashboardScreen(key: ValueKey('dashboard-$currency'), refreshToken: _dashboardRefreshToken, onNavigate: (index) => setState(() { _selectedIndex = index; if (index == 0) _dashboardRefreshToken++; if (index == 3) _financeRefreshToken++; if (index == 4) _aiRefreshToken++; })),
    FarmScreen(key: ValueKey('farm-$currency')),
    FeedScreen(key: ValueKey('feed-$currency')),
    FinanceScreen(key: ValueKey('finance-$currency-$_financeRefreshToken')),
    AiScreen(key: const ValueKey('ai-assistant'), refreshToken: _aiRefreshToken),
    const SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: CurrencyController.instance.currency,
    builder: (context, currency, _) => Scaffold(
    body: IndexedStack(index: _selectedIndex, children: _pages(currency)),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _selectedIndex,
      onDestinationSelected: (index) => setState(() { _selectedIndex = index; if (index == 0) _dashboardRefreshToken++; if (index == 3) _financeRefreshToken++; if (index == 4) _aiRefreshToken++; }),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.space_dashboard_rounded), selectedIcon: Icon(Icons.space_dashboard), label: 'Inicio'),
        NavigationDestination(icon: Icon(Icons.pets_outlined), selectedIcon: Icon(Icons.pets_rounded), label: 'Granja'),
        NavigationDestination(icon: Icon(Icons.grass_outlined), selectedIcon: Icon(Icons.grass_rounded), label: 'Alimento'),
        NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet_rounded), label: 'Finanzas'),
        NavigationDestination(icon: Icon(Icons.auto_awesome_outlined), selectedIcon: Icon(Icons.auto_awesome_rounded), label: 'IA'),
        NavigationDestination(icon: Icon(Icons.tune_rounded), label: 'Ajustes'),
      ],
    ),
  ));
}
