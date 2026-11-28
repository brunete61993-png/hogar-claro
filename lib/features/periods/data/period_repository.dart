import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/utils/month_key.dart';
import '../domain/period_calendar.dart';

class PeriodRepository {
  PeriodRepository(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> get _doc =>
      _db.doc(FirestorePaths.periods);

  Stream<PeriodCalendar> watch() => _doc.snapshots().map((d) {
        final raw = d.data()?['starts'];
        if (raw is! Map) return const PeriodCalendar();
        return PeriodCalendar({
          for (final e in raw.entries)
            if (e.value is Timestamp)
              e.key as String: (e.value as Timestamp).toDate(),
        });
      });

  /// Finaliza [month] el día anterior a [nextStart]: desde ese día, gastos
  /// e ingresos cuentan para el mes siguiente. Mueve los ya cargados.
  Future<void> closeMonth(
    MonthKey month,
    DateTime nextStart, {
    required String uid,
  }) async {
    final start = DateTime(nextStart.year, nextStart.month, nextStart.day);
    try {
      await _doc.set({
        'starts': {month.next.id: Timestamp.fromDate(start)},
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true),);
      await _relabel(
        from: month,
        to: month.next,
        where: (date) => !date.isBefore(start),
        uid: uid,
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Deshace el inicio adelantado de [month]: vuelve a empezar el día 1 y
  /// lo cargado antes de esa fecha vuelve al mes anterior.
  Future<void> reopen(MonthKey month, {required String uid}) async {
    try {
      await _doc.set({
        'starts': {month.id: FieldValue.delete()},
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true),);
      await _relabel(
        from: month,
        to: month.previous,
        where: (date) => date.isBefore(month.start),
        uid: uid,
      );
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Cambia el mes de los gastos e ingresos de [from] que cumplen [where].
  Future<void> _relabel({
    required MonthKey from,
    required MonthKey to,
    required bool Function(DateTime date) where,
    required String uid,
  }) async {
    var batch = _db.batch();
    var count = 0;
    for (final col in [FirestorePaths.expenses, FirestorePaths.incomes]) {
      final snap = await _db
          .collection(col)
          .where('monthKey', isEqualTo: from.id)
          .get();
      for (final doc in snap.docs) {
        final date = (doc.data()['date'] as Timestamp?)?.toDate();
        if (date == null || !where(date)) continue;
        batch.update(doc.reference, {
          'monthKey': to.id,
          'updatedBy': uid,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        // Un lote admite 500 operaciones.
        if (++count % 450 == 0) {
          await batch.commit();
          batch = _db.batch();
        }
      }
    }
    await batch.commit();
  }
}
