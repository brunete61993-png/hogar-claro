import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../core/utils/month_key.dart';

/// Tipo de ingreso.
enum IncomeType {
  salary('salary', 'Sueldo', Icons.work_outline),
  extra('extra', 'Extra / changas', Icons.add_card_outlined),
  other('other', 'Otro', Icons.savings_outlined);

  const IncomeType(this.id, this.label, this.icon);

  final String id;
  final String label;
  final IconData icon;

  static IncomeType fromId(String? id) =>
      IncomeType.values.firstWhere((t) => t.id == id, orElse: () => other);
}

/// Dinero que entra a la casa (sueldo, extras…), de un integrante.
class Income {
  const Income({
    this.id,
    required this.description,
    required this.type,
    required this.amountMinor,
    required this.memberUid,
    required this.date,
    this.createdBy,
    this.createdAt,
    this.periodKey,
  });

  factory Income.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return Income(
      id: doc.id,
      description: d['description'] as String? ?? '',
      type: IncomeType.fromId(d['type'] as String?),
      amountMinor: (d['amountMinor'] as num?)?.toInt() ?? 0,
      memberUid: d['memberUid'] as String? ?? '',
      date: (d['date'] as Timestamp?)?.toDate() ?? DateTime.now(),
      createdBy: d['createdBy'] as String?,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      periodKey: d['monthKey'] as String?,
    );
  }

  final String? id;
  final String description;
  final IncomeType type;
  final int amountMinor;

  /// De quién es el ingreso.
  final String memberUid;
  final DateTime date;
  final String? createdBy;
  final DateTime? createdAt;

  String get title => description.trim().isEmpty ? type.label : description;

  /// Mes de la casa al que pertenece (ver PeriodCalendar).
  final String? periodKey;

  /// Mes con el que se guarda y se suma a los totales.
  String get monthKeyForStorage => periodKey ?? MonthKey.fromDate(date).id;

  /// Copia para otro mes (p. ej. repetir el sueldo del mes anterior).
  Income copyToMonth(MonthKey month) => Income(
        periodKey: month.id,
        description: description,
        type: type,
        amountMinor: amountMinor,
        memberUid: memberUid,
        date: DateTime(
          month.year,
          month.month,
          date.day.clamp(1, DateUtils.getDaysInMonth(month.year, month.month)),
        ),
      );

  Map<String, dynamic> toFirestore({required bool isNew, required String uid}) {
    // Mediodía local: el mes coincide con el que validan las reglas (UTC).
    final day = DateTime(date.year, date.month, date.day, 12);
    return {
      'description': description.trim(),
      'type': type.id,
      'amountMinor': amountMinor,
      'memberUid': memberUid,
      'date': Timestamp.fromDate(day),
      'monthKey': periodKey ?? MonthKey.fromDate(day).id,
      'updatedBy': uid,
      'updatedAt': FieldValue.serverTimestamp(),
      if (isNew) 'createdBy': uid,
      if (isNew) 'createdAt': FieldValue.serverTimestamp(),
    };
  }
}

/// Totales de un mes, que la app mantiene al guardar cada gasto o ingreso.
/// Leer un documento por mes en lugar de todos los movimientos hace que el
/// panel sea rápido y casi gratis.
class MonthlyStats {
  const MonthlyStats({
    required this.month,
    required this.totalMinor,
    required this.expenseCount,
    required this.byCategory,
    this.byNature = const {},
    required this.paidBy,
    required this.incomeMinor,
    required this.incomeBy,
  });

  factory MonthlyStats.empty(MonthKey month) => MonthlyStats(
        month: month,
        totalMinor: 0,
        expenseCount: 0,
        byCategory: const {},
        paidBy: const {},
        incomeMinor: 0,
        incomeBy: const {},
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
      byNature: _intMap(d['byNature']),
      paidBy: _intMap(d['paidBy']),
      incomeMinor: (d['incomeMinor'] as num?)?.toInt() ?? 0,
      incomeBy: _intMap(d['incomeBy']),
    );
  }

  final MonthKey month;

  /// Gasto total de la casa en el mes.
  final int totalMinor;
  final int expenseCount;

  /// categoría → total gastado.
  final Map<String, int> byCategory;

  /// 'fixed' / 'variable' → total gastado.
  final Map<String, int> byNature;

  int get fixedMinor => byNature['fixed'] ?? 0;
  int get variableMinor => byNature['variable'] ?? 0;

  /// uid → cuánto gastó (pagó de su bolsillo).
  final Map<String, int> paidBy;

  /// Ingreso total de la casa en el mes.
  final int incomeMinor;

  /// uid → cuánto ingresó.
  final Map<String, int> incomeBy;

  /// Lo que queda: positivo = ahorro; negativo = gastaron más de lo que entró.
  int get balanceMinor => incomeMinor - totalMinor;

  /// Porcentaje del ingreso que se ahorró (null sin ingresos).
  int? get savingsRate =>
      incomeMinor == 0 ? null : (balanceMinor * 100 / incomeMinor).round();

  bool get isEmpty => totalMinor == 0 && incomeMinor == 0 && expenseCount == 0;

  /// true si los detalles no cierran con los totales (datos escritos por
  /// versiones anteriores de la app); se corrige recalculando el mes.
  bool get isInconsistent {
    int sum(Map<String, int> m) => m.values.fold(0, (a, b) => a + b);
    return sum(incomeBy) != incomeMinor ||
        sum(paidBy) != totalMinor ||
        sum(byCategory) != totalMinor ||
        sum(byNature) != totalMinor;
  }

  static Map<String, int> _intMap(Object? raw) => raw is Map
      ? raw.map((k, v) => MapEntry(k as String, (v as num).toInt()))
      : const {};
}
