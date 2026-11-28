import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/month_switcher.dart';
import '../domain/balance.dart';
import 'charts.dart';
import 'settle_up_sheet.dart';

class BalanceScreen extends ConsumerWidget {
  const BalanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(monthStatsProvider);
    final ledger = ref.watch(ledgerProvider).valueOrNull ?? const {};
    final settlements = ref.watch(monthSettlementsProvider).valueOrNull ?? const [];
    final names = ref.watch(memberNamesProvider);
    final uid = ref.watch(currentUidProvider);
    final canEdit = ref.watch(currentRoleProvider).canEdit;
    String nameOf(String id) =>
        id == uid ? 'Vos' : names[id] ?? 'Ex integrante';

    final debts = BalanceEngine.simplify(ledger);

    return Scaffold(
      appBar: AppBar(title: const Text('Balance')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // ---- Deuda acumulada (todas las fechas) ----
          _Section(
            title: 'Para quedar a mano',
            subtitle: 'Saldo acumulado de todos los meses.',
            child: debts.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle_outline, color: Color(0xFF2E7D32)),
                        SizedBox(width: 12),
                        Expanded(child: Text('Están todos al día.')),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      for (final d in debts)
                        ListTile(
                          leading: const Icon(Icons.arrow_forward),
                          title: Text(
                            d.from == uid
                                ? 'Le debés a ${nameOf(d.to)}'
                                : d.to == uid
                                    ? '${nameOf(d.from)} te debe'
                                    : '${nameOf(d.from)} le debe a ${nameOf(d.to)}',
                          ),
                          subtitle: Text(Money.format(d.amountMinor)),
                          trailing: canEdit
                              ? FilledButton.tonal(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 40),
                                  ),
                                  onPressed: () =>
                                      showSettleUpSheet(context, debt: d),
                                  child: const Text('Saldar'),
                                )
                              : null,
                        ),
                    ],
                  ),
          ),

          const SizedBox(height: 8),
          const MonthSwitcher(),

          // ---- Balance del mes ----
          AsyncBody<MonthlyStats>(
            value: stats,
            data: (s) {
              if (s.expenseCount == 0 && s.net.values.every((v) => v == 0)) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: EmptyState(
                    icon: Icons.balance_outlined,
                    title: 'Sin movimientos este mes',
                  ),
                );
              }
              final ids = {...s.paidBy.keys, ...s.consumedBy.keys, ...s.net.keys}
                  .toList()
                ..sort((a, b) => nameOf(a).compareTo(nameOf(b)));
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Section(
                    title: 'Aportes del mes',
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 16, 16, 12),
                      child: ContributionChart(
                        stats: s,
                        names: {for (final id in ids) id: nameOf(id)},
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _Section(
                    title: 'Detalle por integrante',
                    child: Column(
                      children: [
                        for (final id in ids)
                          _MemberMonthRow(
                            name: nameOf(id),
                            paid: s.paidBy[id] ?? 0,
                            consumed: s.consumedBy[id] ?? 0,
                            net: s.net[id] ?? 0,
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),

          if (settlements.isNotEmpty) ...[
            const SizedBox(height: 16),
            _Section(
              title: 'Pagos entre integrantes',
              child: Column(
                children: [
                  for (final p in settlements)
                    ListTile(
                      leading: const Icon(Icons.swap_horiz),
                      title: Text('${nameOf(p.fromUid)} → ${nameOf(p.toUid)}'),
                      subtitle: Text(
                        [
                          DateFormat.MMMd('es').format(p.date),
                          if (p.note != null) p.note!,
                        ].join(' · '),
                      ),
                      trailing: Text(Money.format(p.amountMinor)),
                      onLongPress: canEdit && p.id != null
                          ? () => _deleteSettlement(context, ref, p)
                          : null,
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _deleteSettlement(
    BuildContext context,
    WidgetRef ref,
    Settlement p,
  ) async {
    final ok = await confirm(
      context,
      title: 'Anular pago',
      message: 'Se eliminará este pago y se recalcularán los saldos.',
      confirmLabel: 'Anular',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref
          .read(balanceRepositoryProvider)
          .deleteSettlement(ref.read(currentHouseholdIdProvider), p.id!);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, this.subtitle, required this.child});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(title, style: theme.textTheme.titleMedium),
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
              child: Text(
                subtitle!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          child,
        ],
      ),
    );
  }
}

class _MemberMonthRow extends StatelessWidget {
  const _MemberMonthRow({
    required this.name,
    required this.paid,
    required this.consumed,
    required this.net,
  });

  final String name;
  final int paid;
  final int consumed;
  final int net;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        NetBalanceRow(name: name, net: net),
        Padding(
          padding: const EdgeInsets.fromLTRB(72, 0, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Aportó ${Money.format(paid)}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              Text(
                'Le tocó ${Money.format(consumed)}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
