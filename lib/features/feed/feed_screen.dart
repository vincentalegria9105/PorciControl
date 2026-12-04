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

  Future<void> _addFeed() async {
    final name = TextEditingController();
    final stock = TextEditingController(text: '0');
    final cost = TextEditingController(text: '0');
    final key = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Agregar alimento'),
        content: Form(
          key: key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Nombre del alimento'), validator: (v) => v == null || v.trim().isEmpty ? 'Campo obligatorio' : null),
              const SizedBox(height: 10),
              TextFormField(controller: stock, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Existencia inicial (kg)'), validator: _positiveOrZero),
              const SizedBox(height: 10),
              TextFormField(controller: cost, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Costo por kg (USD)'), validator: _positiveOrZero),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Guardar')),
        ],
      ),
    );
    if (saved == true) {
      final quantity = double.parse(stock.text.replaceAll(',', '.'));
      final unitCost = double.parse(cost.text.replaceAll(',', '.'));
      final db = await AppDatabase.instance.database;
      await db.transaction((txn) async {
        final now = DateTime.now().toIso8601String();
        final id = await txn.insert('feed_items', {
          'name': name.text.trim(),
          'stock_kg': quantity.toStringAsFixed(3),
          'average_cost_per_kg': unitCost.toStringAsFixed(4),
          'currency': 'USD',
          'created_at': now,
        });
        if (quantity > 0) {
          await txn.insert('feed_movements', {
            'feed_item_id': id,
            'movement_type': 'opening_balance',
            'quantity_kg': quantity.toStringAsFixed(3),
            'unit_cost': unitCost.toStringAsFixed(4),
            'currency': 'USD',
            'occurred_at': now,
            'note': 'Existencia inicial',
          });
        }
      });
      if (mounted) setState(() {});
    }
    name.dispose();
    stock.dispose();
    cost.dispose();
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
                      subtitle: Text('Costo promedio: ${item['average_cost_per_kg']} USD/kg'),
                      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text('${quantity.toStringAsFixed(2)} kg', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        if (low) const Text('Stock bajo', style: TextStyle(color: Color(0xFF9A641D), fontSize: 11)),
                      ]),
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
