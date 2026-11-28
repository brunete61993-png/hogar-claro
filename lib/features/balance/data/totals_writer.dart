import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/firebase/firestore_paths.dart';
import '../domain/aggregation.dart';

/// Agrega a un [WriteBatch] los incrementos de totales mensuales y del
/// saldo acumulado. Usa `FieldValue.increment`, que es atómico en el
/// servidor: si las dos personas cargan gastos a la vez (incluso sin
/// conexión), ninguna suma se pierde.
void addTotalsToBatch(
  FirebaseFirestore db,
  WriteBatch batch,
  List<Contribution> deltas,
) {
  if (deltas.isEmpty) return;
  Map<String, Object> inc(Map<String, int> m) =>
      m.map((k, v) => MapEntry(k, FieldValue.increment(v)));

  final ledger = <String, int>{};
  for (final d in deltas) {
    batch.set(
      db.doc(FirestorePaths.stats(d.monthKey)),
      {
        'totalMinor': FieldValue.increment(d.totalMinor),
        'expenseCount': FieldValue.increment(d.expenseCount),
        'byCategory': inc(d.byCategory),
        'paidBy': inc(d.paidBy),
        'consumedBy': inc(d.consumedBy),
        'net': inc(d.net),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    d.net.forEach((uid, v) => ledger[uid] = (ledger[uid] ?? 0) + v);
  }
  ledger.removeWhere((_, v) => v == 0);
  if (ledger.isNotEmpty) {
    batch.set(
      db.doc(FirestorePaths.ledger),
      {'net': inc(ledger), 'updatedAt': FieldValue.serverTimestamp()},
      SetOptions(merge: true),
    );
  }
}
