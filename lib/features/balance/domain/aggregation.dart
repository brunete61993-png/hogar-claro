import '../../expenses/domain/expense.dart';
import 'balance.dart';

/// Aporte de un gasto o pago a los totales de un mes.
///
/// Cada alta, edición o baja aplica `después − antes` a los documentos
/// `monthlyStats/{mes}` y `ledger/state`, en el mismo lote atómico que el
/// gasto. Así el panel lee un documento por mes en lugar de todos los
/// gastos, y funciona sin conexión.
class Contribution {
  const Contribution({
    required this.monthKey,
    this.totalMinor = 0,
    this.expenseCount = 0,
    this.byCategory = const {},
    this.paidBy = const {},
    this.consumedBy = const {},
    this.net = const {},
  });

  final String monthKey;
  final int totalMinor;
  final int expenseCount;
  final Map<String, int> byCategory;
  final Map<String, int> paidBy;
  final Map<String, int> consumedBy;

  /// Positivo: le deben. Negativo: debe.
  final Map<String, int> net;

  /// null si el gasto es inconsistente (no debería ocurrir: el formulario
  /// valida). Se descarta para no corromper los totales.
  static Contribution? ofExpense(Expense e) {
    final sum = e.shares.values.fold<int>(0, (a, b) => a + b);
    if (e.amountMinor <= 0 || sum != e.amountMinor || e.paidBy.isEmpty) {
      return null;
    }
    final net = <String, int>{};
    e.shares.forEach((uid, share) => net[uid] = (net[uid] ?? 0) - share);
    net[e.paidBy] = (net[e.paidBy] ?? 0) + e.amountMinor;
    return Contribution(
      monthKey: e.monthKeyForStorage,
      totalMinor: e.amountMinor,
      expenseCount: 1,
      byCategory: {e.category.id: e.amountMinor},
      paidBy: {e.paidBy: e.amountMinor},
      consumedBy: Map.of(e.shares),
      net: net,
    );
  }

  /// Quien paga reduce su deuda; quien cobra reduce su crédito.
  static Contribution? ofSettlement(Settlement s) {
    if (s.amountMinor <= 0 || s.fromUid == s.toUid) return null;
    return Contribution(
      monthKey: s.monthKeyForStorage,
      net: {s.fromUid: s.amountMinor, s.toUid: -s.amountMinor},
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
      paidBy: neg(paidBy),
      consumedBy: neg(consumedBy),
      net: neg(net),
    );
  }

  bool get isEmpty =>
      totalMinor == 0 &&
      expenseCount == 0 &&
      [byCategory, paidBy, consumedBy, net].every((m) => m.isEmpty);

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
        paidBy: add(prev.paidBy, c.paidBy),
        consumedBy: add(prev.consumedBy, c.consumedBy),
        net: add(prev.net, c.net),
      );
    }
    return byMonth.values.where((c) => !c.isEmpty).toList();
  }
}
