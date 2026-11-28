import 'package:flutter_test/flutter_test.dart';
import 'package:hogar_claro/features/balance/domain/aggregation.dart';
import 'package:hogar_claro/features/balance/domain/balance.dart';
import 'package:hogar_claro/features/expenses/domain/expense.dart';
import 'package:hogar_claro/features/expenses/domain/expense_category.dart';
import 'package:hogar_claro/features/expenses/domain/split.dart';

Expense _expense({
  int amount = 100000,
  String paidBy = 'bruno',
  Map<String, int> shares = const {'bruno': 50000, 'maria': 50000},
  DateTime? date,
}) =>
    Expense(
      description: 'Súper',
      category: ExpenseCategory.supermarket,
      amountMinor: amount,
      currency: 'UYU',
      date: date ?? DateTime(2026, 11, 10),
      kind: ExpenseKind.shared,
      splitMode: SplitMode.equal,
      purchasedBy: paidBy,
      paidBy: paidBy,
      shares: shares,
    );

void main() {
  test('ejemplo de la especificación: \$1.000 entre Bruno y María', () {
    final c = Contribution.ofExpense(_expense())!;
    expect(c.net, {'bruno': 50000, 'maria': -50000});
    expect(c.paidBy, {'bruno': 100000});
    expect(c.consumedBy, {'bruno': 50000, 'maria': 50000});
  });

  test('Bruno aportó 12.000 y María 8.000 → María le debe 2.000', () {
    final month = Contribution.merge([
      Contribution.ofExpense(
        _expense(amount: 1200000, shares: {'bruno': 600000, 'maria': 600000}),
      ),
      Contribution.ofExpense(
        _expense(
          amount: 800000,
          paidBy: 'maria',
          shares: {'bruno': 400000, 'maria': 400000},
        ),
      ),
    ]).single;
    expect(month.totalMinor, 2000000);
    expect(month.paidBy, {'bruno': 1200000, 'maria': 800000});
    expect(
      BalanceEngine.simplify(month.net),
      [const Debt(from: 'maria', to: 'bruno', amountMinor: 200000)],
    );
  });

  test('editar aplica después − antes', () {
    final before = _expense();
    final after = _expense(amount: 120000, shares: {'bruno': 60000, 'maria': 60000});
    final delta = Contribution.merge([
      Contribution.ofExpense(before)?.negate(),
      Contribution.ofExpense(after),
    ]).single;
    expect(delta.totalMinor, 20000);
    expect(delta.expenseCount, 0);
    expect(delta.net, {'bruno': 10000, 'maria': -10000});
  });

  test('cambiar la fecha a otro mes mueve el gasto entre meses', () {
    final deltas = Contribution.merge([
      Contribution.ofExpense(_expense())?.negate(),
      Contribution.ofExpense(_expense(date: DateTime(2026, 12, 2))),
    ]);
    final byMonth = {for (final d in deltas) d.monthKey: d.totalMinor};
    expect(byMonth, {'2026-11': -100000, '2026-12': 100000});
  });

  test('un pago entre integrantes salda la deuda', () {
    final total = Contribution.merge([
      Contribution.ofExpense(_expense()),
      Contribution.ofSettlement(
        Settlement(
          fromUid: 'maria',
          toUid: 'bruno',
          amountMinor: 50000,
          date: DateTime(2026, 11, 20),
        ),
      ),
    ]).single;
    expect(total.net, isEmpty);
  });

  test('borrar un gasto deja todo en cero', () {
    final e = _expense();
    expect(
      Contribution.merge([
        Contribution.ofExpense(e),
        Contribution.ofExpense(e)?.negate(),
      ]),
      isEmpty,
    );
  });

  test('gasto inconsistente no aporta', () {
    expect(Contribution.ofExpense(_expense(shares: {'bruno': 1})), isNull);
  });
}
