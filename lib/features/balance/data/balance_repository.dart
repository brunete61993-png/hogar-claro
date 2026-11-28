import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/utils/month_key.dart';
import '../domain/balance.dart';

class BalanceRepository {
  BalanceRepository(this._db);

  final FirebaseFirestore _db;

  Stream<MonthlyStats> watchMonth(String hid, MonthKey month) => _db
      .doc(FirestorePaths.monthlyStats(hid, month.id))
      .snapshots()
      .map((d) => MonthlyStats.fromSnapshot(month, d));

  /// Últimos [count] meses terminando en [last], del más viejo al más nuevo.
  /// Una sola consulta por rango de id de documento.
  Stream<List<MonthlyStats>> watchTrend(
    String hid,
    MonthKey last, {
    int count = 6,
  }) {
    var first = last;
    for (var i = 1; i < count; i++) {
      first = first.previous;
    }
    final months = <MonthKey>[];
    for (var m = first; m.compareTo(last) <= 0; m = m.next) {
      months.add(m);
    }
    return _db
        .collection('${FirestorePaths.household(hid)}/monthlyStats')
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

  /// Saldo acumulado histórico por integrante (uid → neto).
  Stream<Map<String, int>> watchLedger(String hid) => _db
      .doc(FirestorePaths.ledger(hid))
      .snapshots()
      .map((d) {
        final raw = d.data()?['net'];
        return raw is Map
            ? raw.map((k, v) => MapEntry(k as String, (v as num).toInt()))
            : const <String, int>{};
      });

  Stream<List<Settlement>> watchSettlements(String hid, MonthKey month) => _db
      .collection(FirestorePaths.settlements(hid))
      .where('monthKey', isEqualTo: month.id)
      .orderBy('date', descending: true)
      .snapshots()
      .map((s) => s.docs.map(Settlement.fromSnapshot).toList());

  void recordSettlement(
    String hid,
    Settlement settlement, {
    required String uid,
    void Function(AppException error)? onFailure,
  }) {
    final ref = _db.collection(FirestorePaths.settlements(hid)).doc();
    unawaited(
      ref.set(settlement.toFirestore(uid)).then<void>(
            (_) {},
            onError: (Object e) => onFailure?.call(AppException.from(e)),
          ),
    );
  }

  Future<void> deleteSettlement(String hid, String sid) async {
    try {
      await _db.doc('${FirestorePaths.settlements(hid)}/$sid').delete();
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
