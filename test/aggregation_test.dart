import 'package:flutter_test/flutter_test.dart';
import 'package:hogar_claro/core/utils/month_key.dart';
import 'package:hogar_claro/features/balance/domain/aggregation.dart';
import 'package:hogar_claro/features/balance/domain/balance.dart';
import 'package:hogar_claro/features/expenses/domain/expense.dart';
import 'package:hogar_claro/features/expenses/domain/expense_nature.dart';
import 'package:hogar_claro/features/expenses/domain/split.dart';

Expense _expense({
  int amount = 100000,
  String paidBy = 'bruno',
  DateTime? date,
  String category = 'supermarket',
  ExpenseNature nature = ExpenseNature.variable,
}) =>
    Expense(
      description: 'Súper',
      categoryId: category,
      nature: nature,
      amountMinor: amount,
      currency: 'UYU',
      date: date ?? DateTime(2026, 11, 10),
      kind: ExpenseKind.family,
      splitMode: SplitMode.equal,
      purchasedBy: paidBy,
      paidBy: paidBy,
      shares: SplitCalculator.equal(amount, ['bruno', 'maria']),
    );

Income _income({int amount = 4500000, String member = 'bruno', DateTime? date}) =>
    Income(
      description: 'Sueldo',
      type: IncomeType.salary,
      amountMinor: amount,
      memberUid: member,
      date: date ?? DateTime(2026, 11, 1),
    );

MonthlyStats _stats(Contribution c) => MonthlyStats(
      month: MonthKey.parse(c.monthKey),
      totalMinor: c.totalMinor,
      expenseCount: c.expenseCount,
      byCategory: c.byCategory,
      byNature: c.byNature,
      paidBy: c.paidBy,
      incomeMinor: c.incomeMinor,
      incomeBy: c.incomeBy,
    );

void main() {
  test('balance del mes: sueldos menos gastos', () {
    final month = Contribution.merge([
      Contribution.ofIncome(_income(amount: 4500000)),
      Contribution.ofIncome(_income(amount: 3500000, member: 'maria')),
      Contribution.ofExpense(_expense(amount: 1200000)),
      Contribution.ofExpense(_expense(amount: 800000, paidBy: 'maria')),
    ]).single;
    final stats = _stats(month);

    expect(stats.incomeMinor, 8000000); // $80.000
    expect(stats.totalMinor, 2000000); // $20.000
    expect(stats.balanceMinor, 6000000); // les quedan $60.000
    expect(stats.savingsRate, 75);
    expect(stats.incomeBy, {'bruno': 4500000, 'maria': 3500000});
    expect(stats.paidBy, {'bruno': 1200000, 'maria': 800000});
  });

  test('gastar más de lo que entra da saldo negativo', () {
    final stats = _stats(
      Contribution.merge([
        Contribution.ofIncome(_income(amount: 1000000)),
        Contribution.ofExpense(_expense(amount: 1500000)),
      ]).single,
    );
    expect(stats.balanceMinor, -500000);
    expect(stats.savingsRate, -50);
  });

  test('editar un ingreso aplica después − antes', () {
    final delta = Contribution.merge([
      Contribution.ofIncome(_income(amount: 4500000))?.negate(),
      Contribution.ofIncome(_income(amount: 4700000)),
    ]).single;
    expect(delta.incomeMinor, 200000);
    expect(delta.incomeBy, {'bruno': 200000});
    expect(delta.totalMinor, 0);
  });

  test('editar un gasto: cambio de importe y de categoría', () {
    final delta = Contribution.merge([
      Contribution.ofExpense(_expense())?.negate(),
      Contribution.ofExpense(
        _expense(amount: 120000, category: 'home'),
      ),
    ]).single;
    expect(delta.totalMinor, 20000);
    expect(delta.expenseCount, 0);
    expect(delta.byCategory, {'supermarket': -100000, 'home': 120000});
  });

  test('cambiar la fecha a otro mes mueve el gasto entre meses', () {
    final deltas = Contribution.merge([
      Contribution.ofExpense(_expense())?.negate(),
      Contribution.ofExpense(_expense(date: DateTime(2026, 12, 2))),
    ]);
    final byMonth = {for (final d in deltas) d.monthKey: d.totalMinor};
    expect(byMonth, {'2026-11': -100000, '2026-12': 100000});
  });

  test('borrar deja todo en cero', () {
    final i = _income();
    expect(
      Contribution.merge([
        Contribution.ofIncome(i),
        Contribution.ofIncome(i)?.negate(),
      ]),
      isEmpty,
    );
  });

  test('repetir un sueldo en el mes siguiente respeta el día', () {
    final copy = _income(date: DateTime(2026, 1, 31)).copyToMonth(const MonthKey(2026, 2));
    expect(copy.date, DateTime(2026, 2, 28));
    expect(copy.id, isNull);
    expect(copy.amountMinor, 4500000);
  });

  test('detecta totales desfasados (detalle por persona borrado)', () {
    final ok = _stats(
      Contribution.merge([
        Contribution.ofIncome(_income()),
        Contribution.ofExpense(_expense()),
      ]).single,
    );
    expect(ok.isInconsistent, isFalse);

    final broken = MonthlyStats(
      month: ok.month,
      totalMinor: ok.totalMinor,
      expenseCount: ok.expenseCount,
      byCategory: ok.byCategory,
      byNature: ok.byNature,
      paidBy: ok.paidBy,
      incomeMinor: ok.incomeMinor,
      incomeBy: const {}, // lo que dejaba la versión 1.0.9
    );
    expect(broken.isInconsistent, isTrue);
  });

  test('separa gastos fijos y variables', () {
    final stats = _stats(
      Contribution.merge([
        Contribution.ofExpense(
          _expense(amount: 2500000, category: 'rent', nature: ExpenseNature.fixed),
        ),
        Contribution.ofExpense(_expense(amount: 800000)),
        Contribution.ofExpense(_expense(amount: 200000)),
      ]).single,
    );
    expect(stats.fixedMinor, 2500000);
    expect(stats.variableMinor, 1000000);
    expect(stats.isInconsistent, isFalse);
  });

  test('cambiar de variable a fijo mueve el importe', () {
    final delta = Contribution.merge([
      Contribution.ofExpense(_expense())?.negate(),
      Contribution.ofExpense(_expense(nature: ExpenseNature.fixed)),
    ]).single;
    expect(delta.byNature, {'variable': -100000, 'fixed': 100000});
    expect(delta.totalMinor, 0);
  });

  test('sugerencia por categoría', () {
    expect(ExpenseNature.suggestedFor('rent'), ExpenseNature.fixed);
    expect(ExpenseNature.suggestedFor('utilities'), ExpenseNature.fixed);
    expect(ExpenseNature.suggestedFor('supermarket'), ExpenseNature.variable);
  });
}
