import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/month_key.dart';
import 'expense_nature.dart';
import 'split.dart';

class Expense {
  const Expense({
    this.id,
    required this.description,
    this.merchant,
    required this.categoryId,
    required this.nature,
    required this.amountMinor,
    required this.currency,
    required this.date,
    required this.kind,
    required this.splitMode,
    required this.purchasedBy,
    required this.paidBy,
    required this.shares,
    this.createdBy,
    this.createdAt,
    this.integrity,
    this.periodKey,
  });

  factory Expense.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final rawShares = (d['shares'] as Map<String, dynamic>?) ?? const {};
    return Expense(
      id: doc.id,
      description: d['description'] as String? ?? '',
      merchant: d['merchant'] as String?,
      categoryId: d['category'] as String? ?? 'other',
      nature: ExpenseNature.fromId(d['nature'] as String?) ??
          ExpenseNature.suggestedFor(d['category'] as String? ?? 'other'),
      amountMinor: (d['amountMinor'] as num?)?.toInt() ?? 0,
      currency: d['currency'] as String? ?? 'UYU',
      date: (d['date'] as Timestamp?)?.toDate() ?? DateTime.now(),
      kind: ExpenseKind.fromId(d['kind'] as String?),
      splitMode: SplitMode.fromId(d['splitMode'] as String?),
      purchasedBy: d['purchasedBy'] as String? ?? '',
      paidBy: d['paidBy'] as String? ?? '',
      shares: rawShares.map((k, v) => MapEntry(k, (v as num).toInt())),
      createdBy: d['createdBy'] as String?,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      integrity: d['integrity'] as String?,
      periodKey: d['monthKey'] as String?,
    );
  }

  final String? id;
  final String description;
  final String? merchant;
  /// Id de la categoría (base o propia, ver Category).
  final String categoryId;

  /// Fijo o variable.
  final ExpenseNature nature;
  final int amountMinor;
  final String currency;
  final DateTime date;
  final ExpenseKind kind;
  final SplitMode splitMode;

  /// Quién hizo la compra (informativo).
  final String purchasedBy;

  /// Quién puso el dinero (afecta el balance).
  final String paidBy;

  /// uid → parte que le corresponde, en unidades menores.
  final Map<String, int> shares;
  final String? createdBy;
  final DateTime? createdAt;

  /// "invalid" si el servidor detectó partes inconsistentes;
  /// esos gastos se excluyen de los balances.
  final String? integrity;

  bool get isValid => integrity != 'invalid';
  List<String> get participants => shares.keys.toList()..sort();
  MonthKey get month => MonthKey.fromDate(date);

  /// Mes de la casa al que pertenece (puede ser el siguiente al del
  /// calendario si ese mes se finalizó antes). Null = mes del calendario.
  final String? periodKey;

  /// Mes con el que se guarda y se suma a los totales.
  String get monthKeyForStorage => periodKey ?? month.id;

  /// Saldo que este gasto genera para [uid]: positivo = le deben.
  int netFor(String uid) =>
      (paidBy == uid ? amountMinor : 0) - (shares[uid] ?? 0);

  Map<String, dynamic> toFirestore({required bool isNew, required String uid}) {
    final participants = this.participants;
    // Mediodía local: el mes calculado en el dispositivo coincide con el
    // que validan las reglas (en UTC) para cualquier huso de ±11 h.
    final day = DateTime(date.year, date.month, date.day, 12);
    return {
      'description': description.trim(),
      'merchant': (merchant?.trim().isEmpty ?? true) ? null : merchant!.trim(),
      'category': categoryId,
      'nature': nature.id,
      'amountMinor': amountMinor,
      'currency': currency,
      'date': Timestamp.fromDate(day),
      'monthKey': periodKey ?? MonthKey.fromDate(day).id,
      'kind': kind.id,
      'splitMode': splitMode.id,
      'purchasedBy': purchasedBy,
      'paidBy': paidBy,
      'participants': participants,
      'shares': shares,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': uid,
      if (isNew) 'createdBy': uid,
      if (isNew) 'createdAt': FieldValue.serverTimestamp(),
    };
  }
}
