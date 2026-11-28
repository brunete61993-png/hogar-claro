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
import '../domain/expense_nature.dart';

class ExpensesScreen extends ConsumerWidget {
  const ExpensesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expenses = ref.watch(monthExpensesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gastos'),
        bottom: const MonthSwitcher(),
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Gasto'),
        onPressed: () => context.push(Routes.newExpense),
      ),
      body: AsyncBody<List<Expense>>(
        value: expenses,
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Sin gastos este mes',
              message: 'Cargá el primero con el botón +.',
            );
          }
          final groups = groupBy(
            list,
            (Expense e) => DateTime(e.date.year, e.date.month, e.date.day),
          );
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
    final category = ref.watch(categoryLookupProvider)(e.categoryId);
    final payer = e.paidBy == uid ? 'vos' : (names[e.paidBy] ?? 'ex integrante');
    final detail = (e.merchant?.isNotEmpty ?? false) ? e.merchant! : category.label;

    return ListTile(
      onTap: () => context.push(Routes.editExpense(e.id!)),
      leading: CircleAvatar(
        backgroundColor: category.color.withValues(alpha: 0.15),
        foregroundColor: category.color,
        child: Icon(category.icon, size: 22),
      ),
      title: Text(
        e.description.isEmpty ? category.label : e.description,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        'Pagó $payer · $detail${e.nature == ExpenseNature.fixed ? ' · Fijo' : ''}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        Money.format(e.amountMinor),
        style: theme.textTheme.titleSmall,
      ),
    );
  }
}
