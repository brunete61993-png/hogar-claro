import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../utils/month_key.dart';
import '../utils/strings.dart';

/// Selector "‹ noviembre 2026 ›" compartido por todas las pestañas.
class MonthSwitcher extends ConsumerWidget implements PreferredSizeWidget {
  const MonthSwitcher({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(48);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(selectedMonthProvider);
    final isCurrent = month == MonthKey.now();
    return SizedBox(
      height: 48,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: 'Mes anterior',
            icon: const Icon(Icons.chevron_left),
            onPressed: () =>
                ref.read(selectedMonthProvider.notifier).state = month.previous,
          ),
          TextButton(
            onPressed: isCurrent
                ? null
                : () => ref.read(selectedMonthProvider.notifier).state =
                    MonthKey.now(),
            child: Text(
              month.label.capitalized,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          IconButton(
            tooltip: 'Mes siguiente',
            icon: const Icon(Icons.chevron_right),
            onPressed: isCurrent
                ? null
                : () => ref.read(selectedMonthProvider.notifier).state =
                    month.next,
          ),
        ],
      ),
    );
  }
}
