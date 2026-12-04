import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Shared display-currency state. Every tab listens through the app shell.
class CurrencyController {
  CurrencyController._();
  static final CurrencyController instance = CurrencyController._();

  final ValueNotifier<String> currency = ValueNotifier<String>('USD');

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    currency.value = prefs.getString('display_currency') == 'cup' ? 'CUP' : 'USD';
  }

  Future<void> setCurrency(String value) async {
    final normalized = value.toLowerCase() == 'cup' ? 'cup' : 'usd';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('display_currency', normalized);
    currency.value = normalized == 'cup' ? 'CUP' : 'USD';
  }
}
