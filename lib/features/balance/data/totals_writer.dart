import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/firebase/firestore_paths.dart';
import '../domain/aggregation.dart';

/// Agrega a un [WriteBatch] los incrementos de los totales mensuales.
/// `FieldValue.increment` es atómico en el servidor: si los dos cargan
/// movimientos a la vez (incluso sin conexión), ninguna suma se pierde.
///
/// Importante: con `merge: true`, un mapa vacío REEMPLAZA el campo
/// existente (p. ej. guardar un ingreso borraría `byCategory`). Por eso
/// solo se escriben los campos que cambian.
void addTotalsToBatch(
  FirebaseFirestore db,
  WriteBatch batch,
  List<Contribution> deltas,
) {
  Map<String, Object> inc(Map<String, int> m) =>
      m.map((k, v) => MapEntry(k, FieldValue.increment(v)));

  for (final d in deltas) {
    batch.set(
      db.doc(FirestorePaths.stats(d.monthKey)),
      {
        if (d.totalMinor != 0) 'totalMinor': FieldValue.increment(d.totalMinor),
        if (d.expenseCount != 0)
          'expenseCount': FieldValue.increment(d.expenseCount),
        if (d.byCategory.isNotEmpty) 'byCategory': inc(d.byCategory),
        if (d.byNature.isNotEmpty) 'byNature': inc(d.byNature),
        if (d.paidBy.isNotEmpty) 'paidBy': inc(d.paidBy),
        if (d.incomeMinor != 0) 'incomeMinor': FieldValue.increment(d.incomeMinor),
        if (d.incomeBy.isNotEmpty) 'incomeBy': inc(d.incomeBy),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }
}
