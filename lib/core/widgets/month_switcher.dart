import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../utils/month_key.dart';

/// Selector "‹ Diciembre · desde 27 nov ›" compartido por todas las
/// pestañas. Muestra los meses de la casa (pueden empezar antes del 1°).
class MonthSwitcher extends ConsumerWidget implements PreferredSizeWidget {
  const MonthSwitcher({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(48);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(selectedMonthProvider);
    final current = ref.watch(currentPeriodProvider);
    final calendar = ref.watch(periodCalendarProvider);
    final isCurrent = month == current;
    void set(MonthKey m) => ref.read(selectedMonthProvider.notifier).state = m;
    return SizedBox(
      height: 48,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: 'Mes anterior',
            icon: const Icon(Icons.chevron_left),
            onPressed: () => set(month.previous),
          ),
          Flexible(
            child: TextButton(
              onPressed: isCurrent ? null : () => set(current),
              child: Text(
                calendar.labelOf(month),
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Mes siguiente',
            icon: const Icon(Icons.chevron_right),
            onPressed: month.compareTo(current) >= 0 ? null : () => set(month.next),
          ),
        ],
      ),
    );
  }
}
