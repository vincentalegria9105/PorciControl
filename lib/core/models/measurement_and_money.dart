enum WeightUnit { kilograms, pounds }

enum CurrencyCode { usd, cup }

class MeasurementAndMoney {
  static const double poundsPerKilogram = 2.2046226218;

  /// All animal and feed weights are stored canonically in kilograms.
  static double toKilograms(double value, WeightUnit unit) {
    return unit == WeightUnit.kilograms ? value : value / poundsPerKilogram;
  }

  static double fromKilograms(double kilograms, WeightUnit unit) {
    return unit == WeightUnit.kilograms ? kilograms : kilograms * poundsPerKilogram;
  }

  /// Exchange rate means how many CUP equal 1 USD.
  static double convertCurrency({
    required double amount,
    required CurrencyCode from,
    required CurrencyCode to,
    required double cupPerUsd,
  }) {
    if (cupPerUsd <= 0) {
      throw ArgumentError.value(cupPerUsd, 'cupPerUsd', 'La tasa debe ser mayor que cero.');
    }
    if (from == to) return amount;
    return from == CurrencyCode.usd ? amount * cupPerUsd : amount / cupPerUsd;
  }
}
