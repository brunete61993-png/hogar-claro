import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'providers.dart';

/// Navegación principal. En pantallas anchas (tablet, web, Windows) usa
/// un NavigationRail; en teléfonos, una barra inferior. La pestaña Compras
/// muestra cuántos productos faltan.
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const _shoppingIndex = 2;

  static const _items = [
    (Icons.space_dashboard_outlined, Icons.space_dashboard, 'Resumen'),
    (Icons.receipt_long_outlined, Icons.receipt_long, 'Gastos'),
    (Icons.shopping_cart_outlined, Icons.shopping_cart, 'Compras'),
    (Icons.balance_outlined, Icons.balance, 'Balance'),
    (Icons.settings_outlined, Icons.settings, 'Ajustes'),
  ];

  void _go(int index) =>
      shell.goBranch(index, initialLocation: index == shell.currentIndex);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingShoppingCountProvider);
    // Cuando cambia el mes actual (fin de mes o "Finalizar mes"), la vista
    // lo sigue si estaba mirando el mes que terminó.
    ref.listen(currentPeriodProvider, (previous, next) {
      final selected = ref.read(selectedMonthProvider.notifier);
      if (previous == null || selected.state == previous) selected.state = next;
    });

    Widget icon(int index, IconData data) => index == _shoppingIndex && pending > 0
        ? Badge(label: Text('$pending'), child: Icon(data))
        : Icon(data);

    final wide = MediaQuery.sizeOf(context).width >= 840;
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: shell.currentIndex,
              onDestinationSelected: _go,
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final (i, (outlined, selected, label)) in _items.indexed)
                  NavigationRailDestination(
                    icon: icon(i, outlined),
                    selectedIcon: icon(i, selected),
                    label: Text(label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: shell),
          ],
        ),
      );
    }
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: _go,
        destinations: [
          for (final (i, (outlined, selected, label)) in _items.indexed)
            NavigationDestination(
              icon: icon(i, outlined),
              selectedIcon: icon(i, selected),
              label: label,
            ),
        ],
      ),
    );
  }
}
