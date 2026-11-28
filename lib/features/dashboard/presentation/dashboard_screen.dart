import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/router.dart';
import '../../../app/theme.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/month_switcher.dart';
import '../../balance/domain/balance.dart';
import '../../balance/presentation/charts.dart';
import '../../shopping/domain/shopping_item.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(statsAutoRepairProvider);
    final stats = ref.watch(monthStatsProvider);
    final trend = ref.watch(trendProvider).valueOrNull ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nuestra casa'),
        bottom: const MonthSwitcher(),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Nuevo gasto',
        onPressed: () => context.push(Routes.newExpense),
        child: const Icon(Icons.add),
      ),
      body: AsyncBody<MonthlyStats>(
        value: stats,
        data: (s) {
          final previous = trend.length >= 2 ? trend[trend.length - 2] : null;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              _TotalCard(stats: s, previous: previous),
              const SizedBox(height: 12),
              _BalanceCard(stats: s),
              const _ShoppingReminder(),
              if (s.totalMinor > 0) ...[
                const SizedBox(height: 12),
                _CardSection(
                  title: 'En qué se fue',
                  child: CategoryPieChart(
                    byCategory: s.byCategory,
                    lookup: ref.watch(categoryLookupProvider),
                  ),
                ),
                const SizedBox(height: 12),
                _TopCategory(stats: s),
                const SizedBox(height: 12),
                _CardSection(
                  title: 'Fijos y variables',
                  child: FixedVariableSummary(stats: s, previous: previous),
                ),
              ],
              if (trend.any((m) => m.totalMinor > 0 || m.incomeMinor > 0)) ...[
                const SizedBox(height: 12),
                _CardSection(
                  title: 'Ingresos y gastos, últimos 6 meses',
                  child: MonthlyTrendChart(months: trend),
                ),
              ],
              if (trend.where((m) => m.totalMinor > 0).length >= 2) ...[
                const SizedBox(height: 12),
                _CardSection(
                  title: 'Fijos y variables, últimos 6 meses',
                  child: FixedVariableTrendChart(months: trend),
                ),
              ],
              if (s.totalMinor == 0)
                const Padding(
                  padding: EdgeInsets.only(top: 32),
                  child: EmptyState(
                    icon: Icons.insights_outlined,
                    title: 'Todavía no hay gastos este mes',
                    message: 'Los resúmenes y gráficos aparecen al cargar '
                        'el primer gasto.',
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.stats, required this.previous});

  final MonthlyStats stats;
  final MonthlyStats? previous;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prev = previous?.totalMinor ?? 0;
    final diff = stats.totalMinor - prev;
    final pct = prev == 0 ? null : (diff * 100 / prev).round();

    return Card(
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Gasto del hogar',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              Money.format(stats.totalMinor),
              style: theme.textTheme.displaySmall?.copyWith(
                color: theme.colorScheme.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              [
                '${stats.expenseCount} '
                    '${stats.expenseCount == 1 ? 'gasto' : 'gastos'}',
                if (pct != null)
                  diff <= 0
                      ? '${pct.abs()} % menos que el mes anterior'
                      : '$pct % más que el mes anterior',
              ].join(' · '),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Aviso de lo que falta comprar.
class _ShoppingReminder extends ConsumerWidget {
  const _ShoppingReminder();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = (ref.watch(shoppingItemsProvider).valueOrNull ?? const [])
        .where((i) => i.status != ShoppingStatus.inCart)
        .toList();
    if (items.isEmpty) return const SizedBox.shrink();
    final names = items.take(4).map((i) => i.name).join(', ');
    final more = items.length > 4 ? ' y ${items.length - 4} más' : '';
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        child: ListTile(
          leading: Badge(
            label: Text('${items.length}'),
            child: const Icon(Icons.shopping_cart_outlined),
          ),
          title: Text(
            items.length == 1
                ? 'Falta 1 cosa del súper'
                : 'Faltan ${items.length} cosas del súper',
          ),
          subtitle: Text('$names$more'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go(Routes.shopping),
        ),
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.stats});

  final MonthlyStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balance = stats.balanceMinor;
    final (IconData icon, String text, Color color) = stats.incomeMinor == 0
        ? (
            Icons.add_card_outlined,
            'Cargá los ingresos del mes',
            theme.colorScheme.primary,
          )
        : balance >= 0
            ? (
                Icons.savings_outlined,
                'Les quedan ${Money.format(balance)}',
                AppTheme.positive,
              )
            : (
                Icons.warning_amber_outlined,
                'Gastaron ${Money.format(-balance)} más de lo que entró',
                theme.colorScheme.error,
              );
    return Card(
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(text, style: TextStyle(color: color)),
        subtitle: stats.incomeMinor == 0
            ? null
            : Text('Ingresos ${Money.format(stats.incomeMinor)}'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.go(Routes.balance),
      ),
    );
  }
}

class _TopCategory extends ConsumerWidget {
  const _TopCategory({required this.stats});

  final MonthlyStats stats;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final top = stats.byCategory.entries.fold<MapEntry<String, int>?>(
      null,
      (best, e) => best == null || e.value > best.value ? e : best,
    );
    if (top == null) return const SizedBox.shrink();
    final category = ref.watch(categoryLookupProvider)(top.key);
    final share = (top.value * 100 / stats.totalMinor).round();
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: category.color.withValues(alpha: 0.15),
          foregroundColor: category.color,
          child: Icon(category.icon),
        ),
        title: Text('${category.label} es lo que más pesa'),
        subtitle: Text('${Money.format(top.value)} · $share % del mes'),
      ),
    );
  }
}

class _CardSection extends StatelessWidget {
  const _CardSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 16),
              child,
            ],
          ),
        ),
      );
}
