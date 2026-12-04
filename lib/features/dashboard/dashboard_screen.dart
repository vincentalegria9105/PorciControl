// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/database/app_database.dart';

class DashboardScreen extends StatefulWidget {
  static const Color forest = Color(0xFF173F35);
  const DashboardScreen({super.key, required this.onNavigate, required this.refreshToken});
  final ValueChanged<int> onNavigate;
  final int refreshToken;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<Map<String, Object?>> _metricsFuture;

  @override
  void initState() {
    super.initState();
    _metricsFuture = _loadMetrics();
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _refreshMetrics();
    }
  }

  void _refreshMetrics() {
    setState(() {
      _metricsFuture = _loadMetrics();
    });
  }

  Future<Map<String, Object?>> _loadMetrics() async {
    final db = await AppDatabase.instance.database;
    final animals = Sqflite.firstIntValue(await db.rawQuery("SELECT COUNT(*) FROM animals WHERE status = 'active'")) ?? 0;
    final lots = Sqflite.firstIntValue(await db.rawQuery("SELECT COUNT(*) FROM lots WHERE archived = 0")) ?? 0;
    final stock = await db.rawQuery("SELECT stock_sacks FROM feed_items");
    final stockSacks = stock.fold<double>(0, (sum, row) {
      final raw = row['stock_sacks'];
      final value = raw is num ? raw.toDouble() : double.tryParse(raw?.toString() ?? '') ?? 0;
      return sum + value;
    });
    final entries = await db.query('financial_transactions', columns: ['kind', 'amount_usd_snapshot']);
    double income = 0;
    double expenses = 0;
    for (final entry in entries) {
      final amount = double.tryParse(entry['amount_usd_snapshot'] as String? ?? '') ?? 0;
      if (entry['kind'] == 'income') income += amount;
      if (entry['kind'] == 'expense') expenses += amount;
    }
    final feedRows = await db.rawQuery("SELECT amount_usd_snapshot FROM feed_movements WHERE movement_type = 'consumption'");
    final lotRows = await db.rawQuery("SELECT amount_usd_snapshot FROM financial_transactions WHERE category = 'lot_expense' AND kind = 'expense'");
    final feedCost = feedRows.fold<double>(0, (s, r) => s + (double.tryParse(r['amount_usd_snapshot'] as String? ?? '') ?? 0));
    final lotCost = lotRows.fold<double>(0, (s, r) => s + (double.tryParse(r['amount_usd_snapshot'] as String? ?? '') ?? 0));
    final prefs = await SharedPreferences.getInstance();
    final currency = prefs.getString('display_currency') == 'cup' ? 'CUP' : 'USD';
    final rate = prefs.getDouble('eltoque_usd_cup');
    double display(double value) => currency == 'CUP' && rate != null ? value * rate : value;
    return {'animals': animals, 'lots': lots, 'stock': stockSacks, 'balance': income - expenses,
      'feed_cost': display(feedCost), 'lot_cost': display(lotCost), 'currency': currency, 'rate': rate};
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 76,
        title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('PorciControl', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: .2)),
          SizedBox(height: 2),
          Text('Tu granja, bajo control', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400, color: Color(0xFFDCE8E0))),
        ]),
        actions: [
          IconButton(onPressed: () => widget.onNavigate(4), tooltip: 'Ajustes', icon: const Icon(Icons.tune_rounded)),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
          children: [
            const Text('Resumen de la granja', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, color: forest)),
            const SizedBox(height: 5),
            Text('Todo lo importante de tu producción, en un solo lugar.', style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
            const SizedBox(height: 18),
            _heroCard(),
            const SizedBox(height: 18),
            const Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('Indicadores principales', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: forest)),
              Text('En vivo · local', style: TextStyle(fontSize: 11, color: Color(0xFF728078))),
            ]),
            const SizedBox(height: 10),
            FutureBuilder<Map<String, Object?>>(
              future: _metricsFuture,
              builder: (context, snapshot) {
                final metrics = snapshot.data ?? const <String, Object?>{};
                final animals = metrics['animals'] ?? 0;
                final lots = metrics['lots'] ?? 0;
                final stock = metrics['stock'] as double? ?? 0;
                final balance = metrics['balance'] as double? ?? 0;
                final currency = metrics['currency'] as String? ?? 'USD';
                final rate = metrics['rate'] as double?;
                final feedCost = metrics['feed_cost'] as double? ?? 0;
                final lotCost = metrics['lot_cost'] as double? ?? 0;
                final shownCurrency = currency == 'CUP' && rate == null ? 'USD' : currency;
                return Column(children: [
                  Row(children: [
                    Expanded(child: _MetricCard(title: 'Animales activos', value: '$animals', icon: Icons.pets_rounded, accent: const Color(0xFF28734D))),
                    const SizedBox(width: 10),
                    Expanded(child: _MetricCard(title: 'Lotes activos', value: '$lots', icon: Icons.grid_view_rounded, accent: const Color(0xFFB18135))),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: _MetricCard(title: 'Alimento en stock', value: '${stock.toStringAsFixed(2)} sacos', icon: Icons.grass_rounded, accent: const Color(0xFF477D9B))),
                    const SizedBox(width: 10),
                    Expanded(child: _MetricCard(title: 'Balance', value: '${(currency == 'CUP' && rate != null ? balance * rate : balance).toStringAsFixed(2)} $shownCurrency', icon: Icons.account_balance_wallet_rounded, accent: const Color(0xFF8A6AA8))),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: _MetricCard(title: 'Gasto de alimentos', value: '${feedCost.toStringAsFixed(2)} $shownCurrency', icon: Icons.grass_rounded, accent: const Color(0xFF477D9B))),
                    const SizedBox(width: 10),
                    Expanded(child: _MetricCard(title: 'Gastos de lotes', value: '${lotCost.toStringAsFixed(2)} $shownCurrency', icon: Icons.receipt_long_rounded, accent: const Color(0xFFB18135))),
                  ]),
                  const SizedBox(height: 10),
                  _MetricCard(title: 'USD según elTOQUE', value: rate == null ? 'Sin tasa guardada' : '1 USD = ${rate.toStringAsFixed(2)} CUP', icon: Icons.currency_exchange_rounded, accent: const Color(0xFF8A6AA8)),
                ]);
              },
            ),
            const SizedBox(height: 23),
            const Text('Accesos rápidos', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: forest)),
            const SizedBox(height: 10),
            _QuickAction(icon: Icons.pets_rounded, title: 'Lotes y animales', subtitle: 'Crea lotes y controla tus cerdos', onTap: () => widget.onNavigate(1)),
            _QuickAction(icon: Icons.grass_rounded, title: 'Alimentación e inventario', subtitle: 'Existencias, compras y consumo real', onTap: () => widget.onNavigate(2)),
            _QuickAction(icon: Icons.account_balance_wallet_rounded, title: 'Finanzas', subtitle: 'Registra ingresos y gastos', onTap: () => widget.onNavigate(3)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(color: const Color(0xFFE8EFE9), borderRadius: BorderRadius.circular(17)),
              child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.cloud_off_rounded, color: forest, size: 21),
                SizedBox(width: 11),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Tus datos se guardan en el dispositivo', style: TextStyle(fontWeight: FontWeight.w800, color: forest, fontSize: 13)),
                  SizedBox(height: 4),
                  Text('PorciControl está preparada para trabajar sin conexión. La sincronización en la nube se activará cuando configuremos el servicio.', style: TextStyle(color: Color(0xFF53675C), fontSize: 11, height: 1.4)),
                ])),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heroCard() => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(23),
      gradient: const LinearGradient(colors: [Color(0xFF173F35), Color(0xFF2C6751)], begin: Alignment.topLeft, end: Alignment.bottomRight),
      boxShadow: [BoxShadow(color: forest.withValues(alpha: .16), blurRadius: 18, offset: const Offset(0, 8))],
    ),
    child: Stack(children: [
      Positioned(right: -10, bottom: -25, child: Icon(Icons.agriculture_rounded, size: 118, color: Colors.white.withValues(alpha: .08))),
      const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.stars_rounded, color: Color(0xFFE3BD70), size: 18),
          SizedBox(width: 6),
          Text('GESTIÓN INTELIGENTE', style: TextStyle(color: Color(0xFFE3BD70), fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.3)),
        ]),
        SizedBox(height: 14),
        Text('Una granja más\norganizada y rentable.', style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w900, height: 1.15)),
        SizedBox(height: 8),
        Text('Controla cada lote, cada kilo y cada movimiento.', style: TextStyle(color: Color(0xFFDCE8E0), fontSize: 12)),
      ]),
    ]),
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.title, required this.value, required this.icon, required this.accent});
  final String title;
  final String value;
  final IconData icon;
  final Color accent;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFE8E9E3))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(width: 34, height: 34, decoration: BoxDecoration(color: accent.withValues(alpha: .11), borderRadius: BorderRadius.circular(11)), child: Icon(icon, color: accent, size: 19)),
      const SizedBox(height: 13),
      Text(value, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: DashboardScreen.forest)),
      const SizedBox(height: 3),
      Text(title, style: const TextStyle(fontSize: 11, color: Color(0xFF728078))),
    ]),
  );
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      leading: CircleAvatar(backgroundColor: const Color(0xFFE8EFE9), foregroundColor: DashboardScreen.forest, child: Icon(icon)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 11)),
      trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: Color(0xFF78847D)),
    ),
  );
}
