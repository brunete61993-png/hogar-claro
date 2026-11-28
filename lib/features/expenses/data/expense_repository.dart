import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/utils/month_key.dart';
import '../../balance/data/totals_writer.dart';
import '../../balance/domain/aggregation.dart';
import '../domain/expense.dart';

/// Gastos del hogar. Cada escritura va en un lote atómico junto con los
/// totales del mes y el saldo acumulado, y no espera al servidor: sin
/// conexión (en el súper) se guarda igual y se sincroniza después.
class ExpenseRepository {
  ExpenseRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection(FirestorePaths.expenses);

  /// Gastos del mes, más recientes primero. Se filtra solo por igualdad
  /// (no requiere índices compuestos) y se ordena en el dispositivo: un
  /// hogar de dos personas tiene a lo sumo unos cientos por mes.
  Stream<List<Expense>> watchMonth(MonthKey month) => _col
      .where('monthKey', isEqualTo: month.id)
      .snapshots()
      .map(
        (s) => s.docs.map(Expense.fromSnapshot).toList()
          ..sort((a, b) {
            final byDate = b.date.compareTo(a.date);
            if (byDate != 0) return byDate;
            return (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0));
          }),
      );

  Stream<Expense?> watchOne(String eid) => _db
      .doc(FirestorePaths.expense(eid))
      .snapshots()
      .map((d) => d.exists ? Expense.fromSnapshot(d) : null);

  /// Guarda [expense]. Si es una edición, [previous] es la versión
  /// anterior (para descontar su aporte a los totales).
  String save(
    Expense expense, {
    Expense? previous,
    required String uid,
    void Function(AppException error)? onFailure,
  }) {
    final isNew = expense.id == null;
    final ref = isNew ? _col.doc() : _col.doc(expense.id);
    final batch = _db.batch();
    final data = expense.toFirestore(isNew: isNew, uid: uid);
    if (isNew) {
      batch.set(ref, data);
    } else {
      batch.update(ref, data);
    }
    addTotalsToBatch(
      _db,
      batch,
      Contribution.merge([
        if (previous != null) Contribution.ofExpense(previous)?.negate(),
        Contribution.ofExpense(expense),
      ]),
    );
    _commit(batch, onFailure);
    return ref.id;
  }

  void delete(Expense expense, {void Function(AppException error)? onFailure}) {
    final batch = _db.batch()..delete(_col.doc(expense.id));
    addTotalsToBatch(
      _db,
      batch,
      Contribution.merge([Contribution.ofExpense(expense)?.negate()]),
    );
    _commit(batch, onFailure);
  }

  /// El Future de un lote solo completa cuando confirma el servidor (sin
  /// conexión puede tardar horas); la caché local ya tiene el cambio, así
  /// que no se espera.
  void _commit(WriteBatch batch, void Function(AppException)? onFailure) {
    unawaited(
      batch.commit().then<void>(
            (_) {},
            onError: (Object e) => onFailure?.call(AppException.from(e)),
          ),
    );
  }
}
