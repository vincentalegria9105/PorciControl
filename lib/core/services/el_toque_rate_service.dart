import 'dart:convert';

import 'package:http/http.dart' as http;

class ElToqueRate {
  const ElToqueRate({
    required this.cupPerUsd,
    required this.fetchedAt,
    this.source = 'elTOQUE',
  });

  final double cupPerUsd;
  final DateTime fetchedAt;
  final String source;
}

class ElToqueRateService {
  static final Uri _endpoint = Uri.parse('https://tasas.eltoque.com/v1/trmi');

  Future<ElToqueRate> fetchUsdCup(String token) async {
    if (token.trim().isEmpty) {
      throw const ElToqueRateException('Falta el token de acceso de la API de elTOQUE.');
    }

    final response = await http.get(
      _endpoint,
      headers: {
        'Authorization': 'Bearer ${token.trim()}',
        'Accept': 'application/json',
      },
    ).timeout(const Duration(seconds: 20));

    if (response.statusCode == 401 || response.statusCode == 422) {
      throw const ElToqueRateException('El token de elTOQUE no es válido o no está autorizado.');
    }
    if (response.statusCode == 429) {
      throw const ElToqueRateException('elTOQUE limitó temporalmente las consultas. Inténtalo más tarde.');
    }
    if (response.statusCode != 200) {
      throw ElToqueRateException('No se pudo consultar elTOQUE (HTTP ${response.statusCode}).');
    }

    final decoded = jsonDecode(response.body);
    final rate = _findUsdRate(decoded);
    if (rate == null || !rate.isFinite || rate <= 0) {
      throw const ElToqueRateException('La respuesta de elTOQUE no contiene una tasa USD/CUP reconocible.');
    }
    return ElToqueRate(cupPerUsd: rate, fetchedAt: DateTime.now());
  }

  double? _findUsdRate(dynamic value) {
    if (value is Map) {
      final map = Map<String, dynamic>.from(value);
      final code = (map['currency'] ?? map['code'] ?? map['moneda'] ?? map['symbol'] ?? '')
          .toString()
          .toUpperCase();
      if (code == 'USD' || code == 'USDT') {
        for (final key in ['median', 'mediana', 'rate', 'value', 'valor', 'cup']) {
          final parsed = _number(map[key]);
          if (parsed != null && parsed > 0) return parsed;
        }
      }
      for (final entry in map.entries) {
        if (entry.key.toUpperCase() == 'USD') {
          final direct = _number(entry.value);
          if (direct != null && direct > 0) return direct;
        }
        final nested = _findUsdRate(entry.value);
        if (nested != null) return nested;
      }
    } else if (value is List) {
      for (final item in value) {
        final nested = _findUsdRate(item);
        if (nested != null) return nested;
      }
    }
    return null;
  }

  double? _number(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.replaceAll(',', '.'));
    return null;
  }
}

class ElToqueRateException implements Exception {
  const ElToqueRateException(this.message);
  final String message;

  @override
  String toString() => message;
}
