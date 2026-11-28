import 'package:cloud_firestore/cloud_firestore.dart';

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

  /// "Leche (2)" para compartir o mostrar.
  String get display => [
        name,
        if (quantity?.isNotEmpty ?? false) '($quantity)',
        if (note?.isNotEmpty ?? false) '— $note',
      ].join(' ');
}

/// Producto comprado alguna vez: base de "lo de siempre".
class FrequentProduct {
  const FrequentProduct({required this.name, required this.timesAdded});

  factory FrequentProduct.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return FrequentProduct(
      name: d['name'] as String? ?? doc.id,
      timesAdded: (d['timesAdded'] as num?)?.toInt() ?? 0,
    );
  }

  final String name;
  final int timesAdded;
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
