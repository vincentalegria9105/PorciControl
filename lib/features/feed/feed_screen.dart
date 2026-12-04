// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

import '../../core/database/app_database.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  Future<List<Map<String, Object?>>> _loadItems() async {
    final db = await AppDatabase.instance.database;
    return db.query('feed_items', orderBy: 'name COLLATE NOCASE');
  }


  Future<void> _addStock(Map<String, Object?> item) async {
    final quantity = TextEditingController();
    final cost = TextEditingController();
    final key = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Registrar entrada de alimento'),
        content: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Cantidad recibida (kg)'), validator: (v) {
            final n = double.tryParse((v ?? '').replaceAll(',', '.'));
            return n == null || n <= 0 ? 'Cantidad inválida' : null;
          }),
          const SizedBox(height: 10),
          TextFormField(controller: cost, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Costo por kg (USD)'), validator: (v) {
            final n = double.tryParse((v ?? '').replaceAll(',', '.'));
            return n == null || n < 0 ? 'Costo inválido' : null;
          }),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Registrar')),
        ],
      ),
    );
    if (saved == true) {
      final qty = double.parse(quantity.text.replaceAll(',', '.'));
      final unitCost = double.parse(cost.text.replaceAll(',', '.'));
      final db = await AppDatabase.instance.database;
      await db.transaction((txn) async {
        final rows = await txn.query('feed_items', where: 'id = ?', whereArgs: [item['id']], limit: 1);
        final current = rows.first;
        final oldQty = double.tryParse(current['stock_kg'] as String) ?? 0;
        final oldCost = double.tryParse(current['average_cost_per_kg'] as String) ?? 0;
        final newQty = oldQty + qty;
        final average = ((oldQty * oldCost) + (qty * unitCost)) / newQty;
        final now = DateTime.now().toIso8601String();
        await txn.update('feed_items', {'stock_kg': newQty.toStringAsFixed(3), 'average_cost_per_kg': average.toStringAsFixed(4)}, where: 'id = ?', whereArgs: [item['id']]);
        await txn.insert('feed_movements', {
          'feed_item_id': item['id'], 'movement_type': 'purchase',
          'quantity_kg': qty.toStringAsFixed(3), 'unit_cost': unitCost.toStringAsFixed(4),
          'currency': 'USD', 'occurred_at': now, 'note': 'Entrada de inventario',
        });
      });
      if (mounted) setState(() {});
    }
    quantity.dispose();
    cost.dispose();
  }

  Future<void> _registerDelivery(Map<String, Object?> item) async {
    final db = await AppDatabase.instance.database;
    final lots = await db.query('lots', where: 'archived = 0', orderBy: 'name');
    if (!mounted) return;
    if (lots.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Primero crea un lote en Granja.')));
      return;
    }
    final quantity = TextEditingController();
    int selectedLot = lots.first['id'] as int;
    final key = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
        title: const Text('Confirmar entrega real'),
        content: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<int>(
            value: selectedLot,
            decoration: const InputDecoration(labelText: 'Lote que recibe'),
            items: lots.map((lot) => DropdownMenuItem(value: lot['id'] as int, child: Text(lot['name'] as String))).toList(),
            onChanged: (v) => setDialog(() => selectedLot = v ?? selectedLot),
          ),
          const SizedBox(height: 10),
          TextFormField(controller: quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Cantidad entregada (kg)'), validator: (v) {
            final n = double.tryParse((v ?? '').replaceAll(',', '.'));
            return n == null || n <= 0 ? 'Cantidad inválida' : null;
          }),
          const SizedBox(height: 8),
          const Text('El stock se descuenta únicamente al confirmar la entrega.', style: TextStyle(fontSize: 12)),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Confirmar')),
        ],
      )),
    );
    if (saved == true) {
      try {
        await AppDatabase.instance.registerFeedDelivery(
          lotId: selectedLot,
          feedItemId: item['id'] as int,
          quantityKg: double.parse(quantity.text.replaceAll(',', '.')).toString(),
          deliveredAt: DateTime.now(),
        );
        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Entrega registrada e inventario actualizado.')));
        }
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
    quantity.dispose();
  }

  Future<void> _addFeed() async {
    final name = TextEditingController();
    final sacks = TextEditingController(text: '1');
    final kgPerSack = TextEditingController(text: '40');
    final costPerSack = TextEditingController(text: '0');
    final key = GlobalKey<FormState>();
    final prefs = await SharedPreferences.getInstance();
    final currency = prefs.getString('display_currency') == 'cup' ? 'CUP' : 'USD';
    final saved = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Agregar alimento'),
      content: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Nombre del alimento'), validator: (v) => v == null || v.trim().isEmpty ? 'Campo obligatorio' : null),
        const SizedBox(height: 10),
        TextFormField(controller: sacks, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Cantidad de sacos'), validator: _positiveNumber),
        const SizedBox(height: 10),
        TextFormField(controller: kgPerSack, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Peso de cada saco (kg)'), validator: _positiveNumber),
        const SizedBox(height: 10),
        TextFormField(controller: costPerSack, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Costo por saco ($currency)'), validator: _positiveOrZero),
        const SizedBox(height: 8),
        Text('El inventario se calculará automáticamente en kilogramos. Moneda: $currency.', style: const TextStyle(fontSize: 12)),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')), FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Guardar'))],
    ));
    if (saved == true) {
      final count = double.parse(sacks.text.replaceAll(',', '.'));
      final kg = double.parse(kgPerSack.text.replaceAll(',', '.'));
      final totalKg = count * kg;
      final totalCost = count * double.parse(costPerSack.text.replaceAll(',', '.'));
      final perKg = totalCost / totalKg;
      final db = await AppDatabase.instance.database;
      await db.transaction((txn) async {
        final now = DateTime.now().toIso8601String();
        final id = await txn.insert('feed_items', {'name': name.text.trim(), 'stock_kg': totalKg.toStringAsFixed(3), 'average_cost_per_kg': perKg.toStringAsFixed(4), 'currency': currency, 'created_at': now});
        await txn.insert('feed_movements', {'feed_item_id': id, 'movement_type': 'opening_balance', 'quantity_kg': totalKg.toStringAsFixed(3), 'unit_cost': perKg.toStringAsFixed(4), 'currency': currency, 'occurred_at': now, 'note': 'Existencia inicial: $count sacos de $kg kg'});
      });
      if (mounted) setState(() {});
    }
    name.dispose(); sacks.dispose(); kgPerSack.dispose(); costPerSack.dispose();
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
      appBar: AppBar(title: const Text('Alimentación e inventario')),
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
          final totalKg = items.fold<double>(0, (sum, item) => sum + (double.tryParse(item['stock_kg'] as String) ?? 0));
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 100),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: const Color(0xFF173F35), borderRadius: BorderRadius.circular(22)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Existencia total', style: TextStyle(color: Color(0xFFDCE8E0))),
                    const SizedBox(height: 6),
                    Text('${totalKg.toStringAsFixed(2)} kg', style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 5),
                    Text('${items.length} tipos de alimento registrados', style: const TextStyle(color: Color(0xFFDCE8E0))),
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
                  final quantity = double.tryParse(item['stock_kg'] as String) ?? 0;
                  final minimum = double.tryParse(item['min_stock_kg'] as String) ?? 0;
                  final low = quantity <= minimum;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: CircleAvatar(backgroundColor: low ? const Color(0xFFFFF0DA) : const Color(0xFFE7EFE9), child: Icon(Icons.grain_rounded, color: low ? const Color(0xFF9A641D) : const Color(0xFF173F35))),
                      title: Text(item['name'] as String, style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text('Costo promedio: ${item['average_cost_per_kg']} ${item['currency']}/kg'),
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
                          Text('${quantity.toStringAsFixed(2)} kg', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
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
