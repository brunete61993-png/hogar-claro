import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../app/router.dart';
import '../../../core/money/money.dart';
import '../../../core/utils/strings.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/month_switcher.dart';
import '../domain/expense.dart';
import '../domain/split.dart';

class ExpensesScreen extends ConsumerWidget {
  const ExpensesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expenses = ref.watch(monthExpensesProvider);
    final canEdit = ref.watch(currentRoleProvider).canEdit;
    final pageSize = ref.watch(expensePageSizeProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gastos'),
        bottom: const MonthSwitcher(),
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.add),
              label: const Text('Gasto'),
              onPressed: () => context.push(Routes.newExpense),
            )
          : null,
      body: AsyncBody<List<Expense>>(
        value: expenses,
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Sin gastos este mes',
              message: canEdit
                  ? 'Cargá el primero con el botón +.'
                  : 'Cuando el hogar cargue gastos, aparecerán acá.',
            );
          }
          final groups = groupBy(
            list,
            (Expense e) => DateTime(e.date.year, e.date.month, e.date.day),
          );
          final hasMore = list.length >= pageSize;
          return ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              for (final entry in groups.entries) ...[
                _DayHeader(
                  day: entry.key,
                  total: entry.value.fold(0, (s, e) => s + e.amountMinor),
                ),
                for (final e in entry.value) ExpenseTile(expense: e),
              ],
              if (hasMore)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: OutlinedButton(
                    onPressed: () => ref
                        .read(expensePageSizeProvider.notifier)
                        .state = pageSize + 50,
                    child: const Text('Ver más'),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.total});

  final DateTime day;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final label = day == today
        ? 'Hoy'
        : day == today.subtract(const Duration(days: 1))
            ? 'Ayer'
            : DateFormat.MMMMEEEEd('es').format(day).capitalized;
    final style = theme.textTheme.labelLarge?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(Money.format(total), style: style),
        ],
      ),
    );
  }
}

class ExpenseTile extends ConsumerWidget {
  const ExpenseTile({super.key, required this.expense});

  final Expense expense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(memberNamesProvider);
    final uid = ref.watch(currentUidProvider);
    final theme = Theme.of(context);
    final e = expense;
    final payer = e.paidBy == uid ? 'vos' : (names[e.paidBy] ?? 'ex integrante');
    final myShare = e.shares[uid];
    final kindText = switch (e.kind) {
      ExpenseKind.individual =>
        'de ${e.participants.firstOrNull == uid ? 'vos' : names[e.participants.firstOrNull] ?? '—'}',
      ExpenseKind.family => 'familiar',
      ExpenseKind.shared => 'entre ${e.participants.length}',
    };

    return ListTile(
      onTap: () => context.push(Routes.editExpense(e.id!)),
      leading: CircleAvatar(
        backgroundColor: e.category.color.withValues(alpha: 0.15),
        foregroundColor: e.category.color,
        child: Icon(e.category.icon, size: 22),
      ),
      title: Text(
        e.description.isEmpty ? e.category.label : e.description,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        'Pagó $payer · $kindText',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            Money.format(e.amountMinor),
            style: theme.textTheme.titleSmall?.copyWith(
              decoration: e.isValid ? null : TextDecoration.lineThrough,
            ),
          ),
          if (!e.isValid)
            Text(
              'Revisar división',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            )
          else if (myShare != null && e.kind != ExpenseKind.individual)
            Text(
              'Tu parte ${Money.format(myShare)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
