import 'package:flutter/material.dart';

/// Categorías base. El `id` se persiste; nunca se renombra un id existente
/// (los agregados mensuales se indexan por él). Las categorías
/// personalizadas por hogar llegan en la fase de presupuestos.
enum ExpenseCategory {
  supermarket('supermarket', 'Supermercado', Icons.shopping_cart_outlined, Color(0xFF2E7D5B)),
  utilities('utilities', 'Servicios', Icons.bolt_outlined, Color(0xFFB7791F)),
  rent('rent', 'Alquiler y vivienda', Icons.home_outlined, Color(0xFF3B5BA9)),
  transport('transport', 'Transporte', Icons.directions_bus_outlined, Color(0xFF6B4FA0)),
  health('health', 'Salud', Icons.favorite_outline, Color(0xFFC0392B)),
  education('education', 'Educación', Icons.school_outlined, Color(0xFF00838F)),
  leisure('leisure', 'Ocio y salidas', Icons.local_movies_outlined, Color(0xFFD35400)),
  home('home', 'Hogar y limpieza', Icons.cleaning_services_outlined, Color(0xFF558B2F)),
  pets('pets', 'Mascotas', Icons.pets_outlined, Color(0xFF8D6E63)),
  clothing('clothing', 'Ropa', Icons.checkroom_outlined, Color(0xFFAD1457)),
  other('other', 'Otros', Icons.more_horiz, Color(0xFF607D8B));

  const ExpenseCategory(this.id, this.label, this.icon, this.color);

  final String id;
  final String label;
  final IconData icon;
  final Color color;

  static ExpenseCategory fromId(String? id) => ExpenseCategory.values
      .firstWhere((c) => c.id == id, orElse: () => ExpenseCategory.other);
}
