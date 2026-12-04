// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/database/app_database.dart';

class FinanceScreen extends StatefulWidget {
  const FinanceScreen({super.key});

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  String _currency = 'USD';

  Future<List<Map<String, Object?>>> _loadEntries() async {
    final prefs = await SharedPreferences.getInstance();
    _currency = prefs.getString('display_currency') == 'cup' ? 'CUP' : 'USD';
    final db = await AppDatabase.instance.database;
    return db.query('financial_transactions', orderBy: 'occurred_at DESC', limit: 100);
  }

  Future<void> _addEntry() async {
    String kind = 'expense';
    String currency = _currency;
    final amount = TextEditingController();
    final description = TextEditingController();
    final key = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
        title: const Text('Registrar movimiento'),
        content: Form(
          key: key,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'expense', label: Text('Gasto')),
                ButtonSegment(value: 'income', label: Text('Ingreso')),
              ],
              selected: {kind},
              onSelectionChanged: (v) => setDialog(() => kind = v.first),
            ),
            const SizedBox(height: 12),
            TextFormField(controller: description, decoration: const InputDecoration(labelText: 'Descripción'), validator: (v) => v == null || v.trim().isEmpty ? 'Campo obligatorio' : null),
            const SizedBox(height: 10),
            TextFormField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Importe'), validator: (v) {
              final n = double.tryParse((v ?? '').replaceAll(',', '.'));
              return n == null || n <= 0 ? 'Introduce un importe mayor que cero' : null;
            }),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: currency,
              decoration: const InputDecoration(labelText: 'Moneda'),
              items: const [DropdownMenuItem(value: 'USD', child: Text('USD')), DropdownMenuItem(value: 'CUP', child: Text('CUP'))],
              onChanged: (v) => setDialog(() => currency = v ?? 'USD'),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Guardar')),
        ],
      )),
    );
    if (saved == true) {
      final prefs = await SharedPreferences.getInstance();
      final rate = prefs.getDouble('eltoque_usd_cup');
      final value = double.parse(amount.text.replaceAll(',', '.'));
      final now = DateTime.now().toIso8601String();
      final db = await AppDatabase.instance.database;
      await db.transaction((txn) async {
        final id = await txn.insert('financial_transactions', {
          'kind': kind,
          'category': kind == 'expense' ? 'general_expense' : 'other_income',
          'description': description.text.trim(),
          'amount': value.toStringAsFixed(2),
          'currency': currency,
          'usd_cup_rate_snapshot': rate?.toStringAsFixed(4),
          'amount_usd_snapshot': currency == 'USD' ? value.toStringAsFixed(2) : rate == null ? null : (value / rate).toStringAsFixed(2),
          'occurred_at': now,
          'created_at': now,
        });
        await txn.insert('audit_log', {
          'entity_type': 'financial_transaction',
          'entity_id': id.toString(),
          'action': 'created',
          'after_json': '{"kind":"$kind","amount":"${value.toStringAsFixed(2)}","currency":"$currency"}',
          'occurred_at': now,
        });
      });
      if (mounted) setState(() {});
    }
    amount.dispose();
    description.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Finanzas')),
      floatingActionButton: FloatingActionButton.extended(onPressed: _addEntry, icon: const Icon(Icons.add_rounded), label: const Text('Nuevo movimiento')),
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: _loadEntries(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          final rows = snapshot.data ?? [];
          double income = 0;
          double expenses = 0;
          for (final row in rows) {
            final amount = double.tryParse(row['amount_usd_snapshot'] as String? ?? '') ?? 0;
            if (row['kind'] == 'income') income += amount;
            if (row['kind'] == 'expense') expenses += amount;
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 100),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), color: const Color(0xFF173F35)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Balance registrado · equivalente USD', style: TextStyle(color: Color(0xFFDCE8E0))),
                  const SizedBox(height: 8),
                  Text('${(income - expenses).toStringAsFixed(2)} USD', style: const TextStyle(color: Colors.white, fontSize: 29, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: _FinanceMetric(label: 'Ingresos', value: '${income.toStringAsFixed(2)} USD', positive: true)),
                    Expanded(child: _FinanceMetric(label: 'Gastos', value: '${expenses.toStringAsFixed(2)} USD', positive: false)),
                  ]),
                ]),
              ),
              const SizedBox(height: 22),
              const Text('Movimientos recientes', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              if (rows.isEmpty)
                const Card(child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(children: [
                    Icon(Icons.account_balance_wallet_outlined, size: 42, color: Color(0xFFB5C2B9)),
                    SizedBox(height: 10),
                    Text('Aún no hay movimientos', style: TextStyle(fontWeight: FontWeight.w800)),
                    SizedBox(height: 5),
                    Text('Registra ingresos y gastos para comenzar a construir tu historial.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF68736D))),
                  ]),
                ))
              else
                ...rows.map((row) {
                  final isIncome = row['kind'] == 'income';
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: CircleAvatar(backgroundColor: isIncome ? const Color(0xFFE7EFE9) : const Color(0xFFFFEFEA), child: Icon(isIncome ? Icons.south_west_rounded : Icons.north_east_rounded, color: isIncome ? const Color(0xFF28734D) : const Color(0xFFAD4D3B))),
                      title: Text(row['description'] as String, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${row['category']} · ${row['currency']}'),
                      trailing: Text('${isIncome ? '+' : '-'}${row['amount']} ${row['currency']}', style: TextStyle(fontWeight: FontWeight.w800, color: isIncome ? const Color(0xFF28734D) : const Color(0xFFAD4D3B))),
                    ),
                  );
                }),
              const SizedBox(height: 8),
              Text('Las equivalencias se calculan con la tasa guardada en el momento del registro. Las operaciones sin tasa disponible no se incluyen en el balance equivalente.', style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
            ],
          );
        },
      ),
    );
  }
}

class _FinanceMetric extends StatelessWidget {
  const _FinanceMetric({required this.label, required this.value, required this.positive});
  final String label;
  final String value;
  final bool positive;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: const TextStyle(color: Color(0xFFDCE8E0), fontSize: 12)),
    const SizedBox(height: 3),
    Text(value, style: TextStyle(color: positive ? const Color(0xFFB7E3C5) : const Color(0xFFFFD0C6), fontWeight: FontWeight.w800)),
  ]);
}
