import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/firebase/firestore_paths.dart';
import '../domain/aggregation.dart';

/// Agrega a un [WriteBatch] los incrementos de los totales mensuales.
/// `FieldValue.increment` es atómico en el servidor: si los dos cargan
/// movimientos a la vez (incluso sin conexión), ninguna suma se pierde.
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
        'totalMinor': FieldValue.increment(d.totalMinor),
        'expenseCount': FieldValue.increment(d.expenseCount),
        'byCategory': inc(d.byCategory),
        'paidBy': inc(d.paidBy),
        'incomeMinor': FieldValue.increment(d.incomeMinor),
        'incomeBy': inc(d.incomeBy),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }
}
