// ignore_for_file: deprecated_member_use, use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/database/app_database.dart';

class FinanceScreen extends StatefulWidget {
  const FinanceScreen({super.key});
  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  Future<Map<String, Object?>> _loadReport() async {
    final prefs = await SharedPreferences.getInstance();
    final currency = prefs.getString('display_currency') == 'cup' ? 'CUP' : 'USD';
    final rate = prefs.getDouble('eltoque_usd_cup');
    final db = await AppDatabase.instance.database;
    final food = await db.rawQuery('''
      SELECT d.delivered_at AS date, f.name AS item, l.name AS lot,
        d.quantity_sacks AS quantity, m.total_cost AS amount, m.currency AS currency,
        m.amount_usd_snapshot AS usd
      FROM feeding_deliveries d
      JOIN feed_movements m ON m.id = d.inventory_movement_id
      JOIN feed_items f ON f.id = d.feed_item_id
      JOIN lots l ON l.id = d.lot_id
      ORDER BY d.delivered_at DESC
    ''');
    final feedPurchases = await db.rawQuery('''
      SELECT m.occurred_at AS date, f.name AS item, '—' AS lot,
        m.quantity_sacks AS quantity, m.total_cost AS amount, m.currency AS currency,
        m.amount_usd_snapshot AS usd
      FROM feed_movements m JOIN feed_items f ON f.id = m.feed_item_id
      WHERE m.movement_type IN ('purchase', 'opening_balance')
      ORDER BY m.occurred_at DESC
    ''');
    final sales = await db.rawQuery('''
      SELECT t.occurred_at AS date, t.description AS item, l.name AS lot,
        '—' AS quantity, t.amount AS amount, t.currency AS currency,
        t.amount_usd_snapshot AS usd
      FROM financial_transactions t LEFT JOIN lots l ON l.id = t.lot_id
      WHERE t.kind = 'income' AND t.category = 'pig_sale'
      ORDER BY t.occurred_at DESC
    ''');
    final lotExpenses = await db.rawQuery('''
      SELECT t.occurred_at AS date, t.description AS item, l.name AS lot,
        '—' AS quantity, t.amount AS amount, t.currency AS currency,
        t.amount_usd_snapshot AS usd
      FROM financial_transactions t
      LEFT JOIN lots l ON l.id = t.lot_id
      WHERE t.kind = 'expense' AND t.category = 'lot_expense'
      ORDER BY t.occurred_at DESC
    ''');
    final rows = <Map<String, Object?>>[
      ...feedPurchases.map((r) => {...r, 'type': 'Compra de alimento'}),
      ...food.map((r) => {...r, 'type': 'Consumo de alimento'}),
      ...lotExpenses.map((r) => {...r, 'type': 'Gasto del lote'}),
      ...sales.map((r) => {...r, 'type': 'Venta de cerdos'}),
    ]..sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    double sumUsd(List<Map<String, Object?>> source) => source.fold<double>(0, (s, r) {
      final usd = double.tryParse(r['usd'] as String? ?? '');
      if (usd != null) return s + usd;
      final amount = double.tryParse(r['amount'] as String? ?? '') ?? 0;
      final curr = r['currency'] as String? ?? 'USD';
      return s + (curr == 'USD' ? amount : rate == null ? 0 : amount / rate);
    });
    // Inventory purchases and lot consumption are shown separately; only consumption
    // contributes to the feed-cost summary to avoid counting the same feed twice.
    final foodUsd = sumUsd(food);
    final lotUsd = sumUsd(lotExpenses);
    double shown(double usd) => currency == 'CUP' && rate != null ? usd * rate : usd;
    final salesUsd = sumUsd(sales);
    return {'rows': rows, 'currency': currency, 'rate': rate, 'food': shown(foodUsd), 'lots': shown(lotUsd), 'sales': shown(salesUsd)};
  }

  Future<void> _addLotExpense() async {
    final db = await AppDatabase.instance.database;
    final lots = await db.query('lots', where: 'archived = 0', orderBy: 'name');
    if (!mounted) return;
    if (lots.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Primero crea un lote en Granja.')));
      return;
    }
    final description = TextEditingController();
    final amount = TextEditingController();
    final prefs = await SharedPreferences.getInstance();
    final currency = prefs.getString('display_currency') == 'cup' ? 'CUP' : 'USD';
    int lotId = lots.first['id'] as int;
    final key = GlobalKey<FormState>();
    final saved = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialog) => AlertDialog(
        title: const Text('Registrar gasto del lote'),
        content: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<int>(
            value: lotId,
            decoration: const InputDecoration(labelText: 'Lote'),
            items: lots.map((l) => DropdownMenuItem(value: l['id'] as int, child: Text(l['name'] as String))).toList(),
            onChanged: (v) => setDialog(() => lotId = v ?? lotId),
          ),
          const SizedBox(height: 10),
          TextFormField(controller: description, decoration: const InputDecoration(labelText: 'Concepto del gasto'), validator: (v) => v == null || v.trim().isEmpty ? 'Escribe el concepto' : null),
          const SizedBox(height: 10),
          TextFormField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Importe ($currency)'), validator: (v) {
            final n = double.tryParse((v ?? '').replaceAll(',', '.'));
            return n == null || n <= 0 ? 'Introduce un importe válido' : null;
          }),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Guardar')),
        ],
      ),
    ));
    if (saved == true) {
      final value = double.parse(amount.text.replaceAll(',', '.'));
      final rate = prefs.getDouble('eltoque_usd_cup');
      final now = DateTime.now().toIso8601String();
      await db.insert('financial_transactions', {
        'kind': 'expense', 'category': 'lot_expense',
        'description': description.text.trim(), 'amount': value.toStringAsFixed(2),
        'currency': currency, 'usd_cup_rate_snapshot': rate?.toStringAsFixed(4),
        'amount_usd_snapshot': currency == 'USD' ? value.toStringAsFixed(2) : rate == null ? null : (value / rate).toStringAsFixed(2),
        'lot_id': lotId, 'occurred_at': now, 'created_at': now,
      });
      if (mounted) setState(() {});
    }
    description.dispose();
    amount.dispose();
  }

  String _rowAmount(Map<String, Object?> row, String currency, double? rate) {
    final usd = double.tryParse(row['usd'] as String? ?? '');
    if (usd != null) return '${(currency == 'CUP' && rate != null ? usd * rate : usd).toStringAsFixed(2)} $currency';
    final amount = double.tryParse(row['amount'] as String? ?? '0') ?? 0;
    final from = row['currency'] as String? ?? 'USD';
    if (rate != null && from != currency) {
      final converted = from == 'USD' ? amount * rate : amount / rate;
      return '${converted.toStringAsFixed(2)} $currency';
    }
    return '${amount.toStringAsFixed(2)} $from';
  }

  String _date(Object? value) {
    final parsed = DateTime.tryParse(value as String? ?? '');
    if (parsed == null) return '—';
    final date = '${parsed.day.toString().padLeft(2, '0')}/${parsed.month.toString().padLeft(2, '0')}/${parsed.year}';
    final time = '${parsed.hour.toString().padLeft(2, '0')}:${parsed.minute.toString().padLeft(2, '0')}';
    return '$date $time';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Finanzas')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addLotExpense,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Gasto del lote'),
      ),
      body: FutureBuilder<Map<String, Object?>>(
        future: _loadReport(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return Center(child: Text('No se pudo cargar el informe: ${snapshot.error}'));
          final report = snapshot.data ?? {};
          final rows = (report['rows'] as List<Map<String, Object?>>?) ?? [];
          final currency = report['currency'] as String? ?? 'USD';
          final food = report['food'] as double? ?? 0;
          final lot = report['lots'] as double? ?? 0;
          final salesTotal = report['sales'] as double? ?? 0;
          final maxValue = (food > lot ? food : lot) > 0 ? (food > lot ? food : lot) : 1.0;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
            const Text('Resumen de gastos', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _ExpenseBar(label: 'Alimentos', amount: food, max: maxValue, currency: currency),
              const SizedBox(height: 18),
              _ExpenseBar(label: 'Gastos de lotes', amount: lot, max: maxValue, currency: currency),
              const SizedBox(height: 18),
              _ExpenseBar(label: 'Ventas de cerdos', amount: salesTotal, max: salesTotal > maxValue ? salesTotal : maxValue, currency: currency),
              const Divider(height: 26),
              Text('Total: ${(food + lot).toStringAsFixed(2)} $currency', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            ]))),
            const SizedBox(height: 20),
            const Text('Historial de movimientos', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            if (rows.isEmpty)
              const Card(child: Padding(padding: EdgeInsets.all(24), child: Text('Todavía no hay compras, consumos, gastos ni ventas registrados.', textAlign: TextAlign.center)))
            else
              Card(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: DataTable(
                columns: const [
                  DataColumn(label: Text('Fecha')),
                  DataColumn(label: Text('Tipo')),
                  DataColumn(label: Text('Detalle')),
                  DataColumn(label: Text('Lote')),
                  DataColumn(label: Text('Importe')),
                ],
                rows: rows.map((r) => DataRow(cells: [
                  DataCell(Text(_date(r['date']))),
                  DataCell(Text(r['type'] as String)),
                  DataCell(Text(r['item'] as String? ?? '—')),
                  DataCell(Text(r['lot'] as String? ?? '—')),
                  DataCell(Text(_rowAmount(r, currency, report['rate'] as double?))),
                ])).toList(),
              ))),
            const SizedBox(height: 8),
            Text('El historial registra compras y consumos de alimentos, gastos de lotes y ventas de cerdos con fecha y hora. Cada operación conserva la tasa de cambio del momento.', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
          ]);
        },
      ),
    );
  }
}

class _ExpenseBar extends StatelessWidget {
  const _ExpenseBar({required this.label, required this.amount, required this.max, required this.currency});
  final String label;
  final double amount;
  final double max;
  final String currency;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      Text('${amount.toStringAsFixed(2)} $currency', style: const TextStyle(fontWeight: FontWeight.w800)),
    ]),
    const SizedBox(height: 7),
    ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: (amount / max).clamp(0.0, 1.0), minHeight: 12)),
  ]);
}
