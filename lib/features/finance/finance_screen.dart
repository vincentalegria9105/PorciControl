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
    final currency = prefs.getString('display_currency') == 'cup' ? 'CUP' : 'USD';
    final currentRate = _number(prefs.getDouble('eltoque_usd_cup'));
    final db = await AppDatabase.instance.database;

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

    // Mantiene los importes en la moneda elegida. Si una operación está en
    // otra moneda, solo la convierte cuando existe una tasa válida.
    double? inDisplayCurrency(Object? amount, Object? sourceCurrency, Object? usdSnapshot, Object? rateSnapshot) {
      final value = _number(amount);
      if (value == null) return null;
      final from = (sourceCurrency?.toString() ?? 'USD').toUpperCase();
      if (from == currency) return value;
      final savedUsd = _number(usdSnapshot);
      final rate = _number(rateSnapshot) ?? currentRate;
      if (currency == 'USD' && from == 'CUP') {
        if (savedUsd != null) return savedUsd;
        return rate == null || rate <= 0 ? null : value / rate;
      }
      if (currency == 'CUP' && from == 'USD') {
        return rate == null || rate <= 0 ? null : value * rate;
      }
      return null;
    }

    final rows = <Map<String, Object?>>[];
    double income = 0;
    double lotExpense = 0;
    double otherExpense = 0;
    double feedPurchases = 0;
    double millingExpenses = 0;

    for (final tx in transactions) {
      final kind = tx['kind']?.toString() ?? '';
      final category = tx['category']?.toString() ?? '';
      final shown = inDisplayCurrency(tx['amount'], tx['currency'], tx['amount_usd_snapshot'], tx['usd_cup_rate_snapshot']);
      final isIncome = kind == 'income';
      final counted = isIncome || kind == 'expense';
      if (isIncome && shown != null) income += shown;
      if (kind == 'expense' && shown != null) {
        if (category == 'lot_expense') { lotExpense += shown; }
        else if (category == 'feed_milling') { millingExpenses += shown; }
        else { otherExpense += shown; }
      }
      rows.add({
        'date': tx['occurred_at']?.toString() ?? '',
        'type': isIncome ? 'Venta de cerdos' : (category == 'lot_expense' ? 'Gasto del lote' : (category == 'feed_milling' ? 'Pago de molienda' : 'Otro gasto')),
        'detail': tx['description']?.toString() ?? 'Movimiento',
        'amount': _number(tx['amount']) ?? 0,
        'currency': tx['currency']?.toString() ?? 'USD',
        'shown': shown,
        'counted': counted,
        'series': isIncome ? 'income' : (category == 'feed_milling' ? 'feed' : 'other'),
      });
    }

    for (final movement in movements) {
      final type = movement['movement_type']?.toString() ?? '';
      final amount = _number(movement['total_cost']) ?? 0;
      final shown = inDisplayCurrency(amount, movement['currency'], movement['amount_usd_snapshot'], movement['usd_cup_rate_snapshot']);
      final consumed = type == 'consumption';
      final purchased = type == 'purchase' || type == 'opening_balance';
      if (purchased && shown != null) feedPurchases += shown;
      rows.add({
        'date': movement['occurred_at']?.toString() ?? '',
        'type': consumed ? 'Consumo de alimento' : (type == 'purchase' ? 'Compra de alimento' : 'Inventario inicial'),
        'detail': movement['feed_name']?.toString() ?? 'Alimento',
        'amount': amount,
        'currency': movement['currency']?.toString() ?? 'USD',
        'shown': shown,
        'counted': purchased,
        'series': purchased ? 'feed' : 'consumption',
      });
    }

    rows.sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    final monthly = <Map<String, Object?>>[];
    final now = DateTime.now();
    for (var offset = 5; offset >= 0; offset--) {
      final month = DateTime(now.year, now.month - offset);
      double monthIncome = 0;
      double monthFeed = 0;
      double monthOther = 0;
      for (final row in rows) {
        final parsed = DateTime.tryParse(row['date'] as String);
        if (parsed == null || parsed.year != month.year || parsed.month != month.month || row['counted'] != true) continue;
        final shown = row['shown'] as double?;
        if (shown == null) continue;
        if (row['series'] == 'income') {
          monthIncome += shown;
        } else if (row['series'] == 'feed') {
          monthFeed += shown;
        } else if (row['series'] == 'other') {
          monthOther += shown;
        }
      }
      monthly.add({
        'label': const ['Ene','Feb','Mar','Abr','May','Jun','Jul','Ago','Sep','Oct','Nov','Dic'][month.month - 1],
        'income': monthIncome,
        'feed': monthFeed,
        'other': monthOther,
      });
    }

    return {
      'currency': currency,
      'rate': currentRate,
      'income': income,
      'feed': feedPurchases + millingExpenses,
      'feedPurchases': feedPurchases,
      'milling': millingExpenses,
      'lot': lotExpense,
      'other': otherExpense,
      'net': income - feedPurchases - millingExpenses - lotExpense - otherExpense,
      'rows': rows,
      'monthly': monthly,
      'hasUnconverted': rows.any((r) => r['shown'] == null),
    };
  }

  String _amount(Map<String, Object?> row, String currency, double? rate) {
    final shown = row['shown'] as double?;
    if (shown != null) return '${shown.toStringAsFixed(2)} $currency';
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
        final other = data['other'] as double;
        final net = data['net'] as double;
        final expenses = feed + lot + other;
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
              const Text('Desglose de gastos', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _SummaryTile(title: 'Alimentos y molienda', value: feed, currency: currency, icon: Icons.grass_rounded, color: const Color(0xFF4D9BCB))),
                const SizedBox(width: 10),
                Expanded(child: _SummaryTile(title: 'Gastos totales', value: expenses, currency: currency, icon: Icons.receipt_long_rounded, color: _gold)),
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
                    SizedBox(width: 14),
                    _LegendDot(color: Color(0xFF4D9BCB), label: 'Alimentos'),
                    SizedBox(width: 14),
                    _LegendDot(color: _gold, label: 'Otros gastos'),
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
              Text('El gasto de alimentos incluye el inventario inicial, las compras y la molienda. Las entregas y consumos aparecen en el historial, pero no se suman otra vez para evitar duplicar el costo.', style: TextStyle(fontSize: 11, color: Colors.grey.shade600, height: 1.4)),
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
    final feed = months.map((m) => m['feed'] as double).toList();
    final other = months.map((m) => m['other'] as double).toList();
    final maxValue = [...income, ...feed, ...other].fold<double>(1, (a, b) => a > b ? a : b);
    final grid = Paint()..color = Colors.white.withValues(alpha: .10)..strokeWidth = 1;
    final incomePaint = Paint()..color = _green;
    final feedPaint = Paint()..color = const Color(0xFF4D9BCB);
    final otherPaint = Paint()..color = _gold;
    const top = 8.0;
    const bottom = 25.0;
    final chartHeight = size.height - top - bottom;
    for (var i = 0; i < 4; i++) {
      final y = top + chartHeight * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final slot = size.width / months.length;
    final barWidth = (slot * .19).clamp(4.0, 11.0);
    final textPainter = TextPainter(textDirection: TextDirection.ltr);
    for (var i = 0; i < months.length; i++) {
      final x = slot * i + slot / 2;
      final ih = chartHeight * income[i] / maxValue;
      final fh = chartHeight * feed[i] / maxValue;
      final oh = chartHeight * other[i] / maxValue;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - barWidth - 4, top + chartHeight - ih, barWidth, ih), const Radius.circular(4)), incomePaint);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - barWidth / 2, top + chartHeight - fh, barWidth, fh), const Radius.circular(4)), feedPaint);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x + barWidth + 2, top + chartHeight - oh, barWidth, oh), const Radius.circular(4)), otherPaint);
      textPainter.text = TextSpan(text: months[i]['label'] as String, style: const TextStyle(color: Colors.white70, fontSize: 10));
      textPainter.layout();
      textPainter.paint(canvas, Offset(x - textPainter.width / 2, size.height - 17));
    }
  }
  @override
  bool shouldRepaint(covariant _FinanceChartPainter oldDelegate) => oldDelegate.months != months;
}
