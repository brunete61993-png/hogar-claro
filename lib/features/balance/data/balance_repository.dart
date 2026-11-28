import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/utils/month_key.dart';
import '../domain/aggregation.dart';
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

  void _commit(WriteBatch batch, void Function(AppException)? onFailure) {
    unawaited(
      batch.commit().then<void>(
            (_) {},
            onError: (Object e) => onFailure?.call(AppException.from(e)),
          ),
    );
  }
}
