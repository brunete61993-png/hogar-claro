import 'package:flutter_test/flutter_test.dart';
import 'package:hogar_claro/core/money/money.dart';
import 'package:hogar_claro/features/expenses/domain/split.dart';

int _sum(Map<String, int> m) => m.values.fold(0, (a, b) => a + b);

void main() {
  group('SplitCalculator.equal', () {
    test('ejemplo de la especificación: 1.000 entre Bruno y María', () {
      final shares = SplitCalculator.equal(100000, ['bruno', 'maria']);
      expect(shares, {'bruno': 50000, 'maria': 50000});
    });

    test('reparte centésimos sobrantes sin perder dinero', () {
      final shares = SplitCalculator.equal(100, ['c', 'a', 'b']);
      expect(_sum(shares), 100);
      expect(shares, {'a': 34, 'b': 33, 'c': 33}); // determinista por uid
    });

    test('ignora participantes repetidos', () {
      expect(SplitCalculator.equal(1000, ['a', 'a', 'b']), {'a': 500, 'b': 500});
    });

    test('falla sin participantes o con importe no positivo', () {
      expect(() => SplitCalculator.equal(1000, []), throwsA(isA<SplitException>()));
      expect(() => SplitCalculator.equal(0, ['a']), throwsA(isA<SplitException>()));
    });
  });

  group('SplitCalculator.byPercentage', () {
    test('tres tercios suman exacto', () {
      final shares = SplitCalculator.byPercentage(
        100000,
        {'a': 3334, 'b': 3333, 'c': 3333},
      );
      expect(_sum(shares), 100000);
    });

    test('70/30', () {
      expect(
        SplitCalculator.byPercentage(250000, {'a': 7000, 'b': 3000}),
        {'a': 175000, 'b': 75000},
      );
    });

    test('rechaza porcentajes que no suman 100', () {
      expect(
        () => SplitCalculator.byPercentage(1000, {'a': 5000, 'b': 4000}),
        throwsA(isA<SplitException>()),
      );
    });
  });

  group('SplitCalculator.byAmount', () {
    test('acepta importes que cierran', () {
      expect(
        SplitCalculator.byAmount(1000, {'a': 700, 'b': 300, 'c': 0}),
        {'a': 700, 'b': 300},
      );
    });

    test('rechaza importes que no cierran', () {
      expect(
        () => SplitCalculator.byAmount(1000, {'a': 700, 'b': 200}),
        throwsA(isA<SplitException>()),
      );
    });
  });

  group('Money.parse', () {
    test('formatos locales', () {
      expect(Money.parse('1.000'), 100000);
      expect(Money.parse('1000'), 100000);
      expect(Money.parse('1.234,56'), 123456);
      expect(Money.parse('1234,5'), 123450);
      expect(Money.parse('10.50'), 1050);
      expect(Money.parse(r'$ 2.000'), 200000);
    });

    test('rechaza vacíos, cero y más de dos decimales', () {
      expect(Money.parse(''), isNull);
      expect(Money.parse('0'), isNull);
      expect(Money.parse('1,234'), isNull);
    });

    test('ida y vuelta con toInput', () {
      for (final v in [1, 99, 100, 123456, 100000]) {
        expect(Money.parse(Money.toInput(v)), v);
      }
    });
  });
}
