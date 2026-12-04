// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/database/app_database.dart';

const Color _forest = Color(0xFF173F35);
const Color _gold = Color(0xFFE3BD70);

class AiScreen extends StatefulWidget {
  const AiScreen({super.key});
  @override
  State<AiScreen> createState() => _AiScreenState();
}

class _AiScreenState extends State<AiScreen> {
  late Future<Map<String, Object?>> _analysis;
  StreamSubscription<dynamic>? _connectionSubscription;

  @override
  void initState() {
    super.initState();
    _analysis = _analyze();
    _connectionSubscription = Connectivity().onConnectivityChanged.listen((dynamic result) {
      final connected = result is List
          ? result.any((item) => item != ConnectivityResult.none)
          : result != ConnectivityResult.none;
      if (connected && mounted) _refresh();
    });
  }

  @override
  void dispose() {
    _connectionSubscription?.cancel();
    super.dispose();
  }

  void _refresh() => setState(() => _analysis = _analyze());

  Future<Map<String, Object?>> _analyze() async {
    final db = await AppDatabase.instance.database;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 7));
    final previousStart = start.subtract(const Duration(days: 7));

    final animalRows = await db.rawQuery("""
      SELECT COALESCE(SUM(
        MAX(l.declared_animal_count, COALESCE(a.total_animals, 0))
        - COALESCE(s.sold_count, 0)
      ), 0) AS active_count
      FROM lots l
      LEFT JOIN (SELECT lot_id, COUNT(*) AS total_animals FROM animals GROUP BY lot_id) a ON a.lot_id = l.id
      LEFT JOIN (SELECT lot_id, SUM(quantity) AS sold_count FROM sales WHERE status = 'posted' GROUP BY lot_id) s ON s.lot_id = l.id
      WHERE l.archived = 0
    """);
    final active = (animalRows.first['active_count'] as num?)?.toInt() ?? 0;

    final movements = await db.query(
      'feed_movements',
      where: "movement_type = 'consumption' AND occurred_at >= ?",
      whereArgs: [previousStart.toIso8601String()],
      orderBy: 'occurred_at DESC',
    );

    double recentKg = 0, previousKg = 0, recentSacks = 0, previousSacks = 0;
    double recentCost = 0, previousCost = 0;
    for (final row in movements) {
      final date = DateTime.tryParse(row['occurred_at']?.toString() ?? '');
      if (date == null) continue;
      final kg = double.tryParse(row['quantity_kg']?.toString() ?? '')?.abs() ?? 0;
      final sacks = double.tryParse(row['quantity_sacks']?.toString() ?? '')?.abs() ?? 0;
      final cost = double.tryParse(row['total_cost']?.toString() ?? '') ?? 0;
      if (!date.isBefore(start)) {
        recentKg += kg; recentSacks += sacks; recentCost += cost;
      } else {
        previousKg += kg; previousSacks += sacks; previousCost += cost;
      }
    }

    final feedItems = await db.query('feed_items');
    final stockSacks = feedItems.fold<double>(0, (sum, row) =>
      sum + (double.tryParse(row['stock_sacks']?.toString() ?? '') ?? 0));
    final hasFeedData = movements.isNotEmpty || feedItems.isNotEmpty;
    final compareKg = recentKg > 0 || previousKg > 0;
    final recentQuantity = compareKg ? recentKg : recentSacks;
    final previousQuantity = compareKg ? previousKg : previousSacks;
    final change = previousQuantity > 0 ? ((recentQuantity - previousQuantity) / previousQuantity) * 100 : null;

    return {
      'active': active,
      'recent_kg': recentKg,
      'previous_kg': previousKg,
      'recent_sacks': recentSacks,
      'quantity_unit': recentKg > 0 || previousKg > 0 ? 'kg' : 'sacos',
      'previous_sacks': previousSacks,
      'recent_cost': recentCost,
      'previous_cost': previousCost,
      'change': change,
      'stock_sacks': stockSacks,
      'has_data': hasFeedData,
      'period_start': start,
      'period_end': now,
    };
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Asistente IA'),
      actions: [IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh_rounded), tooltip: 'Actualizar análisis')],
    ),
    body: FutureBuilder<Map<String, Object?>>(
      future: _analysis,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.cloud_off_rounded, size: 42),
              const SizedBox(height: 12),
              const Text('No se pudo analizar la información guardada.'),
              const SizedBox(height: 12),
              FilledButton(onPressed: _refresh, child: const Text('Reintentar')),
            ]),
          ));
        }
        final data = snapshot.data!;
        final active = data['active'] as int;
        final change = data['change'] as double?;
        final recentKg = data['recent_kg'] as double;
        final previousKg = data['previous_kg'] as double;
        final recentSacks = data['recent_sacks'] as double;
        final recentCost = data['recent_cost'] as double;
        final previousCost = data['previous_cost'] as double;
        final hasData = data['has_data'] as bool;
        final recommendations = <_Recommendation>[];

        if (!hasData || (recentKg == 0 && recentSacks == 0 && previousKg == 0)) {
          recommendations.add(const _Recommendation(
            'Registra el alimento entregado a cada lote',
            'Para detectar aumentos de consumo necesitamos movimientos reales de entrega, con fecha, cantidad y lote. Las compras por sí solas no indican cuánto comieron los cerdos.',
            Icons.edit_note_rounded,
          ));
        } else if (change != null && change >= 15) {
          recommendations.add(_Recommendation(
            'El consumo registrado subió ${change.toStringAsFixed(1)}%',
            'Compara el número de animales y los días de cada periodo. Si el tamaño del lote no cambió, revisa derrames, ajuste de comederos, humedad del alimento y posibles cambios de dieta.',
            Icons.trending_up_rounded,
          ));
        } else if (change != null && change <= -15) {
          recommendations.add(_Recommendation(
            'El consumo registrado bajó ${change.abs().toStringAsFixed(1)}%',
            'Comprueba que no haya faltantes de alimento, problemas de acceso al comedero o bebederos, enfermedad o registros pendientes. Una caída no siempre significa ahorro.',
            Icons.trending_down_rounded,
          ));
        } else {
          recommendations.add(const _Recommendation(
            'Consumo sin variación brusca detectada',
            'Mantén el registro semanal por lote y compara consumo con el peso ganado. La eficiencia se evalúa con alimento consumido dividido entre ganancia de peso, no solo con el gasto total.',
            Icons.check_circle_outline_rounded,
          ));
        }

        if (recentCost > previousCost && previousCost > 0) {
          final costChange = ((recentCost - previousCost) / previousCost) * 100;
          recommendations.add(_Recommendation(
            'El costo de alimento aumentó ${costChange.toStringAsFixed(1)}%',
            'Separa el efecto del precio de compra del aumento en cantidad consumida. Revisa el costo promedio por saco, el desperdicio y si el alimento corresponde a la etapa de crecimiento.',
            Icons.payments_outlined,
          ));
        }
        recommendations.add(const _Recommendation(
          'Inspecciona comederos y desperdicio',
          'Busca alimento en el piso y acumulación en las esquinas. Ajusta el comedero para limitar derrames sin restringir el acceso; revisa también que los bebederos funcionen correctamente.',
          Icons.grass_rounded,
        ));

        return ListView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: const LinearGradient(colors: [_forest, Color(0xFF2C6751)]),
              ),
              child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.auto_awesome_rounded, color: _gold, size: 28),
                SizedBox(height: 12),
                Text('Tu asesor de granja', style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w900)),
                SizedBox(height: 6),
                Text('Analiza tus registros y encuentra señales de gasto o consumo fuera de lo habitual.', style: TextStyle(color: Color(0xFFDCE8E0), height: 1.4)),
              ]),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: _StatCard(label: 'Cerdos activos', value: '$active', icon: Icons.pets_rounded)),
              const SizedBox(width: 10),
              Expanded(child: _StatCard(label: 'Stock de sacos', value: (data['stock_sacks'] as double).toStringAsFixed(2), icon: Icons.inventory_2_outlined)),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _StatCard(label: 'Consumo 7 días', value: data['quantity_unit'] == 'kg' ? '${recentKg.toStringAsFixed(1)} kg' : '${recentSacks.toStringAsFixed(2)} sacos', icon: Icons.grass_rounded)),
              const SizedBox(width: 10),
              Expanded(child: _StatCard(label: 'Costo (moneda original)', value: recentCost.toStringAsFixed(2), icon: Icons.payments_outlined)),
            ]),
            const SizedBox(height: 22),
            const Text('Recomendaciones para tu granja', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            ...recommendations.map((item) => _RecommendationCard(item: item)),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFF173F35).withValues(alpha: .08), borderRadius: BorderRadius.circular(16)),
              child: const Text(
                'Este análisis usa tus registros locales y reglas de manejo respaldadas por fuentes técnicas. Para recomendaciones más precisas, registra entregas, pesos y ventas por lote. No sustituye el diagnóstico de un veterinario ni la formulación de un nutricionista porcino.',
                style: TextStyle(fontSize: 12, height: 1.45),
              ),
            ),
            const SizedBox(height: 22),
            const Text('Biblioteca técnica consultada', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            const _SourceLink(title: 'Iowa State University · Cómo reducir desperdicio de alimento', url: 'https://www.porkgateway.iastate.edu/resource/managing-feed-waste'),
            const _SourceLink(title: 'University of Minnesota · Medición de consumo y crecimiento', url: 'https://extension.umn.edu/agriculture/animals-and-livestock/swine/formulating-farm-specific-swine-diets'),
            const _SourceLink(title: 'Ontario · Ajuste de comederos y presupuesto de alimento', url: 'https://www.ontario.ca/page/providing-feed-and-water-pigs'),
            const _SourceLink(title: 'Kansas State · Alimentación por fases', url: 'https://www.asi.k-state.edu/extension/swine/swinenutritionguide/growfinish/phasefeeding.html'),
          ],
        );
      },
    ),
  );
}

class _Recommendation {
  const _Recommendation(this.title, this.body, this.icon);
  final String title;
  final String body;
  final IconData icon;
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({required this.item});
  final _Recommendation item;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 9),
    child: Padding(
      padding: const EdgeInsets.all(15),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 38, height: 38, decoration: BoxDecoration(color: _gold.withValues(alpha: .18), borderRadius: BorderRadius.circular(12)), child: Icon(item.icon, color: _forest)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(item.title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
          const SizedBox(height: 5),
          Text(item.body, style: const TextStyle(fontSize: 12, height: 1.45, color: Color(0xFF78847D))),
        ])),
      ]),
    ),
  );
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE8E9E3))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: _forest),
      const SizedBox(height: 10),
      Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: _forest)),
      Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF728078))),
    ]),
  );
}

class _SourceLink extends StatelessWidget {
  const _SourceLink({required this.title, required this.url});
  final String title, url;
  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.menu_book_rounded, color: _forest),
    title: Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
    trailing: const Icon(Icons.open_in_new_rounded, size: 16),
    onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
  );
}
