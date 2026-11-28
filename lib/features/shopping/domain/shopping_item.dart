import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/month_key.dart';

/// Estado de un producto en la lista.
enum ShoppingStatus {
  /// Falta comprarlo.
  pending('pending'),

  /// Ya está en el carrito (se marcó durante la compra).
  inCart('inCart'),

  /// Se buscó y no había: queda pendiente para la próxima.
  unavailable('unavailable');

  const ShoppingStatus(this.id);
  final String id;

  static ShoppingStatus fromId(String? id) => ShoppingStatus.values
      .firstWhere((s) => s.id == id, orElse: () => ShoppingStatus.pending);
}

class ShoppingItem {
  const ShoppingItem({
    required this.id,
    required this.name,
    this.quantity,
    this.note,
    required this.status,
    required this.addedBy,
    this.addedAt,
    this.missedCount = 0,
    this.priceMinor,
  });

  factory ShoppingItem.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return ShoppingItem(
      id: doc.id,
      name: d['name'] as String? ?? '',
      quantity: d['quantity'] as String?,
      note: d['note'] as String?,
      status: ShoppingStatus.fromId(d['status'] as String?),
      addedBy: d['addedBy'] as String? ?? '',
      addedAt: (d['addedAt'] as Timestamp?)?.toDate(),
      missedCount: (d['missedCount'] as num?)?.toInt() ?? 0,
      priceMinor: (d['priceMinor'] as num?)?.toInt(),
    );
  }

  final String id;
  final String name;

  /// Texto libre: "2", "1 kg", "3 paquetes".
  final String? quantity;

  /// Aclaración: "la descremada", "marca X".
  final String? note;
  final ShoppingStatus status;
  final String addedBy;
  final DateTime? addedAt;

  /// Cuántas compras seguidas no se consiguió.
  final int missedCount;

  /// Precio pagado (opcional): suma al gasto real del producto.
  final int? priceMinor;

  /// "Leche (2)" para compartir o mostrar.
  String get display => [
        name,
        if (quantity?.isNotEmpty ?? false) '($quantity)',
        if (note?.isNotEmpty ?? false) '— $note',
      ].join(' ');
}

/// Producto anotado alguna vez: base de "lo de siempre" y del consumo.
class FrequentProduct {
  const FrequentProduct({
    required this.name,
    required this.timesAdded,
    this.timesBought = 0,
    this.lastPriceMinor,
    this.boughtByMonth = const {},
    this.spentByMonth = const {},
  });

  factory FrequentProduct.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    Map<String, int> ints(Object? raw) => raw is Map
        ? raw.map((k, v) => MapEntry(k as String, (v as num).toInt()))
        : const {};
    return FrequentProduct(
      name: d['name'] as String? ?? doc.id,
      timesAdded: (d['timesAdded'] as num?)?.toInt() ?? 0,
      timesBought: (d['timesBought'] as num?)?.toInt() ?? 0,
      lastPriceMinor: (d['lastPrice'] as num?)?.toInt(),
      boughtByMonth: ints(d['boughtByMonth']),
      spentByMonth: ints(d['spentByMonth']),
    );
  }

  final String name;
  final int timesAdded;

  /// Veces que salió del carrito al terminar una compra.
  final int timesBought;

  /// Último precio cargado.
  final int? lastPriceMinor;

  /// "YYYY-MM" → veces comprado ese mes.
  final Map<String, int> boughtByMonth;

  /// "YYYY-MM" → plata registrada ese mes (solo compras con precio).
  final Map<String, int> spentByMonth;

  int boughtIn(MonthKey month) => boughtByMonth[month.id] ?? 0;
  int spentIn(MonthKey month) => spentByMonth[month.id] ?? 0;

  /// Promedio de veces por mes en los últimos [window] meses hasta [last]
  /// inclusive. Solo cuenta los meses desde la primera compra, para que un
  /// producto nuevo no salga subestimado.
  double averagePerMonth(MonthKey last, {int window = 3}) {
    if (boughtByMonth.isEmpty) return 0;
    final first = boughtByMonth.keys.map(MonthKey.parse).reduce(
          (a, b) => a.compareTo(b) <= 0 ? a : b,
        );
    var total = 0;
    var months = 0;
    var m = last;
    for (var i = 0; i < window && m.compareTo(first) >= 0; i++) {
      total += boughtIn(m);
      months++;
      m = m.previous;
    }
    return months == 0 ? 0 : total / months;
  }

  /// Gasto mensual estimado: veces por mes × último precio.
  int? estimatedMonthlyMinor(MonthKey last) {
    final price = lastPriceMinor;
    if (price == null) return null;
    return (averagePerMonth(last) * price).round();
  }
}

/// Clave normalizada para detectar duplicados ("Leche " == "leche").
String productKey(String name) => name
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp('[áàä]'), 'a')
    .replaceAll(RegExp('[éèë]'), 'e')
    .replaceAll(RegExp('[íìï]'), 'i')
    .replaceAll(RegExp('[óòö]'), 'o')
    .replaceAll(RegExp('[úùü]'), 'u')
    .replaceAll('/', '-');
