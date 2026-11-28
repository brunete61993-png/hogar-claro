import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../expenses/domain/expense_category.dart';

/// Categoría de gasto: una de las base ([ExpenseCategory]) o una creada
/// por ustedes. Los gastos guardan solo el `id`.
class Category {
  const Category({
    required this.id,
    required this.label,
    required this.icon,
    required this.color,
    this.isCustom = false,
  });

  factory Category.builtIn(ExpenseCategory c) =>
      Category(id: c.id, label: c.label, icon: c.icon, color: c.color);

  factory Category.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return Category(
      id: customId(doc.id),
      label: d['name'] as String? ?? 'Categoría',
      icon: CategoryIcons.byKey(d['icon'] as String?),
      color: Color((d['color'] as num?)?.toInt() ?? 0xFF607D8B),
      isCustom: true,
    );
  }

  /// Las propias llevan prefijo para no chocar nunca con las base.
  static String customId(String docId) => 'c_$docId';
  static String docIdOf(String categoryId) => categoryId.substring(2);

  final String id;
  final String label;
  final IconData icon;
  final Color color;
  final bool isCustom;

  /// Para gastos cuya categoría propia fue eliminada.
  static const deleted = Category(
    id: 'deleted',
    label: 'Sin categoría',
    icon: Icons.label_off_outlined,
    color: Color(0xFF9E9E9E),
  );
}

/// Íconos disponibles para categorías propias. Se guarda la clave (no el
/// código del ícono) para que siga funcionando si cambian las fuentes.
abstract final class CategoryIcons {
  static const Map<String, IconData> all = {
    'label': Icons.label_outline,
    'restaurant': Icons.restaurant_outlined,
    'coffee': Icons.local_cafe_outlined,
    'car': Icons.directions_car_outlined,
    'fuel': Icons.local_gas_station_outlined,
    'phone': Icons.smartphone_outlined,
    'wifi': Icons.wifi,
    'gift': Icons.card_giftcard_outlined,
    'child': Icons.child_friendly_outlined,
    'sports': Icons.fitness_center_outlined,
    'beauty': Icons.spa_outlined,
    'tools': Icons.build_outlined,
    'travel': Icons.flight_outlined,
    'card': Icons.credit_card_outlined,
    'bank': Icons.account_balance_outlined,
    'game': Icons.sports_esports_outlined,
    'book': Icons.menu_book_outlined,
    'music': Icons.music_note_outlined,
    'baby': Icons.baby_changing_station_outlined,
    'medicine': Icons.medication_outlined,
  };

  static IconData byKey(String? key) => all[key] ?? Icons.label_outline;

  static const List<Color> colors = [
    Color(0xFF1F6F5C),
    Color(0xFF3B5BA9),
    Color(0xFFB7791F),
    Color(0xFF6B4FA0),
    Color(0xFFC0392B),
    Color(0xFF00838F),
    Color(0xFFD35400),
    Color(0xFFAD1457),
    Color(0xFF558B2F),
    Color(0xFF5D4037),
  ];
}
