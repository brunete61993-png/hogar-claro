import 'package:flutter_test/flutter_test.dart';
import 'package:hogar_claro/features/balance/domain/balance.dart';

void main() {
  group('BalanceEngine.simplify', () {
    test('ejemplo de la especificación: Bruno aportó 12.000, María 8.000', () {
      // Gastos compartidos 50/50 por 20.000: a cada uno le tocan 10.000.
      // Bruno: +12.000 − 10.000 = +2.000; María: +8.000 − 10.000 = −2.000.
      final debts = BalanceEngine.simplify({
        'bruno': 200000,
        'maria': -200000,
      });
      expect(debts, [const Debt(from: 'maria', to: 'bruno', amountMinor: 200000)]);
    });

    test('todos al día → sin transferencias', () {
      expect(BalanceEngine.simplify({'a': 0, 'b': 0}), isEmpty);
      expect(BalanceEngine.simplify({}), isEmpty);
    });

    test('tres personas: a lo sumo n-1 transferencias y salda todo', () {
      final net = {'a': 6000, 'b': -2000, 'c': -4000};
      final debts = BalanceEngine.simplify(net);
      expect(debts.length, lessThanOrEqualTo(2));

      final after = Map.of(net);
      for (final d in debts) {
        after[d.from] = after[d.from]! + d.amountMinor;
        after[d.to] = after[d.to]! - d.amountMinor;
      }
      expect(after.values.every((v) => v == 0), isTrue);
    });

    test('es determinista ante empates', () {
      final net = {'x': 500, 'y': 500, 'z': -1000};
      expect(BalanceEngine.simplify(net), BalanceEngine.simplify(Map.of(net)));
    });
  });
}
