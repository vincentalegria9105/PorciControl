// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
class ThemeController {
  ThemeController._();
  static final instance = ThemeController._();
  final mode = ValueNotifier<ThemeMode>(ThemeMode.system);
  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    mode.value = _mode(p.getString('appearance_mode') ?? 'system');
  }
  ThemeMode _mode(String v) => v == 'amoled' ? ThemeMode.dark : v == 'light' ? ThemeMode.light : ThemeMode.system;
  Future<void> setAppearance(String v) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('appearance_mode', v);
    mode.value = _mode(v);
  }
}