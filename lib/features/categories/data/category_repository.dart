import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../domain/category.dart';

class CategoryRepository {
  CategoryRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection(FirestorePaths.categories);

  Stream<List<Category>> watchCustom() => _col.snapshots().map(
        (s) => s.docs.map(Category.fromSnapshot).toList()
          ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase())),
      );

  /// Crea una categoría y devuelve su id (para seleccionarla al instante,
  /// aun sin conexión).
  String add({
    required String name,
    required String iconKey,
    required int color,
    required String uid,
    void Function(AppException error)? onFailure,
  }) {
    final ref = _col.doc();
    _run(
      ref.set({
        'name': name.trim(),
        'icon': iconKey,
        'color': color,
        'createdBy': uid,
        'createdAt': FieldValue.serverTimestamp(),
      }),
      onFailure,
    );
    return Category.customId(ref.id);
  }

  /// Los gastos que la usaban quedan como "Sin categoría".
  void delete(String categoryId, {void Function(AppException error)? onFailure}) =>
      _run(_col.doc(Category.docIdOf(categoryId)).delete(), onFailure);

  void _run(Future<void> write, void Function(AppException)? onFailure) {
    unawaited(
      write.then<void>(
        (_) {},
        onError: (Object e) => onFailure?.call(AppException.from(e)),
      ),
    );
  }
}
