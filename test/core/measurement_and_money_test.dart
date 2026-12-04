import 'package:flutter_test/flutter_test.dart';
import 'package:porci_control/core/models/measurement_and_money.dart';

void main() {
  group('Weight conversions', () {
    test('converts pounds to canonical kilograms', () {
      expect(
        MeasurementAndMoney.toKilograms(220.46226218, WeightUnit.pounds),
        closeTo(100, 0.000001),
      );
    });

    test('converts kilograms to pounds', () {
      expect(
        MeasurementAndMoney.fromKilograms(100, WeightUnit.pounds),
        closeTo(220.46226218, 0.000001),
      );
    });

    test('keeps kilograms unchanged', () {
      expect(MeasurementAndMoney.toKilograms(25, WeightUnit.kilograms), 25);
    });
  });

  group('USD and CUP conversions', () {
    test('converts USD to CUP', () {
      expect(
        MeasurementAndMoney.convertCurrency(
          amount: 10,
          from: CurrencyCode.usd,
          to: CurrencyCode.cup,
          cupPerUsd: 980,
        ),
        9800,
      );
    });

    test('converts CUP to USD', () {
      expect(
        MeasurementAndMoney.convertCurrency(
          amount: 9800,
          from: CurrencyCode.cup,
          to: CurrencyCode.usd,
          cupPerUsd: 980,
        ),
        10,
      );
    });
  });
}
