// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:sqflite/sqflite.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/database/app_database.dart';

const Color _forest = Color(0xFF173F35);
const Color _gold = Color(0xFFE3BD70);

class AiScreen extends StatefulWidget {
  const AiScreen({super.key, required this.refreshToken});
  final int refreshToken;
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
  void didUpdateWidget(covariant AiScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) _refresh();
  }

  @override
  void dispose() {
    _connectionSubscription?.cancel();
    super.dispose();
  }

  void _refresh() => setState(() => _analysis = _analyze());

  Future<Map<String, Object?>> _loadCachedAnalysis() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('app_settings', where: 'key = ?', whereArgs: ['ai_last_analysis'], limit: 1);
    if (rows.isEmpty) throw StateError('No hay un análisis guardado todavía.');
    final decoded = jsonDecode(rows.first['value'] as String) as Map<String, dynamic>;
    return {
      ...decoded,
      'cached': true,
      'updated_at': rows.first['updated_at']?.toString() ?? '',
    };
  }

  Future<Map<String, Object?>> _analyze() async {
    try {
    final db = await AppDatabase.instance.database;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 7));
    final previousStart = start.subtract(const Duration(days: 7));

    final movements = await db.query(
      'feed_movements',
      where: "movement_type IN ('consumption', 'purchase') AND occurred_at >= ?",
      whereArgs: [previousStart.toIso8601String()],
      orderBy: 'occurred_at DESC',
    );

    double recentKg = 0, previousKg = 0, recentSacks = 0, previousSacks = 0;
    double recentCost = 0, previousCost = 0;
    for (final row in movements) {
      final date = DateTime.tryParse(row['occurred_at']?.toString() ?? '');
      if (date == null) continue;
      final type = row['movement_type']?.toString() ?? '';
      final cost = double.tryParse(row['total_cost']?.toString() ?? '')?.abs() ?? 0;
      if (type == 'purchase') {
        if (!date.isBefore(start)) { recentCost += cost; } else { previousCost += cost; }
        continue;
      }
      final kg = double.tryParse(row['quantity_kg']?.toString() ?? '')?.abs() ?? 0;
      final sacks = double.tryParse(row['quantity_sacks']?.toString() ?? '')?.abs() ?? 0;
      if (!date.isBefore(start)) { recentKg += kg; recentSacks += sacks; }
      else { previousKg += kg; previousSacks += sacks; }
    }

    final hasFeedData = movements.isNotEmpty;
    final compareKg = recentKg > 0 || previousKg > 0;
    final recentQuantity = compareKg ? recentKg : recentSacks;
    final previousQuantity = compareKg ? previousKg : previousSacks;
    final change = previousQuantity > 0 ? ((recentQuantity - previousQuantity) / previousQuantity) * 100 : null;

    final result = <String, Object?>{
      'recent_kg': recentKg,
      'previous_kg': previousKg,
      'recent_sacks': recentSacks,
      'quantity_unit': recentKg > 0 || previousKg > 0 ? 'kg' : 'sacos',
      'previous_sacks': previousSacks,
      'recent_cost': recentCost,
      'previous_cost': previousCost,
      'change': change,
      'has_data': hasFeedData,
      'period_start': start.toIso8601String(),
      'period_end': now.toIso8601String(),
    };
    final updatedAt = DateTime.now().toIso8601String();
    await db.insert('app_settings', {
      'key': 'ai_last_analysis',
      'value': jsonEncode(result),
      'updated_at': updatedAt,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return {...result, 'cached': false, 'updated_at': updatedAt};
    } catch (_) {
      return _loadCachedAnalysis();
    }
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
        final change = data['change'] as double?;
        final recentKg = data['recent_kg'] as double;
        final previousKg = data['previous_kg'] as double;
        final recentSacks = data['recent_sacks'] as double;
        final recentCost = data['recent_cost'] as double;
        final previousCost = data['previous_cost'] as double;
        final hasData = data['has_data'] as bool;
        final updatedAt = DateTime.tryParse(data['updated_at']?.toString() ?? '');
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
            const SizedBox(height: 10),
            Text(
              data['cached'] == true
                  ? 'Sin conexión o sin acceso a los registros: mostrando el último análisis guardado.'
                  : 'Análisis local actualizado automáticamente.',
              style: TextStyle(fontSize: 12, color: data['cached'] == true ? Colors.orange.shade800 : Colors.green.shade800, fontWeight: FontWeight.w600),
            ),
            if (updatedAt != null)
              Text('Última actualización: ${updatedAt.toLocal().toString().substring(0, 16)}',
                style: const TextStyle(fontSize: 11, color: Colors.grey)),
            const SizedBox(height: 16),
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
