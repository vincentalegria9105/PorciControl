// ignore_for_file: deprecated_member_use, use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/database/app_database.dart';

const _gold = Color(0xFFD6A84F);
const _green = Color(0xFF2E8B62);
const _panel = Color(0xFF151515);

class FinanceScreen extends StatefulWidget {
  const FinanceScreen({super.key});
  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  late Future<Map<String, Object?>> _reportFuture;

  @override
  void initState() {
    super.initState();
    _reportFuture = _loadReport();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
  }

  void _reload() => setState(() => _reportFuture = _loadReport());

  double? _number(Object? value) => double.tryParse(value?.toString() ?? '');

  Future<Map<String, Object?>> _loadReport() async {
    final prefs = await SharedPreferences.getInstance();
    final requestedCurrency = prefs.getString('display_currency') == 'cup' ? 'CUP' : 'USD';
    final currentRate = prefs.getDouble('eltoque_usd_cup');
    // Never label unconverted USD values as CUP when no exchange rate is cached.
    final currency = requestedCurrency == 'CUP' && (currentRate == null || currentRate <= 0) ? 'USD' : requestedCurrency;
    final db = await AppDatabase.instance.database;

    // One source per real operation: financial_transactions for sales/lot expenses,
    // feed_movements for actual feed consumption. Purchases remain in history but
    // are not counted as an expense until the feed is consumed.
    final transactions = await db.query(
      'financial_transactions',
      where: 'reversed_by IS NULL',
      orderBy: 'occurred_at DESC',
    );
    final movements = await db.rawQuery("""
      SELECT m.*, f.name AS feed_name
      FROM feed_movements m
      LEFT JOIN feed_items f ON f.id = m.feed_item_id
      WHERE m.movement_type IN ('purchase', 'opening_balance', 'consumption')
      ORDER BY m.occurred_at DESC
    """);

    double? usdValue(Object? snapshot, Object? amount, Object? sourceCurrency, Object? snapshotRate) {
      final saved = _number(snapshot);
      if (saved != null) return saved;
      final value = _number(amount) ?? 0;
      final from = (sourceCurrency?.toString() ?? 'USD').toUpperCase();
      if (from == 'USD') return value;
      final rate = _number(snapshotRate) ?? currentRate;
      return rate == null || rate <= 0 ? null : value / rate;
    }

    double display(double usd) => currency == 'CUP' && currentRate != null
        ? usd * currentRate
        : usd;

    final rows = <Map<String, Object?>>[];
    double incomeUsd = 0;
    double lotExpenseUsd = 0;
    double feedConsumedUsd = 0;

    for (final tx in transactions) {
      final kind = tx['kind']?.toString() ?? '';
      final category = tx['category']?.toString() ?? '';
      final usd = usdValue(tx['amount_usd_snapshot'], tx['amount'], tx['currency'], tx['usd_cup_rate_snapshot']);
      final date = tx['occurred_at']?.toString() ?? '';
      final isIncome = kind == 'income';
      if (isIncome && usd != null) incomeUsd += usd;
      if (kind == 'expense' && category == 'lot_expense' && usd != null) lotExpenseUsd += usd;
      rows.add({
        'date': date,
        'type': isIncome ? 'Venta de cerdos' : (category == 'lot_expense' ? 'Gasto del lote' : 'Otro gasto'),
        'detail': tx['description']?.toString() ?? 'Movimiento',
        'amount': _number(tx['amount']) ?? 0,
        'currency': tx['currency']?.toString() ?? 'USD',
        'usd': usd,
        'rate': _number(tx['usd_cup_rate_snapshot']),
        'counted': isIncome || (kind == 'expense' && category == 'lot_expense'),
      });
    }

    for (final movement in movements) {
      final type = movement['movement_type']?.toString() ?? '';
      final amount = _number(movement['total_cost']) ?? 0;
      final usd = usdValue(movement['amount_usd_snapshot'], amount, movement['currency'], movement['usd_cup_rate_snapshot']);
      final consumed = type == 'consumption';
      if (consumed && usd != null) feedConsumedUsd += usd;
      rows.add({
        'date': movement['occurred_at']?.toString() ?? '',
        'type': consumed ? 'Consumo de alimento' : 'Compra de alimento',
        'detail': movement['feed_name']?.toString() ?? 'Alimento',
        'amount': amount,
        'currency': movement['currency']?.toString() ?? 'USD',
        'usd': usd,
        'rate': _number(movement['usd_cup_rate_snapshot']),
        'counted': consumed,
      });
    }

    rows.sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    final monthly = <Map<String, Object?>>[];
    final now = DateTime.now();
    for (var offset = 5; offset >= 0; offset--) {
      final month = DateTime(now.year, now.month - offset);
      double income = 0;
      double expense = 0;
      for (final row in rows) {
        final parsed = DateTime.tryParse(row['date'] as String);
        if (parsed == null || parsed.year != month.year || parsed.month != month.month || row['counted'] != true) continue;
        final usd = row['usd'] as double?;
        if (usd == null) continue;
        if (row['type'] == 'Venta de cerdos') {
          income += usd;
        } else {
          expense += usd;
        }
      }
      monthly.add({
        'label': const ['Ene','Feb','Mar','Abr','May','Jun','Jul','Ago','Sep','Oct','Nov','Dic'][month.month - 1],
        'income': display(income),
        'expense': display(expense),
      });
    }

    return {
      'currency': currency,
      'rate': currentRate,
      'income': display(incomeUsd),
      'feed': display(feedConsumedUsd),
      'lot': display(lotExpenseUsd),
      'net': display(incomeUsd - feedConsumedUsd - lotExpenseUsd),
      'rows': rows,
      'monthly': monthly,
      'hasUnconverted': rows.any((r) => r['usd'] == null),
    };
  }

  String _amount(Map<String, Object?> row, String currency, double? rate) {
    final usd = row['usd'] as double?;
    if (usd != null) {
      final shown = currency == 'CUP' && rate != null ? usd * rate : usd;
      return '${shown.toStringAsFixed(2)} $currency';
    }
    return '${(row['amount'] as double).toStringAsFixed(2)} ${row['currency']}';
  }

  String _date(String value) {
    final date = DateTime.tryParse(value);
    if (date == null) return '—';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} · ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Finanzas'),
      actions: [IconButton(onPressed: _reload, tooltip: 'Actualizar cálculos', icon: const Icon(Icons.refresh_rounded))],
    ),
    body: FutureBuilder<Map<String, Object?>>(
      future: _reportFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.error_outline_rounded, size: 42, color: Colors.orange),
              const SizedBox(height: 12),
              const Text('No se pudo calcular el resumen financiero', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text('${snapshot.error}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: _reload, icon: const Icon(Icons.refresh), label: const Text('Reintentar')),
            ]),
          ));
        }
        final data = snapshot.data!;
        final currency = data['currency'] as String;
        final rate = data['rate'] as double?;
        final rows = data['rows'] as List<Map<String, Object?>>;
        final monthly = data['monthly'] as List<Map<String, Object?>>;
        final income = data['income'] as double;
        final feed = data['feed'] as double;
        final lot = data['lot'] as double;
        final net = data['net'] as double;
        final expenses = feed + lot;
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(colors: [Color(0xFF173F35), Color(0xFF0B211B)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  boxShadow: [BoxShadow(color: _green.withValues(alpha: .18), blurRadius: 22, offset: const Offset(0, 9))],
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Row(children: [Icon(Icons.insights_rounded, color: _gold), SizedBox(width: 8), Text('BALANCE GENERAL', style: TextStyle(color: _gold, fontWeight: FontWeight.w900, letterSpacing: 1.2, fontSize: 11))]),
                  const SizedBox(height: 12),
                  Text('${net.toStringAsFixed(2)} $currency', style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  const Text('Ganancia neta estimada · calculada desde tus registros', style: TextStyle(color: Color(0xFFD5E2DA), fontSize: 11)),
                  const SizedBox(height: 18),
                  Row(children: [
                    Expanded(child: _HeroValue(label: 'Ingresos', value: income, currency: currency, color: const Color(0xFF9BE0B7))),
                    const SizedBox(width: 12),
                    Expanded(child: _HeroValue(label: 'Gastos', value: expenses, currency: currency, color: const Color(0xFFFFC18A))),
                  ]),
                ]),
              ),
              const SizedBox(height: 18),
              const Text('Indicadores principales', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _SummaryTile(title: 'Alimento consumido', value: feed, currency: currency, icon: Icons.grass_rounded, color: _green)),
                const SizedBox(width: 10),
                Expanded(child: _SummaryTile(title: 'Gastos de lotes', value: lot, currency: currency, icon: Icons.receipt_long_rounded, color: _gold)),
              ]),
              const SizedBox(height: 18),
              const Text('Rendimiento · últimos 6 meses', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
                decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFF292929))),
                child: Column(children: [
                  SizedBox(height: 170, child: _FinanceChart(months: monthly)),
                  const SizedBox(height: 10),
                  const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    _LegendDot(color: _green, label: 'Ingresos'),
                    SizedBox(width: 22),
                    _LegendDot(color: _gold, label: 'Gastos'),
                  ]),
                ]),
              ),
              if (data['hasUnconverted'] == true) ...[
                const SizedBox(height: 10),
                const Text('Algunos movimientos antiguos no tienen tasa de cambio guardada; se muestran en su moneda original.', style: TextStyle(fontSize: 11, color: Colors.orange)),
              ],
              const SizedBox(height: 20),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('Historial de movimientos', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                Text('${rows.length} registros', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
              ]),
              const SizedBox(height: 8),
              if (rows.isEmpty)
                const Card(child: Padding(padding: EdgeInsets.all(24), child: Column(children: [
                  Icon(Icons.receipt_long_rounded, size: 38, color: _gold),
                  SizedBox(height: 8),
                  Text('Aún no hay movimientos', style: TextStyle(fontWeight: FontWeight.w800)),
                  SizedBox(height: 4),
                  Text('Cuando registres lotes, compras, consumos o ventas, el informe se actualizará automáticamente.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
                ])))
              else
                ...rows.map((row) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: row['type'] == 'Venta de cerdos' ? _green.withValues(alpha: .15) : _gold.withValues(alpha: .15),
                      child: Icon(row['type'] == 'Venta de cerdos' ? Icons.trending_up_rounded : Icons.receipt_long_rounded, color: row['type'] == 'Venta de cerdos' ? _green : _gold),
                    ),
                    title: Text(row['type'] as String, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    subtitle: Text('${row['detail']} · ${_date(row['date'] as String)}', style: const TextStyle(fontSize: 11)),
                    trailing: Text(_amount(row, currency, rate), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                  ),
                )),
              const SizedBox(height: 8),
              Text('Las compras de alimento aparecen en el historial, pero el costo se incorpora a los gastos cuando se registra el consumo real. Así se evita contar dos veces el mismo alimento.', style: TextStyle(fontSize: 11, color: Colors.grey.shade600, height: 1.4)),
            ],
          ),
        );
      },
    ),
  );
}

class _HeroValue extends StatelessWidget {
  const _HeroValue({required this.label, required this.value, required this.currency, required this.color});
  final String label;
  final double value;
  final String currency;
  final Color color;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: const TextStyle(color: Color(0xFFD5E2DA), fontSize: 11)),
    const SizedBox(height: 3),
    Text('${value.toStringAsFixed(2)} $currency', style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 16)),
  ]);
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({required this.title, required this.value, required this.currency, required this.icon, required this.color});
  final String title;
  final double value;
  final String currency;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(18), border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .25))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: color, size: 22),
      const SizedBox(height: 9),
      Text('${value.toStringAsFixed(2)} $currency', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
      const SizedBox(height: 3),
      Text(title, style: const TextStyle(fontSize: 11, color: Colors.grey)),
    ]),
  );
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(children: [
    Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
    const SizedBox(width: 6),
    Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
  ]);
}

class _FinanceChart extends StatelessWidget {
  const _FinanceChart({required this.months});
  final List<Map<String, Object?>> months;
  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _FinanceChartPainter(months),
    child: const SizedBox.expand(),
  );
}

class _FinanceChartPainter extends CustomPainter {
  _FinanceChartPainter(this.months);
  final List<Map<String, Object?>> months;
  @override
  void paint(Canvas canvas, Size size) {
    if (months.isEmpty) return;
    final income = months.map((m) => m['income'] as double).toList();
    final expense = months.map((m) => m['expense'] as double).toList();
    final maxValue = [...income, ...expense].fold<double>(1, (a, b) => a > b ? a : b);
    final grid = Paint()..color = Colors.white.withValues(alpha: .10)..strokeWidth = 1;
    final incomePaint = Paint()..color = _green;
    final expensePaint = Paint()..color = _gold;
    const top = 8.0;
    const bottom = 25.0;
    final chartHeight = size.height - top - bottom;
    for (var i = 0; i < 4; i++) {
      final y = top + chartHeight * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final slot = size.width / months.length;
    final barWidth = (slot * .25).clamp(5.0, 15.0);
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    for (var i = 0; i < months.length; i++) {
      final x = slot * i + slot / 2;
      final ih = chartHeight * income[i] / maxValue;
      final eh = chartHeight * expense[i] / maxValue;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - barWidth - 2, top + chartHeight - ih, barWidth, ih), const Radius.circular(4)), incomePaint);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x + 2, top + chartHeight - eh, barWidth, eh), const Radius.circular(4)), expensePaint);
      textPainter.text = TextSpan(text: months[i]['label'] as String, style: const TextStyle(color: Colors.white70, fontSize: 10));
      textPainter.layout();
      textPainter.paint(canvas, Offset(x - textPainter.width / 2, size.height - 17));
    }
  }
  @override
  bool shouldRepaint(covariant _FinanceChartPainter oldDelegate) => oldDelegate.months != months;
}
