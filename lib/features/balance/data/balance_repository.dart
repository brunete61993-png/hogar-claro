import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/utils/month_key.dart';
import '../domain/aggregation.dart';
import '../../expenses/domain/expense.dart';
import '../domain/balance.dart';
import 'totals_writer.dart';

class BalanceRepository {
  BalanceRepository(this._db);

  final FirebaseFirestore _db;

  Stream<MonthlyStats> watchMonth(MonthKey month) => _db
      .doc(FirestorePaths.stats(month.id))
      .snapshots()
      .map((d) => MonthlyStats.fromSnapshot(month, d));

  /// Últimos [count] meses terminando en [last], del más viejo al más nuevo.
  /// Una sola consulta por rango de id de documento.
  Stream<List<MonthlyStats>> watchTrend(MonthKey last, {int count = 6}) {
    var first = last;
    for (var i = 1; i < count; i++) {
      first = first.previous;
    }
    final months = <MonthKey>[];
    for (var m = first; m.compareTo(last) <= 0; m = m.next) {
      months.add(m);
    }
    return _db
        .collection(FirestorePaths.monthlyStats)
        .where(FieldPath.documentId, isGreaterThanOrEqualTo: first.id)
        .where(FieldPath.documentId, isLessThanOrEqualTo: last.id)
        .snapshots()
        .map((snap) {
      final byId = {for (final d in snap.docs) d.id: d};
      return [
        for (final m in months)
          byId[m.id] == null
              ? MonthlyStats.empty(m)
              : MonthlyStats.fromSnapshot(m, byId[m.id]!),
      ];
    });
  }

  /// Ingresos del mes, más recientes primero (orden en el dispositivo
  /// para no requerir índices compuestos).
  Stream<List<Income>> watchIncomes(MonthKey month) => _db
      .collection(FirestorePaths.incomes)
      .where('monthKey', isEqualTo: month.id)
      .snapshots()
      .map(
        (s) => s.docs.map(Income.fromSnapshot).toList()
          ..sort((a, b) => b.date.compareTo(a.date)),
      );

  /// Guarda un ingreso. En una edición, [previous] es la versión anterior
  /// (para descontar su aporte a los totales).
  void saveIncome(
    Income income, {
    Income? previous,
    required String uid,
    void Function(AppException error)? onFailure,
  }) {
    final isNew = income.id == null;
    final col = _db.collection(FirestorePaths.incomes);
    final ref = isNew ? col.doc() : col.doc(income.id);
    final batch = _db.batch();
    final data = income.toFirestore(isNew: isNew, uid: uid);
    if (isNew) {
      batch.set(ref, data);
    } else {
      batch.update(ref, data);
    }
    addTotalsToBatch(
      _db,
      batch,
      Contribution.merge([
        if (previous != null) Contribution.ofIncome(previous)?.negate(),
        Contribution.ofIncome(income),
      ]),
    );
    _commit(batch, onFailure);
  }

  void deleteIncome(
    Income income, {
    void Function(AppException error)? onFailure,
  }) {
    final batch = _db.batch()..delete(_db.doc(FirestorePaths.income(income.id!)));
    addTotalsToBatch(
      _db,
      batch,
      Contribution.merge([Contribution.ofIncome(income)?.negate()]),
    );
    _commit(batch, onFailure);
  }

  /// Rehace los totales de [month] sumando de nuevo todos sus gastos e
  /// ingresos. Corrige totales desfasados (p. ej. por una versión anterior
  /// de la app).
  Future<void> recomputeMonth(MonthKey month) async {
    try {
      final expenses = await _db
          .collection(FirestorePaths.expenses)
          .where('monthKey', isEqualTo: month.id)
          .get();
      final incomes = await _db
          .collection(FirestorePaths.incomes)
          .where('monthKey', isEqualTo: month.id)
          .get();
      final total = Contribution.merge([
        for (final d in expenses.docs)
          Contribution.ofExpense(Expense.fromSnapshot(d)),
        for (final d in incomes.docs)
          Contribution.ofIncome(Income.fromSnapshot(d)),
      ]).where((c) => c.monthKey == month.id).firstOrNull;
      // Sin merge: reemplaza el documento completo.
      await _db.doc(FirestorePaths.stats(month.id)).set({
        'totalMinor': total?.totalMinor ?? 0,
        'expenseCount': total?.expenseCount ?? 0,
        'byCategory': total?.byCategory ?? const <String, int>{},
        'byNature': total?.byNature ?? const <String, int>{},
        'paidBy': total?.paidBy ?? const <String, int>{},
        'incomeMinor': total?.incomeMinor ?? 0,
        'incomeBy': total?.incomeBy ?? const <String, int>{},
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      throw AppException.from(e);
    }
  }

  void _commit(WriteBatch batch, void Function(AppException)? onFailure) {
    unawaited(
      batch.commit().then<void>(
            (_) {},
            onError: (Object e) => onFailure?.call(AppException.from(e)),
          ),
    );
  }
}
