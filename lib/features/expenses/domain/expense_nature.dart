import 'package:flutter/material.dart';

/// Si el gasto se repite igual todos los meses (fijo) o cambia (variable).
enum ExpenseNature {
  fixed('fixed', 'Fijo', Icons.push_pin_outlined, Color(0xFF3B5BA9)),
  variable('variable', 'Variable', Icons.show_chart, Color(0xFFD35400));

  const ExpenseNature(this.id, this.label, this.icon, this.color);

  final String id;
  final String label;
  final IconData icon;
  final Color color;

  static ExpenseNature? fromId(String? id) =>
      ExpenseNature.values.where((n) => n.id == id).firstOrNull;

  /// Sugerencia según la categoría (el usuario puede cambiarla). También se
  /// usa para gastos cargados antes de que existiera esta etiqueta.
  static ExpenseNature suggestedFor(String categoryId) =>
      _fixedCategories.contains(categoryId) ? fixed : variable;

  static const _fixedCategories = {'rent', 'utilities', 'education'};
}
