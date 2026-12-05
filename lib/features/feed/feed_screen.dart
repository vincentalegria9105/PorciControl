// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/database/app_database.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  static const List<String> _feedOptions = [
    'Pienso Inicio',
    'Pienso Ceba',
    'Pienso Criollo',
    'Soya',
    'Trigo',
    'Aflecho',
    'Paja de Arroz',
    'Punta de Arroz',
    'Maíz Grano',
    'Arina de Maíz',
    'Arida de Trigo',
    'Yuca',
    'Sorgo',
  ];

  String _displayCurrency = 'USD';
  double? _exchangeRate;

  double _convert(double value, String from) {
    if (_exchangeRate == null || from == _displayCurrency) return value;
    if (from == 'USD' && _displayCurrency == 'CUP') return value * _exchangeRate!;
    if (from == 'CUP' && _displayCurrency == 'USD') return value / _exchangeRate!;
    return value;
  }

  String _costLabel(Map<String, Object?> item) {
    final from = item['currency'] as String? ?? 'USD';
    if (_exchangeRate == null && from != _displayCurrency) {
      final value = double.tryParse(item['average_cost_per_sack'] as String? ?? '0') ?? 0;
      return '${value.toStringAsFixed(2)} $from/saco';
    }
    final value = _convert(double.tryParse(item['average_cost_per_sack'] as String? ?? '0') ?? 0, from);
    return '${value.toStringAsFixed(2)} $_displayCurrency/saco';
  }

  Future<List<Map<String, Object?>>> _loadItems() async {
    final prefs = await SharedPreferences.getInstance();
    _displayCurrency = prefs.getString('display_currency') == 'cup' ? 'CUP' : 'USD';
    _exchangeRate = prefs.getDouble('eltoque_usd_cup');
    final db = await AppDatabase.instance.database;
    return db.query('feed_items', orderBy: 'name COLLATE NOCASE');
  }


  Future<void> _addStock(Map<String, Object?> item) async {
    final quantity = TextEditingController();
    final totalCost = TextEditingController();
    final key = GlobalKey<FormState>();
    final prefs = await SharedPreferences.getInstance();
    final currency = prefs.getString('display_currency') == 'cup' ? 'CUP' : 'USD';
    final rate = prefs.getDouble('eltoque_usd_cup');
    if (!mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Registrar entrada de sacos'),
        content: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Cantidad de sacos'), validator: _positiveNumber),
          const SizedBox(height: 10),
          TextFormField(controller: totalCost, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Costo total de la entrada ($currency)'), validator: _positiveOrZero),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Registrar')),
        ],
      ),
    );
    if (saved == true) {
      final sacks = double.parse(quantity.text.replaceAll(',', '.'));
      final cost = double.parse(totalCost.text.replaceAll(',', '.'));
      final db = await AppDatabase.instance.database;
      await db.transaction((txn) async {
        final rows = await txn.query('feed_items', where: 'id = ?', whereArgs: [item['id']], limit: 1);
        final current = rows.first;
        final oldSacks = double.tryParse(current['stock_sacks'] as String? ?? '0') ?? 0;
        var oldAverage = double.tryParse(current['average_cost_per_sack'] as String? ?? '0') ?? 0;
        final oldCurrency = current['currency'] as String? ?? currency;
        if (oldCurrency != currency && rate != null) {
          oldAverage = oldCurrency == 'USD' ? oldAverage * rate : oldAverage / rate;
        }
        final newSacks = oldSacks + sacks;
        final average = ((oldSacks * oldAverage) + cost) / newSacks;
        final now = DateTime.now().toIso8601String();
        await txn.update('feed_items', {'stock_sacks': newSacks.toStringAsFixed(3), 'average_cost_per_sack': average.toStringAsFixed(4), 'currency': currency}, where: 'id = ?', whereArgs: [item['id']]);
        await txn.insert('feed_movements', {
          'feed_item_id': item['id'], 'movement_type': 'purchase',
          'quantity_kg': '0', 'quantity_sacks': sacks.toStringAsFixed(3),
          'unit_cost': (cost / sacks).toStringAsFixed(4),
          'total_cost': cost.toStringAsFixed(2),
          'usd_cup_rate_snapshot': prefs.getDouble('eltoque_usd_cup')?.toStringAsFixed(4),
          'amount_usd_snapshot': currency == 'USD' ? cost.toStringAsFixed(2) : (prefs.getDouble('eltoque_usd_cup') == null ? null : (cost / prefs.getDouble('eltoque_usd_cup')!).toStringAsFixed(2)),
          'currency': currency, 'occurred_at': now, 'note': 'Entrada de $sacks sacos',
        });
      });
      if (mounted) setState(() {});
    }
    quantity.dispose();
    totalCost.dispose();
  }

  Future<void> _addMillingExpense() async {
    final amount = TextEditingController();
    final description = TextEditingController(text: 'Pago de molienda');
    final key = GlobalKey<FormState>();
    final prefs = await SharedPreferences.getInstance();
    final currency = prefs.getString('display_currency') == 'cup' ? 'CUP' : 'USD';
    final rate = prefs.getDouble('eltoque_usd_cup');
    if (!mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Registrar pago de molienda'),
        content: Form(
          key: key,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(controller: description, decoration: const InputDecoration(labelText: 'Concepto')),
            const SizedBox(height: 10),
            TextFormField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: 'Importe pagado ($currency)'),
              validator: _positiveNumber,
            ),
            const SizedBox(height: 8),
            const Text('Este registro es un gasto de servicio. No añade sacos ni modifica el inventario.', style: TextStyle(fontSize: 12)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Guardar gasto')),
        ],
      ),
    );
    if (saved == true) {
      final value = double.parse(amount.text.replaceAll(',', '.'));
      final now = DateTime.now().toIso8601String();
      final db = await AppDatabase.instance.database;
      await db.insert('financial_transactions', {
        'kind': 'expense',
        'category': 'feed_milling',
        'description': description.text.trim().isEmpty ? 'Pago de molienda' : description.text.trim(),
        'amount': value.toStringAsFixed(2),
        'currency': currency,
        'usd_cup_rate_snapshot': rate?.toStringAsFixed(4),
        'amount_usd_snapshot': currency == 'USD' ? value.toStringAsFixed(2) : (rate == null ? null : (value / rate).toStringAsFixed(2)),
        'occurred_at': now,
        'related_type': 'milling',
        'created_at': now,
      });
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pago de molienda registrado como gasto, sin alterar los sacos.')));
      }
    }
    amount.dispose();
    description.dispose();
  }

  Future<void> _registerDelivery(Map<String, Object?> item) async {
    final db = await AppDatabase.instance.database;
    final lots = await db.query('lots', where: 'archived = 0', orderBy: 'name');
    if (!mounted) return;
    if (lots.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Primero crea un lote en Granja.')));
      return;
    }
    final quantity = TextEditingController();
    int selectedLot = lots.first['id'] as int;
    final key = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
        title: const Text('Registrar sacos utilizados en un corral'),
        content: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<int>(
            value: selectedLot,
            decoration: const InputDecoration(labelText: 'Corral / lote'),
            items: lots.map((lot) => DropdownMenuItem(value: lot['id'] as int, child: Text(lot['name'] as String))).toList(),
            onChanged: (v) => setDialog(() => selectedLot = v ?? selectedLot),
          ),
          const SizedBox(height: 10),
          TextFormField(controller: quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Cantidad de sacos utilizados'), validator: _positiveNumber),
          const SizedBox(height: 8),
          const Text('El inventario y el costo de alimentación del lote se actualizan al confirmar.', style: TextStyle(fontSize: 12)),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Confirmar')),
        ],
      )),
    );
    if (saved == true) {
      try {
        await AppDatabase.instance.registerSackDelivery(
          lotId: selectedLot,
          feedItemId: item['id'] as int,
          quantitySacks: quantity.text.replaceAll(',', '.'),
          deliveredAt: DateTime.now(),
          usdCupRate: (await SharedPreferences.getInstance()).getDouble('eltoque_usd_cup'),
        );
        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sacos asignados al lote e inventario actualizado.')));
        }
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
    quantity.dispose();
  }

  Future<void> _addFeed() async {
    String? selectedFeed;
    final sacks = TextEditingController(text: '1');
    final totalCost = TextEditingController(text: '0');
    final key = GlobalKey<FormState>();
    final prefs = await SharedPreferences.getInstance();
    final currency = prefs.getString('display_currency') == 'cup' ? 'CUP' : 'USD';
    if (!mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.inventory_2_outlined, color: Color(0xFFC9A64B)),
              SizedBox(width: 10),
              Text('Agregar alimento'),
            ],
          ),
          content: Form(
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: selectedFeed,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Tipo de alimento',
                    hintText: 'Selecciona de la lista',
                    prefixIcon: Icon(Icons.grain_rounded),
                  ),
                  items: _feedOptions
                      .map((food) => DropdownMenuItem<String>(
                            value: food,
                            child: Text(food, overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (value) => setDialog(() => selectedFeed = value),
                  validator: (value) => value == null ? 'Selecciona un alimento' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: sacks,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Cantidad de sacos',
                    prefixIcon: Icon(Icons.inventory_outlined),
                  ),
                  validator: _positiveNumber,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: totalCost,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Costo total ($currency)',
                    prefixIcon: const Icon(Icons.payments_outlined),
                  ),
                  validator: _positiveOrZero,
                ),
                const SizedBox(height: 10),
                const Text(
                  'El costo por saco se calculará automáticamente.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF9AA79F)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: () {
                if (key.currentState!.validate()) Navigator.pop(ctx, true);
              },
              icon: const Icon(Icons.check_rounded),
              label: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (saved == true && selectedFeed != null) {
      final count = double.parse(sacks.text.replaceAll(',', '.'));
      final cost = double.parse(totalCost.text.replaceAll(',', '.'));
      final perSack = cost / count;
      final db = await AppDatabase.instance.database;
      await db.transaction((txn) async {
        final now = DateTime.now().toIso8601String();
        final id = await txn.insert('feed_items', {
          'name': selectedFeed!, 'stock_kg': '0', 'average_cost_per_kg': '0',
          'stock_sacks': count.toStringAsFixed(3), 'average_cost_per_sack': perSack.toStringAsFixed(4),
          'currency': currency, 'created_at': now,
        });
        await txn.insert('feed_movements', {
          'feed_item_id': id, 'movement_type': 'opening_balance',
          'quantity_kg': '0', 'quantity_sacks': count.toStringAsFixed(3),
          'unit_cost': perSack.toStringAsFixed(4), 'total_cost': cost.toStringAsFixed(2),
          'usd_cup_rate_snapshot': prefs.getDouble('eltoque_usd_cup')?.toStringAsFixed(4),
          'amount_usd_snapshot': currency == 'USD' ? cost.toStringAsFixed(2) : (prefs.getDouble('eltoque_usd_cup') == null ? null : (cost / prefs.getDouble('eltoque_usd_cup')!).toStringAsFixed(2)), 'currency': currency,
          'occurred_at': now, 'note': 'Existencia inicial: $count sacos',
        });
      });
      if (mounted) setState(() {});
    }
    sacks.dispose();
    totalCost.dispose();
  }

  String? _positiveNumber(String? value) {
    final n = double.tryParse((value ?? '').replaceAll(',', '.'));
    return n == null || n <= 0 ? 'Introduce un número mayor que cero' : null;
  }

  String? _positiveOrZero(String? value) {
    final n = double.tryParse((value ?? '').replaceAll(',', '.'));
    return n == null || n < 0 ? 'Introduce una cantidad válida' : null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Alimentación e inventario'), actions: [IconButton(tooltip: 'Registrar pago de molienda', onPressed: _addMillingExpense, icon: const Icon(Icons.factory_outlined))]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addFeed,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nuevo alimento'),
      ),
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: _loadItems(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          final items = snapshot.data ?? [];
          final totalSacks = items.fold<double>(0, (sum, item) => sum + (double.tryParse(item['stock_sacks'] as String? ?? '0') ?? 0));
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 100),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF205747), Color(0xFF102D26)],
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFFC9A64B).withOpacity(0.35)),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF173F35).withOpacity(0.16),
                      blurRadius: 16,
                      offset: const Offset(0, 7),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.10),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(Icons.grass_rounded, color: Color(0xFFE0C16A), size: 29),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Sacos disponibles', style: TextStyle(color: Color(0xFFDCE8E0), fontSize: 13)),
                          const SizedBox(height: 4),
                          Text('${totalSacks.toStringAsFixed(2)} sacos', style: const TextStyle(color: Colors.white, fontSize: 29, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 3),
                          Text('${items.length} tipos de alimento registrados', style: const TextStyle(color: Color(0xFFDCE8E0), fontSize: 12)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const Text('Alimentos registrados', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              if (items.isEmpty)
                const Card(child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(children: [
                    Icon(Icons.grass_rounded, size: 42, color: Color(0xFFB5C2B9)),
                    SizedBox(height: 10),
                    Text('Tu almacén está esperando', style: TextStyle(fontWeight: FontWeight.w800)),
                    SizedBox(height: 5),
                    Text('Registra los alimentos y sus existencias iniciales.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF68736D))),
                  ]),
                ))
              else
                ...items.map((item) {
                  final quantity = double.tryParse(item['stock_sacks'] as String? ?? '0') ?? 0;
                  const minimum = 0.0;
                  final low = quantity <= minimum;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: CircleAvatar(backgroundColor: low ? const Color(0xFFFFF0DA) : const Color(0xFFE7EFE9), child: Icon(Icons.grain_rounded, color: low ? const Color(0xFF9A641D) : const Color(0xFF173F35))),
                      title: Text(item['name'] as String, style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text('Costo promedio: ${_costLabel(item)}'),
                      trailing: PopupMenuButton<String>(
                        tooltip: 'Acciones de inventario',
                        onSelected: (action) {
                          if (action == 'entry') _addStock(item);
                          if (action == 'delivery') _registerDelivery(item);
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(value: 'entry', child: Text('Registrar entrada')),
                          PopupMenuItem(value: 'delivery', child: Text('Confirmar entrega a lote')),
                        ],
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text('${quantity.toStringAsFixed(2)} sacos', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          if (low) const Text('Stock bajo', style: TextStyle(color: Color(0xFF9A641D), fontSize: 11)),
                          const Icon(Icons.more_horiz_rounded, size: 18, color: Color(0xFF68736D)),
                        ]),
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}
