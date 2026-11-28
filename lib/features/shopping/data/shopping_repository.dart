import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/utils/month_key.dart';
import '../domain/shopping_item.dart';

/// Lista del súper compartida. Cada producto usa como id su nombre
/// normalizado: agregar "Leche" dos veces no la duplica, y si ya estaba en
/// el carrito vuelve a "falta".
///
/// Todas las escrituras son inmediatas en el teléfono (sin esperar al
/// servidor), así la lista funciona en el súper aunque no haya señal.
class ShoppingRepository {
  ShoppingRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _items =>
      _db.collection(FirestorePaths.shoppingItems);
  CollectionReference<Map<String, dynamic>> get _products =>
      _db.collection(FirestorePaths.products);

  Stream<List<ShoppingItem>> watchItems() => _items.snapshots().map(
        (s) => s.docs.map(ShoppingItem.fromSnapshot).toList()
          ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
      );

  /// Productos más agregados (una sola consulta ordenada, sin índices
  /// compuestos).
  Stream<List<FrequentProduct>> watchFrequent({int limit = 40}) => _products
      .orderBy('timesAdded', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => s.docs.map(FrequentProduct.fromSnapshot).toList());

  void add({
    required String name,
    String? quantity,
    String? note,
    required String uid,
    void Function(AppException error)? onFailure,
  }) {
    final key = productKey(name);
    if (key.isEmpty) return;
    final clean = name.trim();
    final batch = _db.batch()
      ..set(_items.doc(key), {
        'name': clean[0].toUpperCase() + clean.substring(1),
        'quantity': _nullIfEmpty(quantity),
        'note': _nullIfEmpty(note),
        'status': ShoppingStatus.pending.id,
        'addedBy': uid,
        'addedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true),)
      ..set(_products.doc(key), {
        'name': clean[0].toUpperCase() + clean.substring(1),
        'timesAdded': FieldValue.increment(1),
        'lastAddedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true),);
    _commit(batch, onFailure);
  }

  void setStatus(
    ShoppingItem item,
    ShoppingStatus status, {
    void Function(AppException error)? onFailure,
  }) =>
      _run(
        _items.doc(item.id).update({
          'status': status.id,
          'updatedAt': FieldValue.serverTimestamp(),
        }),
        onFailure,
      );

  void edit(
    ShoppingItem item, {
    String? quantity,
    String? note,
    int? priceMinor,
    void Function(AppException error)? onFailure,
  }) =>
      _run(
        _items.doc(item.id).update({
          'quantity': _nullIfEmpty(quantity),
          'note': _nullIfEmpty(note),
          'priceMinor': priceMinor,
          'updatedAt': FieldValue.serverTimestamp(),
        }),
        onFailure,
      );

  void delete(ShoppingItem item, {void Function(AppException error)? onFailure}) =>
      _run(_items.doc(item.id).delete(), onFailure);

  /// Cierra la compra: lo del carrito sale de la lista y lo que no había
  /// vuelve a "falta" (marcado para la próxima). Lo que no se tocó queda
  /// como estaba.
  void finishShopping(
    List<ShoppingItem> items, {
    required MonthKey month,
    void Function(AppException error)? onFailure,
  }) {
    final batch = _db.batch();
    final monthId = month.id;
    for (final item in items) {
      switch (item.status) {
        case ShoppingStatus.inCart:
          batch
            ..delete(_items.doc(item.id))
            // Historial de consumo: veces por mes y plata gastada.
            ..set(
              _products.doc(item.id),
              {
                'name': item.name,
                'timesBought': FieldValue.increment(1),
                'boughtByMonth': {monthId: FieldValue.increment(1)},
                'lastBoughtAt': FieldValue.serverTimestamp(),
                if (item.priceMinor != null) 'lastPrice': item.priceMinor,
                if (item.priceMinor != null)
                  'spentByMonth': {monthId: FieldValue.increment(item.priceMinor!)},
              },
              SetOptions(merge: true),
            );
        case ShoppingStatus.unavailable:
          batch.update(_items.doc(item.id), {
            'status': ShoppingStatus.pending.id,
            'missedCount': FieldValue.increment(1),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        case ShoppingStatus.pending:
          break;
      }
    }
    _commit(batch, onFailure);
  }

  /// Todos los productos con su historial (para la pantalla de consumo).
  Stream<List<FrequentProduct>> watchAllProducts() => _products.snapshots().map(
        (s) => s.docs.map(FrequentProduct.fromSnapshot).toList(),
      );

  /// Agrega varios productos con cantidad (compra del mes). Los que ya
  /// están en la lista quedan con la cantidad nueva.
  void addMany(
    Map<String, String> nameToQuantity, {
    required String uid,
    void Function(AppException error)? onFailure,
  }) {
    final batch = _db.batch();
    nameToQuantity.forEach((name, qty) {
      final key = productKey(name);
      if (key.isEmpty) return;
      batch.set(
        _items.doc(key),
        {
          'name': name,
          'quantity': _nullIfEmpty(qty),
          'status': ShoppingStatus.pending.id,
          'addedBy': uid,
          'addedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    });
    _commit(batch, onFailure);
  }

  /// Saca un producto de "lo de siempre".
  void forgetFrequent(String name, {void Function(AppException error)? onFailure}) =>
      _run(_products.doc(productKey(name)).delete(), onFailure);

  static String? _nullIfEmpty(String? v) =>
      (v == null || v.trim().isEmpty) ? null : v.trim();

  void _commit(WriteBatch batch, void Function(AppException)? onFailure) =>
      _run(batch.commit(), onFailure);

  void _run(Future<void> write, void Function(AppException)? onFailure) {
    unawaited(
      write.then<void>(
        (_) {},
        onError: (Object e) => onFailure?.call(AppException.from(e)),
      ),
    );
  }
}
