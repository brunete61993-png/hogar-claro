import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/router.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/month_switcher.dart';
import '../../balance/domain/balance.dart';
import '../../balance/presentation/charts.dart';
import '../../expenses/domain/expense_category.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final household = ref.watch(currentHouseholdProvider).valueOrNull;
    final stats = ref.watch(monthStatsProvider);
    final trend = ref.watch(trendProvider).valueOrNull ?? const [];
    final ledger = ref.watch(ledgerProvider).valueOrNull ?? const {};
    final uid = ref.watch(currentUidProvider);
    final canEdit = ref.watch(currentRoleProvider).canEdit;

    return Scaffold(
      appBar: AppBar(
        title: Text(household?.name ?? 'Resumen'),
        bottom: const MonthSwitcher(),
      ),
      floatingActionButton: canEdit
          ? FloatingActionButton(
              tooltip: 'Nuevo gasto',
              onPressed: () => context.push(Routes.newExpense),
              child: const Icon(Icons.add),
            )
          : null,
      body: AsyncBody<MonthlyStats>(
        value: stats,
        data: (s) {
          final previous = trend.length >= 2 ? trend[trend.length - 2] : null;
          final myNet = ledger[uid] ?? 0;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              _TotalCard(stats: s, previous: previous),
              const SizedBox(height: 12),
              _MyPositionCard(net: myNet),
              if (s.totalMinor > 0) ...[
                const SizedBox(height: 12),
                _CardSection(
                  title: 'En qué se fue',
                  child: CategoryPieChart(byCategory: s.byCategory),
                ),
                const SizedBox(height: 12),
                _TopCategory(stats: s),
              ],
              if (trend.any((m) => m.totalMinor > 0)) ...[
                const SizedBox(height: 12),
                _CardSection(
                  title: 'Últimos 6 meses',
                  child: MonthlyTrendChart(months: trend),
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

class _MyPositionCard extends StatelessWidget {
  const _MyPositionCard({required this.net});

  final int net;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, text, color) = net > 0
        ? (
            Icons.south_west,
            'Te deben ${Money.format(net)}',
            const Color(0xFF2E7D32),
          )
        : net < 0
            ? (
                Icons.north_east,
                'Debés ${Money.format(-net)}',
                theme.colorScheme.error,
              )
            : (
                Icons.check_circle_outline,
                'Estás al día con el hogar',
                theme.colorScheme.primary,
              );
    return Card(
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(text, style: TextStyle(color: color)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.go(Routes.balance),
      ),
    );
  }
}

class _TopCategory extends StatelessWidget {
  const _TopCategory({required this.stats});

  final MonthlyStats stats;

  @override
  Widget build(BuildContext context) {
    final top = stats.byCategory.entries.fold<MapEntry<String, int>?>(
      null,
      (best, e) => best == null || e.value > best.value ? e : best,
    );
    if (top == null) return const SizedBox.shrink();
    final category = ExpenseCategory.fromId(top.key);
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
