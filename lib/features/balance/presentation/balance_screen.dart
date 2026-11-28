import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../app/theme.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/month_switcher.dart';
import '../domain/balance.dart';
import '../../periods/presentation/close_month_sheet.dart';
import 'income_sheet.dart';

/// Ingresos − gastos del mes: cuánto entró, cuánto salió y cuánto queda.
class BalanceScreen extends ConsumerWidget {
  const BalanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(statsAutoRepairProvider);
    final stats = ref.watch(monthStatsProvider);
    final month = ref.watch(selectedMonthProvider);
    final isCurrentPeriod = month == ref.watch(currentPeriodProvider);
    final startedEarly = ref.watch(periodCalendarProvider).startedEarly(month);
    final incomes = ref.watch(monthIncomesProvider).valueOrNull ?? const [];
    final previous =
        ref.watch(previousMonthIncomesProvider).valueOrNull ?? const [];
    final members = ref.watch(membersProvider).valueOrNull ?? const [];
    final names = ref.watch(memberNamesProvider);
    final uid = ref.watch(currentUidProvider);
    String nameOf(String id) =>
        id == uid ? 'Vos' : names[id] ?? 'Ex integrante';
    // Se suma desde la lista de ingresos del mes: siempre coincide con lo
    // que se ve abajo, aunque los totales guardados estén desfasados.
    final incomeByMember = <String, int>{};
    for (final i in incomes) {
      incomeByMember[i.memberUid] = (incomeByMember[i.memberUid] ?? 0) + i.amountMinor;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Balance'),
        bottom: const MonthSwitcher(),
        actions: [
          if (isCurrentPeriod)
            TextButton.icon(
              icon: const Icon(Icons.event_available_outlined),
              label: const Text('Finalizar mes'),
              onPressed: () => showCloseMonthSheet(context),
            ),
          PopupMenuButton<String>(
            tooltip: 'Más opciones',
            onSelected: (action) => switch (action) {
              'reopen' => reopenMonth(context, ref, month),
              _ => _recompute(context, ref),
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'recompute',
                child: Text('Recalcular totales del mes'),
              ),
              if (startedEarly)
                const PopupMenuItem(
                  value: 'reopen',
                  child: Text('Volver a empezar el 1°'),
                ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Ingreso'),
        onPressed: () => showIncomeSheet(context),
      ),
      body: AsyncBody<MonthlyStats>(
        value: stats,
        data: (s) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            _SummaryCard(stats: s),
            const SizedBox(height: 12),
            _Section(
              title: 'Por persona',
              child: Column(
                children: [
                  for (final id in {
                    ...members.map((m) => m.uid),
                    ...incomeByMember.keys,
                    ...s.paidBy.keys,
                  })
                    ListTile(
                      leading: MemberAvatar(name: nameOf(id)),
                      title: Text(nameOf(id)),
                      subtitle: Text(
                        'Ingresó ${Money.format(incomeByMember[id] ?? 0)} · '
                        'Gastó ${Money.format(s.paidBy[id] ?? 0)}',
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _Section(
              title: 'Ingresos del mes',
              child: incomes.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Todavía no cargaron ingresos este mes. '
                            'Agregá los sueldos con el botón "Ingreso".',
                          ),
                          if (previous.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.replay),
                              label: Text(
                                'Repetir los ${previous.length} del mes anterior',
                              ),
                              onPressed: () => _repeatPrevious(
                                context,
                                ref,
                                previous,
                              ),
                            ),
                          ],
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        for (final i in incomes)
                          ListTile(
                            leading: CircleAvatar(
                              backgroundColor:
                                  AppTheme.positive.withValues(alpha: 0.12),
                              foregroundColor: AppTheme.positive,
                              child: Icon(i.type.icon),
                            ),
                            title: Text(i.title),
                            subtitle: Text(
                              '${nameOf(i.memberUid)} · '
                              '${DateFormat.MMMd('es').format(i.date)}',
                            ),
                            trailing: Text(
                              '+${Money.format(i.amountMinor)}',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(color: AppTheme.positive),
                            ),
                            onTap: () => showIncomeSheet(context, income: i),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _recompute(BuildContext context, WidgetRef ref) async {
    final month = ref.read(selectedMonthProvider);
    try {
      await ref
          .read(balanceRepositoryProvider)
          .recomputeMonth(month)
          .timeout(const Duration(seconds: 20));
      if (context.mounted) showMessage(context, 'Totales recalculados.');
    } on TimeoutException {
      if (context.mounted) {
        showMessage(context, 'Sin conexión: se recalcula al volver la señal.');
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _repeatPrevious(
    BuildContext context,
    WidgetRef ref,
    List<Income> previous,
  ) async {
    final month = ref.read(selectedMonthProvider);
    final total = previous.fold<int>(0, (s, i) => s + i.amountMinor);
    final ok = await confirm(
      context,
      title: 'Repetir ingresos',
      message: 'Se cargan ${previous.length} ingresos por '
          '${Money.format(total)}. Después podés editar el que haya cambiado.',
      confirmLabel: 'Repetir',
    );
    if (!ok || !context.mounted) return;
    final repo = ref.read(balanceRepositoryProvider);
    final uid = ref.read(currentUidProvider);
    for (final i in previous) {
      repo.saveIncome(
        i.copyToMonth(month),
        uid: uid,
        onFailure: (e) {
          if (context.mounted) showError(context, e);
        },
      );
    }
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.stats});

  final MonthlyStats stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final balance = stats.balanceMinor;
    final rate = stats.savingsRate;
    final spentShare = stats.incomeMinor == 0
        ? null
        : (stats.totalMinor / stats.incomeMinor).clamp(0.0, 1.0);

    Widget row(String label, String value, Color color) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
              Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(color: color),
              ),
            ],
          ),
        );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            row('Ingresos', '+${Money.format(stats.incomeMinor)}', AppTheme.positive),
            row('Gastos', '−${Money.format(stats.totalMinor)}', theme.colorScheme.error),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                  child: Text(
                    balance >= 0 ? 'Les queda' : 'Gastaron de más',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Text(
                  Money.format(balance.abs()),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: balanceColor(context, balance),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            if (spentShare != null) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: spentShare,
                  minHeight: 10,
                  color: spentShare >= 1
                      ? theme.colorScheme.error
                      : theme.colorScheme.primary,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                rate != null && rate >= 0
                    ? 'Gastaron el ${100 - rate} % de lo que entró · ahorro del $rate %'
                    : 'Los gastos superan los ingresos del mes',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ] else ...[
              const SizedBox(height: 8),
              Text(
                'Cargá los ingresos del mes para ver cuánto les queda.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(title, style: Theme.of(context).textTheme.titleMedium),
            ),
            child,
          ],
        ),
      );
}
