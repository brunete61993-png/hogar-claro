import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/utils/month_key.dart';
import '../domain/expense.dart';

/// Escritura directa a Firestore (no vía Cloud Function) para que la app
/// funcione sin conexión en el supermercado: el SDK encola la escritura y
/// la sincroniza al volver la señal. Las reglas validan estructura y
/// permisos; la función `onExpenseWritten` verifica la suma de partes y
/// mantiene los agregados.
class ExpenseRepository {
  ExpenseRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _col(String hid) =>
      _db.collection(FirestorePaths.expenses(hid));

  /// Gastos del mes, más recientes primero. Índice compuesto:
  /// (monthKey ASC, date DESC) — ver firestore.indexes.json.
  Stream<List<Expense>> watchMonth(
    String hid,
    MonthKey month, {
    int limit = 50,
  }) =>
      _col(hid)
          .where('monthKey', isEqualTo: month.id)
          .orderBy('date', descending: true)
          .limit(limit)
          .snapshots()
          .map((s) => s.docs.map(Expense.fromSnapshot).toList());

  Stream<Expense?> watchOne(String hid, String eid) => _db
      .doc(FirestorePaths.expense(hid, eid))
      .snapshots()
      .map((d) => d.exists ? Expense.fromSnapshot(d) : null);

  /// Guarda y devuelve el id del gasto sin esperar al servidor.
  ///
  /// El Future de Firestore solo completa cuando el servidor confirma, lo
  /// que sin conexión puede tardar horas. La escritura ya está aplicada en
  /// la caché local (y la UI la muestra), así que no se bloquea la pantalla;
  /// un rechazo posterior (p. ej. permisos) se informa por [onFailure].
  String save(
    String hid,
    Expense expense, {
    required String uid,
    void Function(AppException error)? onFailure,
  }) {
    final isNew = expense.id == null;
    final ref = isNew ? _col(hid).doc() : _col(hid).doc(expense.id);
    final data = expense.toFirestore(isNew: isNew, uid: uid);
    final write = isNew ? ref.set(data) : ref.update(data);
    unawaited(
      write.then<void>(
        (_) {},
        onError: (Object e) => onFailure?.call(AppException.from(e)),
      ),
    );
    return ref.id;
  }

  Future<void> delete(String hid, String eid) async {
    try {
      await _db.doc(FirestorePaths.expense(hid, eid)).delete();
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
