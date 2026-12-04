// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/measurement_and_money.dart';
import '../../core/services/theme_controller.dart';
import '../../core/services/currency_controller.dart';
import '../../core/services/el_toque_rate_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  static const _storage = FlutterSecureStorage();
  static const _weightKey = 'weight_unit';
  static const _currencyKey = 'display_currency';
  static const _rateKey = 'eltoque_usd_cup';
  static const _rateDateKey = 'eltoque_rate_date';

  WeightUnit _weightUnit = WeightUnit.kilograms;
  CurrencyCode _currency = CurrencyCode.usd;
  double? _cupPerUsd;
  DateTime? _rateDate;
  bool _loading = true;
  String _appearance = 'system';
  bool _refreshing = false;
  String? _message;
  final _tokenController = TextEditingController();
  final _manualRateController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSettings().then((_) { if (mounted) _refreshRate(silent: true); });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshRate(silent: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tokenController.dispose();
    _manualRateController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final savedWeight = prefs.getString(_weightKey);
    final savedCurrency = prefs.getString(_currencyKey);
    final savedRate = prefs.getDouble(_rateKey);
    final savedDate = prefs.getString(_rateDateKey);
    final appearance = prefs.getString('appearance_mode') ?? 'system';
    if (!mounted) return;
    setState(() {
      _weightUnit = savedWeight == 'pounds' ? WeightUnit.pounds : WeightUnit.kilograms;
      _currency = savedCurrency == 'cup' ? CurrencyCode.cup : CurrencyCode.usd;
      _cupPerUsd = savedRate;
      _rateDate = savedDate == null ? null : DateTime.tryParse(savedDate);
      _appearance = appearance;
      _loading = false;
    });
  }

  Future<void> _saveWeight(WeightUnit? value) async {
    if (value == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_weightKey, value.name);
    if (mounted) setState(() => _weightUnit = value);
  }

  Future<void> _saveCurrency(CurrencyCode? value) async {
    if (value == null) return;
    await CurrencyController.instance.setCurrency(value.name);
    if (mounted) setState(() => _currency = value);
  }

  Future<void> _refreshRate({bool silent = false}) async {
    if (!mounted) return;
    setState(() {
      _refreshing = true;
      if (!silent) _message = null;
    });
    try {
      final token = await _storage.read(key: 'eltoque_api_token');
      final prefs = await SharedPreferences.getInstance();
      final today = DateTime.now();
      final dayKey = '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
      if (silent && prefs.getString('eltoque_last_auto_refresh_day') == dayKey) return;
      final rate = await ElToqueRateService().fetchUsdCup(token ?? '');
      await prefs.setDouble(_rateKey, rate.cupPerUsd);
      await prefs.setString(_rateDateKey, rate.fetchedAt.toIso8601String());
      await prefs.setString('eltoque_last_auto_refresh_day', dayKey);
      if (!mounted) return;
      setState(() {
        _cupPerUsd = rate.cupPerUsd;
        _rateDate = rate.fetchedAt;
        _message = 'Tasa actualizada desde elTOQUE.';
      });
    } catch (error) {
      if (mounted && !silent) setState(() => _message = error.toString());
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _saveToken() async {
    await _storage.write(key: 'eltoque_api_token', value: _tokenController.text.trim());
    _tokenController.clear();
    if (mounted) {
      setState(() => _message = 'Token guardado de forma segura en este dispositivo.');
      _refreshRate();
    }
  }

  Future<void> _saveManualRate() async {
    final rate = double.tryParse(_manualRateController.text.trim().replaceAll(',', '.'));
    if (rate == null || rate <= 0) {
      setState(() => _message = 'Escribe una tasa válida mayor que cero.');
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    await prefs.setDouble(_rateKey, rate);
    await prefs.setString(_rateDateKey, now.toIso8601String());
    if (!mounted) return;
    setState(() {
      _cupPerUsd = rate;
      _rateDate = now;
      _message = 'Tasa manual guardada. Se usará hasta actualizarla.';
    });
    _manualRateController.clear();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text('Apariencia', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          SegmentedButton<String>(segments: const [ButtonSegment(value: 'light', label: Text('Claro')), ButtonSegment(value: 'amoled', label: Text('AMOLED')), ButtonSegment(value: 'system', label: Text('Sistema'))], selected: {_appearance}, onSelectionChanged: (v) async { await ThemeController.instance.setAppearance(v.first); if (mounted) setState(() => _appearance = v.first); }),
          const SizedBox(height: 26),
          const Text('Unidades de peso', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text('Los pesos se guardan internamente en kilogramos para mantener cálculos consistentes.'),
          const SizedBox(height: 10),
          SegmentedButton<WeightUnit>(
            segments: const [
              ButtonSegment(value: WeightUnit.kilograms, label: Text('Kilogramos (kg)')),
              ButtonSegment(value: WeightUnit.pounds, label: Text('Libras (lb)')),
            ],
            selected: {_weightUnit},
            onSelectionChanged: (value) => _saveWeight(value.first),
          ),
          const SizedBox(height: 26),
          const Text('Moneda de trabajo', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text('Puedes registrar operaciones en USD o CUP y consultar sus equivalencias.'),
          const SizedBox(height: 10),
          SegmentedButton<CurrencyCode>(
            segments: const [
              ButtonSegment(value: CurrencyCode.usd, label: Text('USD')),
              ButtonSegment(value: CurrencyCode.cup, label: Text('CUP')),
            ],
            selected: {_currency},
            onSelectionChanged: (value) async { await _saveCurrency(value.first); if (mounted) _refreshRate(silent: true); },
          ),
          const SizedBox(height: 26),
          const Text('Cambio USD / CUP', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _cupPerUsd == null ? 'Todavía no hay una tasa guardada' : '1 USD = ${_cupPerUsd!.toStringAsFixed(2)} CUP',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFF173F35)),
                  ),
                  const SizedBox(height: 5),
                  Text(_rateDate == null ? 'Sin fecha de actualización' : 'Actualizada: ${_rateDate!.toLocal()}'),
                  const SizedBox(height: 10),
                  const Text('Fuente: elTOQUE · Tasa representativa del mercado informal. Es una referencia, no un precio garantizado.'),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _refreshing ? null : () => _refreshRate(),
                    icon: _refreshing
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.sync_rounded),
                    label: Text(_refreshing ? 'Consultando…' : 'Actualizar desde elTOQUE'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _tokenController,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Token API de elTOQUE',
              helperText: 'Se guarda cifrado en el dispositivo y no se incluye en GitHub.',
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _saveToken,
            child: const Text('Guardar token'),
          ),
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse('https://tasas-token.eltoque.com/'),
              mode: LaunchMode.externalApplication,
            ),
            child: const Text('Solicitar token de API en elTOQUE'),
          ),
          const Divider(height: 30),
          const Text('Tasa manual de respaldo', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          TextField(
            controller: _manualRateController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'CUP por 1 USD',
              hintText: 'Ej. 980',
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _saveManualRate, child: const Text('Guardar tasa manual')),
          if (_message != null) ...[
            const SizedBox(height: 12),
            Text(_message!, style: const TextStyle(color: Color(0xFF173F35))),
          ],
          const SizedBox(height: 24),
          const Text(
            'La tasa se conserva para trabajar sin internet. PorciControl intenta actualizarla al abrir Ajustes y cada vez que vuelves a la aplicación con conexión. Cada operación debe conservar la moneda y la tasa usada en su fecha para no alterar balances históricos.',
            style: TextStyle(fontSize: 12, color: Colors.black54, height: 1.45),
          ),
        ],
      ),
    );
  }
}
