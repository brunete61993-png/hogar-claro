import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/month_key.dart';

/// Pago entre integrantes para saldar deudas ("María le pasó $2.000 a Bruno").
class Settlement {
  const Settlement({
    this.id,
    required this.fromUid,
    required this.toUid,
    required this.amountMinor,
    required this.date,
    this.note,
    this.createdBy,
  });

  factory Settlement.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return Settlement(
      id: doc.id,
      fromUid: d['fromUid'] as String? ?? '',
      toUid: d['toUid'] as String? ?? '',
      amountMinor: (d['amountMinor'] as num?)?.toInt() ?? 0,
      date: (d['date'] as Timestamp?)?.toDate() ?? DateTime.now(),
      note: d['note'] as String?,
      createdBy: d['createdBy'] as String?,
    );
  }

  final String? id;
  final String fromUid;
  final String toUid;
  final int amountMinor;
  final DateTime date;
  final String? note;
  final String? createdBy;

  /// Mes con el que se guarda y se suma a los totales.
  String get monthKeyForStorage => MonthKey.fromDate(date).id;

  Map<String, dynamic> toFirestore(String uid) {
    // Mediodía local, igual que en los gastos (ver Expense.toFirestore).
    final day = DateTime(date.year, date.month, date.day, 12);
    return {
        'fromUid': fromUid,
        'toUid': toUid,
        'amountMinor': amountMinor,
        'date': Timestamp.fromDate(day),
        'monthKey': MonthKey.fromDate(day).id,
        'note': (note?.trim().isEmpty ?? true) ? null : note!.trim(),
        'createdBy': uid,
        'createdAt': FieldValue.serverTimestamp(),
      };
  }
}

/// Resumen mensual mantenido por la Cloud Function `onExpenseWritten`.
/// Leer un documento por mes en lugar de cientos de gastos reduce el
/// costo del panel de forma drástica.
class MonthlyStats {
  const MonthlyStats({
    required this.month,
    required this.totalMinor,
    required this.expenseCount,
    required this.byCategory,
    required this.paidBy,
    required this.consumedBy,
    required this.net,
  });

  factory MonthlyStats.empty(MonthKey month) => MonthlyStats(
        month: month,
        totalMinor: 0,
        expenseCount: 0,
        byCategory: const {},
        paidBy: const {},
        consumedBy: const {},
        net: const {},
      );

  factory MonthlyStats.fromSnapshot(
    MonthKey month,
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data();
    if (d == null) return MonthlyStats.empty(month);
    return MonthlyStats(
      month: month,
      totalMinor: (d['totalMinor'] as num?)?.toInt() ?? 0,
      expenseCount: (d['expenseCount'] as num?)?.toInt() ?? 0,
      byCategory: _intMap(d['byCategory']),
      paidBy: _intMap(d['paidBy']),
      consumedBy: _intMap(d['consumedBy']),
      net: _intMap(d['net']),
    );
  }

  final MonthKey month;

  /// Gasto total del hogar en el mes.
  final int totalMinor;
  final int expenseCount;

  /// categoría → total.
  final Map<String, int> byCategory;

  /// uid → cuánto aportó (pagó de su bolsillo).
  final Map<String, int> paidBy;

  /// uid → cuánto le correspondía (su parte de los gastos).
  final Map<String, int> consumedBy;

  /// uid → saldo del mes incluyendo pagos entre integrantes.
  /// Positivo: le deben. Negativo: debe.
  final Map<String, int> net;

  static Map<String, int> _intMap(Object? raw) => raw is Map
      ? raw.map((k, v) => MapEntry(k as String, (v as num).toInt()))
      : const {};
}

/// Una transferencia sugerida para saldar cuentas.
class Debt {
  const Debt({required this.from, required this.to, required this.amountMinor});

  final String from;
  final String to;
  final int amountMinor;

  @override
  bool operator ==(Object other) =>
      other is Debt &&
      other.from == from &&
      other.to == to &&
      other.amountMinor == amountMinor;

  @override
  int get hashCode => Object.hash(from, to, amountMinor);

  @override
  String toString() => 'Debt($from → $to: $amountMinor)';
}

/// Motor de balances. La misma lógica existe en
/// `functions/src/shared/balance.ts`; los tests de ambos lados usan los
/// mismos casos.
abstract final class BalanceEngine {
  /// Convierte saldos netos en la menor cantidad práctica de transferencias
  /// (algoritmo voraz: el mayor deudor le paga al mayor acreedor). Para
  /// hogares (≤ 20 integrantes) el resultado es óptimo o casi óptimo y
  /// siempre salda todo con a lo sumo n-1 transferencias.
  static List<Debt> simplify(Map<String, int> net) {
    final creditors = <_Entry>[];
    final debtors = <_Entry>[];
    net.forEach((uid, value) {
      if (value > 0) creditors.add(_Entry(uid, value));
      if (value < 0) debtors.add(_Entry(uid, -value));
    });
    int byAmount(_Entry a, _Entry b) {
      final cmp = b.amount.compareTo(a.amount);
      return cmp != 0 ? cmp : a.uid.compareTo(b.uid);
    }

    creditors.sort(byAmount);
    debtors.sort(byAmount);

    final result = <Debt>[];
    var c = 0;
    var d = 0;
    while (c < creditors.length && d < debtors.length) {
      final pay = creditors[c].amount < debtors[d].amount
          ? creditors[c].amount
          : debtors[d].amount;
      result.add(Debt(from: debtors[d].uid, to: creditors[c].uid, amountMinor: pay));
      creditors[c].amount -= pay;
      debtors[d].amount -= pay;
      if (creditors[c].amount == 0) c++;
      if (debtors[d].amount == 0) d++;
    }
    return result;
  }
}

class _Entry {
  _Entry(this.uid, this.amount);
  final String uid;
  int amount;
}
