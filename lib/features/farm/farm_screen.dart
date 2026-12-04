// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/database/app_database.dart';

class FarmScreen extends StatefulWidget {
  const FarmScreen({super.key});

  @override
  State<FarmScreen> createState() => _FarmScreenState();
}

class _FarmScreenState extends State<FarmScreen> {
  String _displayCurrency = 'USD';
  double? _exchangeRate;

  String _lotPrice(Map<String, Object?> lot) {
    final value = double.tryParse(lot['purchase_price'] as String? ?? '0') ?? 0;
    final from = lot['purchase_currency'] as String? ?? 'USD';
    var shown = value;
    var currency = _displayCurrency;
    if (from != _displayCurrency) {
      if (_exchangeRate == null) {
        currency = from;
      } else {
        shown = from == 'USD' ? value * _exchangeRate! : value / _exchangeRate!;
      }
    }
    return '${shown.toStringAsFixed(2)} $currency';
  }

  Future<List<Map<String, Object?>>> _loadLots() async {
    final prefs = await SharedPreferences.getInstance();
    _displayCurrency = prefs.getString('display_currency') == 'cup' ? 'CUP' : 'USD';
    _exchangeRate = prefs.getDouble('eltoque_usd_cup');
    final db = await AppDatabase.instance.database;
    return db.rawQuery('''
      SELECT l.*, COUNT(CASE WHEN a.status = 'active' THEN 1 END) AS animal_count
      FROM lots l LEFT JOIN animals a ON a.lot_id = l.id
      WHERE l.archived = 0
      GROUP BY l.id ORDER BY l.created_at DESC
    ''');
  }

  Future<void> _addAnimal(int lotId, String lotName) async {
    final tag = TextEditingController();
    final weight = TextEditingController();
    String unit = 'kg';
    String sex = 'unknown';
    final key = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
        title: Text('Nuevo animal · $lotName'),
        content: Form(
          key: key,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(controller: tag, autofocus: true, decoration: const InputDecoration(labelText: 'Arete / identificación'), validator: (v) => v == null || v.trim().isEmpty ? 'Identificación obligatoria' : null),
            const SizedBox(height: 10),
            TextFormField(controller: weight, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Peso actual'), validator: (v) {
              final n = double.tryParse((v ?? '').replaceAll(',', '.'));
              return n == null || n <= 0 ? 'Introduce un peso válido' : null;
            }),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: unit,
              decoration: const InputDecoration(labelText: 'Unidad de peso'),
              items: const [DropdownMenuItem(value: 'kg', child: Text('Kilogramos (kg)')), DropdownMenuItem(value: 'lb', child: Text('Libras (lb)'))],
              onChanged: (v) => setDialog(() => unit = v ?? 'kg'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: sex,
              decoration: const InputDecoration(labelText: 'Sexo'),
              items: const [DropdownMenuItem(value: 'unknown', child: Text('Sin especificar')), DropdownMenuItem(value: 'female', child: Text('Hembra')), DropdownMenuItem(value: 'male', child: Text('Macho'))],
              onChanged: (v) => setDialog(() => sex = v ?? 'unknown'),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Guardar animal')),
        ],
      )),
    );
    if (saved == true) {
      final entered = double.parse(weight.text.replaceAll(',', '.'));
      final kg = unit == 'lb' ? entered / 2.2046226218 : entered;
      final db = await AppDatabase.instance.database;
      final now = DateTime.now().toIso8601String();
      try {
        await db.insert('animals', {
          'lot_id': lotId,
          'tag': tag.text.trim(),
          'sex': sex,
          'entry_date': now,
          'initial_weight_kg': kg.toStringAsFixed(3),
          'current_weight_kg': kg.toStringAsFixed(3),
          'created_at': now,
        });
        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Animal registrado correctamente.')));
        }
      } catch (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo guardar. Comprueba que el arete no esté repetido.')));
      }
    }
    tag.dispose();
    weight.dispose();
  }


  Future<void> _newSale() async {
    final db = await AppDatabase.instance.database;
    final lots = await db.query('lots', where: 'archived = 0', orderBy: 'name');
    if (!mounted) return;
    if (lots.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Primero crea un lote.')));
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final currency = prefs.getString('display_currency') == 'cup' ? 'CUP' : 'USD';
    int lotId = lots.first['id'] as int;
    List<Map<String, Object?>> animals = await db.query('animals', where: "lot_id = ? AND status = 'active'", whereArgs: [lotId], orderBy: 'tag');
    if (!mounted) return;
    final selected = <int>{};
    final price = TextEditingController();
    final key = GlobalKey<FormState>();
    final saved = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialog) => AlertDialog(
        title: const Text('Nueva venta'),
        content: SizedBox(width: double.maxFinite, child: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<int>(
            value: lotId,
            decoration: const InputDecoration(labelText: 'Lote'),
            items: lots.map((l) => DropdownMenuItem(value: l['id'] as int, child: Text(l['name'] as String))).toList(),
            onChanged: (v) async {
              if (v == null) return;
              lotId = v;
              final rows = await db.query('animals', where: "lot_id = ? AND status = 'active'", whereArgs: [lotId], orderBy: 'tag');
              setDialog(() { animals = rows; selected.clear(); });
            },
          ),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: Text('Cerdos seleccionados: ${selected.length}')),
          SizedBox(height: 180, child: animals.isEmpty
            ? const Center(child: Text('Este lote no tiene cerdos activos'))
            : ListView(children: animals.map((a) => CheckboxListTile(
                dense: true, contentPadding: EdgeInsets.zero,
                value: selected.contains(a['id'] as int),
                title: Text("Arete: ${a['tag']}"),
                subtitle: Text("Peso: ${a['current_weight_kg']} kg"),
                onChanged: (v) => setDialog(() { if (v == true) { selected.add(a['id'] as int); } else { selected.remove(a['id'] as int); } }),
              )).toList())),
          TextFormField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Precio total de venta ($currency)'), validator: (v) {
            final n = double.tryParse((v ?? '').replaceAll(',', '.'));
            return n == null || n <= 0 ? 'Introduce un precio válido' : null;
          }),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () {
            if (selected.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Selecciona al menos un cerdo.')));
              return;
            }
            if (key.currentState!.validate()) Navigator.pop(ctx, true);
          }, child: const Text('Registrar venta')),
        ],
      ),
    ));
    if (saved == true) {
      final total = double.parse(price.text.replaceAll(',', '.'));
      final rate = prefs.getDouble('eltoque_usd_cup');
      final now = DateTime.now().toIso8601String();
      final perAnimal = total / selected.length;
      final lotName = lots.firstWhere((l) => l['id'] == lotId)['name'] as String;
      await db.transaction((txn) async {
        for (final animalId in selected) {
          final row = await txn.query('animals', where: "id = ? AND status = 'active'", whereArgs: [animalId], limit: 1);
          if (row.isEmpty) throw StateError('Uno de los cerdos ya no está disponible para vender.');
          final animal = row.first;
          final weight = double.tryParse(animal['current_weight_kg'] as String? ?? '0') ?? 0;
          await txn.insert('sales', {
            'lot_id': lotId, 'animal_id': animalId, 'quantity': 1,
            'weight_kg': weight.toStringAsFixed(3),
            'unit_price': perAnimal.toStringAsFixed(2),
            'total_amount': perAnimal.toStringAsFixed(2), 'currency': currency,
            'usd_cup_rate_snapshot': rate?.toStringAsFixed(4),
            'cost_allocated_usd': '0', 'sold_at': now, 'status': 'posted',
          });
          await txn.update('animals', {'status': 'sold'}, where: 'id = ?', whereArgs: [animalId]);
        }
        await txn.insert('financial_transactions', {
          'kind': 'income', 'category': 'pig_sale',
          'description': 'Venta de ${selected.length} cerdos del $lotName',
          'amount': total.toStringAsFixed(2), 'currency': currency,
          'usd_cup_rate_snapshot': rate?.toStringAsFixed(4),
          'amount_usd_snapshot': currency == 'USD' ? total.toStringAsFixed(2) : rate == null ? null : (total / rate).toStringAsFixed(2),
          'lot_id': lotId, 'occurred_at': now, 'related_type': 'sale',
          'related_id': selected.join(','), 'created_at': now,
        });
      });
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Venta registrada correctamente.')));
      }
    }
    price.dispose();
  }

  Future<void> _addLot() async {
    final countController = TextEditingController();
    final priceController = TextEditingController();
    final notesController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final prefs = await SharedPreferences.getInstance();
    final currency = prefs.getString('display_currency') == 'cup' ? 'CUP' : 'USD';
    if (!mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Crear lote'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: countController,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Cantidad de cerdos en el lote'),
                validator: (v) {
                  final n = int.tryParse((v ?? '').trim());
                  return n == null || n <= 0 ? 'Introduce una cantidad válida' : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: priceController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Precio total del lote ($currency)'),
                validator: (v) {
                  final n = double.tryParse((v ?? '').replaceAll(',', '.'));
                  return n == null || n < 0 ? 'Introduce un precio válido' : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: notesController,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Nota (opcional)', hintText: 'Si ocurrió algo con el lote…'),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () {
            if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true);
          }, child: const Text('Guardar lote')),
        ],
      ),
    );
    if (saved == true) {
      final count = int.parse(countController.text.trim());
      final price = double.parse(priceController.text.replaceAll(',', '.'));
      final db = await AppDatabase.instance.database;
      final now = DateTime.now().toIso8601String();
      final existing = await db.rawQuery('SELECT COUNT(*) AS n FROM lots');
      final lotNumber = (existing.first['n'] as int? ?? 0) + 1;
      await db.transaction((txn) async {
        final lotId = await txn.insert('lots', {
          'name': 'Lote $lotNumber',
          'declared_animal_count': count,
          'purchase_price': price.toStringAsFixed(2),
          'purchase_currency': currency,
          'notes': notesController.text.trim().isEmpty ? null : notesController.text.trim(),
          'start_date': now,
          'created_at': now,
        });
        if (price > 0) {
          final rate = prefs.getDouble('eltoque_usd_cup');
          await txn.insert('financial_transactions', {
            'kind': 'expense',
            'category': 'lot_expense',
            'description': 'Compra del Lote $lotNumber',
            'amount': price.toStringAsFixed(2),
            'currency': currency,
            'usd_cup_rate_snapshot': rate?.toStringAsFixed(4),
            'amount_usd_snapshot': currency == 'USD' ? price.toStringAsFixed(2) : (rate == null ? null : (price / rate).toStringAsFixed(2)),
            'lot_id': lotId,
            'occurred_at': now,
            'created_at': now,
          });
        }
      });
      if (mounted) setState(() {});
    }
    countController.dispose();
    priceController.dispose();
    notesController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mi granja')),
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      floatingActionButton: Row(mainAxisSize: MainAxisSize.min, children: [
        FloatingActionButton.extended(
          heroTag: 'new_sale', onPressed: _newSale,
          icon: const Icon(Icons.point_of_sale_rounded), label: const Text('Nueva venta'),
        ),
        const SizedBox(width: 10),
        FloatingActionButton.extended(
          heroTag: 'new_lot', onPressed: _addLot,
          icon: const Icon(Icons.add_rounded), label: const Text('Nuevo lote'),
        ),
      ]),
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: _loadLots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final lots = snapshot.data ?? [];
          return RefreshIndicator(
            onRefresh: () async => setState(() {}),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 100),
              children: [
                const _FarmIntro(),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Lotes activos', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                    Text('${lots.length} lotes', style: const TextStyle(color: Color(0xFF68736D))),
                  ],
                ),
                const SizedBox(height: 12),
                if (lots.isEmpty)
                  const _EmptyLots()
                else
                  ...lots.map((lot) => Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      leading: const CircleAvatar(
                        backgroundColor: Color(0xFFE7EFE9),
                        foregroundColor: Color(0xFF173F35),
                        child: Icon(Icons.pets_rounded),
                      ),
                      title: Text(lot['name'] as String, style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text('${lot['animal_count']} registrados de ${lot['declared_animal_count']} cerdos · ${_lotPrice(lot)}'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _addAnimal(lot['id'] as int, lot['name'] as String),
                    ),
                  )),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FarmIntro extends StatelessWidget {
  const _FarmIntro();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: const LinearGradient(
        colors: [Color(0xFF173F35), Color(0xFF28604D)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.agriculture_rounded, color: Color(0xFFE3BD70), size: 30),
        SizedBox(height: 14),
        Text('Cada animal cuenta.', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
        SizedBox(height: 5),
        Text('Organiza la granja por lotes y lleva el seguimiento de cada etapa.', style: TextStyle(color: Color(0xFFDCE8E0), height: 1.4)),
      ],
    ),
  );
}

class _EmptyLots extends StatelessWidget {
  const _EmptyLots();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(26),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFE7E8E1))),
    child: const Column(
      children: [
        Icon(Icons.pets_outlined, size: 42, color: Color(0xFFB5C2B9)),
        SizedBox(height: 12),
        Text('Todavía no tienes lotes', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        SizedBox(height: 5),
        Text('Crea tu primer lote para comenzar a registrar tus animales.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF68736D))),
      ],
    ),
  );
}
