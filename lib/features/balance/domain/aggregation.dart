import '../../expenses/domain/expense.dart';
import 'balance.dart';

/// Aporte de un gasto o ingreso a los totales de un mes.
///
/// Cada alta, edición o baja aplica `después − antes` al documento
/// `monthlyStats/{mes}` en el mismo lote atómico que el movimiento. Así el
/// panel lee un documento por mes y todo funciona sin conexión.
class Contribution {
  const Contribution({
    required this.monthKey,
    this.totalMinor = 0,
    this.expenseCount = 0,
    this.byCategory = const {},
    this.byNature = const {},
    this.paidBy = const {},
    this.incomeMinor = 0,
    this.incomeBy = const {},
  });

  final String monthKey;
  final int totalMinor;
  final int expenseCount;
  final Map<String, int> byCategory;

  /// 'fixed' / 'variable' → total.
  final Map<String, int> byNature;
  final Map<String, int> paidBy;
  final int incomeMinor;
  final Map<String, int> incomeBy;

  static Contribution? ofExpense(Expense e) {
    if (e.amountMinor <= 0 || e.paidBy.isEmpty) return null;
    return Contribution(
      monthKey: e.monthKeyForStorage,
      totalMinor: e.amountMinor,
      expenseCount: 1,
      byCategory: {e.categoryId: e.amountMinor},
      byNature: {e.nature.id: e.amountMinor},
      paidBy: {e.paidBy: e.amountMinor},
    );
  }

  static Contribution? ofIncome(Income i) {
    if (i.amountMinor <= 0 || i.memberUid.isEmpty) return null;
    return Contribution(
      monthKey: i.monthKeyForStorage,
      incomeMinor: i.amountMinor,
      incomeBy: {i.memberUid: i.amountMinor},
    );
  }

  Contribution negate() {
    Map<String, int> neg(Map<String, int> m) =>
        m.map((k, v) => MapEntry(k, -v));
    return Contribution(
      monthKey: monthKey,
      totalMinor: -totalMinor,
      expenseCount: -expenseCount,
      byCategory: neg(byCategory),
      byNature: neg(byNature),
      paidBy: neg(paidBy),
      incomeMinor: -incomeMinor,
      incomeBy: neg(incomeBy),
    );
  }

  bool get isEmpty =>
      totalMinor == 0 &&
      expenseCount == 0 &&
      incomeMinor == 0 &&
      [byCategory, byNature, paidBy, incomeBy].every((m) => m.isEmpty);

  /// Combina contribuciones por mes, descartando ceros.
  /// Para una edición: `merge([antes.negate(), después])`.
  static List<Contribution> merge(Iterable<Contribution?> parts) {
    Map<String, int> add(Map<String, int> a, Map<String, int> b) {
      final out = Map<String, int>.of(a);
      b.forEach((k, v) => out[k] = (out[k] ?? 0) + v);
      out.removeWhere((_, v) => v == 0);
      return out;
    }

    final byMonth = <String, Contribution>{};
    for (final c in parts.whereType<Contribution>()) {
      final prev = byMonth[c.monthKey] ?? Contribution(monthKey: c.monthKey);
      byMonth[c.monthKey] = Contribution(
        monthKey: c.monthKey,
        totalMinor: prev.totalMinor + c.totalMinor,
        expenseCount: prev.expenseCount + c.expenseCount,
        byCategory: add(prev.byCategory, c.byCategory),
        byNature: add(prev.byNature, c.byNature),
        paidBy: add(prev.paidBy, c.paidBy),
        incomeMinor: prev.incomeMinor + c.incomeMinor,
        incomeBy: add(prev.incomeBy, c.incomeBy),
      );
    }
    return byMonth.values.where((c) => !c.isEmpty).toList();
  }
}
