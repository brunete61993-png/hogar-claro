import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/money/money.dart';
import '../../../core/utils/month_key.dart';
import '../../../core/utils/strings.dart';
import '../../../core/widgets/common.dart';
import '../domain/shopping_item.dart';

/// Cuántas veces se compra cada producto por mes, cuánto cuesta en
/// promedio, y la compra grande del mes armada con esas cantidades.
class ConsumptionScreen extends ConsumerStatefulWidget {
  const ConsumptionScreen({super.key});

  @override
  ConsumerState<ConsumptionScreen> createState() => _ConsumptionScreenState();
}

class _ConsumptionScreenState extends ConsumerState<ConsumptionScreen> {
  late MonthKey _month = ref.read(currentPeriodProvider);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final productsAsync = ref.watch(allProductsProvider);
    final isCurrent = _month == ref.watch(currentPeriodProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Consumo'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Mes anterior',
                icon: const Icon(Icons.chevron_left),
                onPressed: () => setState(() => _month = _month.previous),
              ),
              Text(_month.label.capitalized, style: theme.textTheme.titleMedium),
              IconButton(
                tooltip: 'Mes siguiente',
                icon: const Icon(Icons.chevron_right),
                onPressed: isCurrent ? null : () => setState(() => _month = _month.next),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.playlist_add),
        label: const Text('Armar compra del mes'),
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => const _MonthlyPlanSheet(),
        ),
      ),
      body: AsyncBody<List<FrequentProduct>>(
        value: productsAsync,
        data: (all) {
          final bought = all.where((p) => p.boughtIn(_month) > 0).toList()
            ..sort((a, b) {
              final byTimes = b.boughtIn(_month).compareTo(a.boughtIn(_month));
              return byTimes != 0 ? byTimes : a.name.compareTo(b.name);
            });
          if (bought.isEmpty) {
            return const EmptyState(
              icon: Icons.insights_outlined,
              title: 'Sin compras registradas este mes',
              message: 'Se cuentan al tocar "Terminar compra" en la lista. '
                  'Si cargás el precio de cada producto, también ves cuánto '
                  'se gasta en cada uno.',
            );
          }
          final times = bought.fold<int>(0, (s, p) => s + p.boughtIn(_month));
          final spent = bought.fold<int>(0, (s, p) => s + p.spentIn(_month));
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: _Stat(
                          label: 'Productos distintos',
                          value: '${bought.length}',
                        ),
                      ),
                      Expanded(
                        child: _Stat(label: 'Veces comprados', value: '$times'),
                      ),
                      Expanded(
                        child: _Stat(
                          label: 'Con precio',
                          value: spent == 0 ? '—' : Money.format(spent),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final p in bought) _ProductRow(product: p, month: _month),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(value, style: theme.textTheme.titleLarge),
        Text(
          label,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({required this.product, required this.month});

  final FrequentProduct product;
  final MonthKey month;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final times = product.boughtIn(month);
    final avg = product.averagePerMonth(month);
    final spent = product.spentIn(month);
    final estimate = product.estimatedMonthlyMinor(month);
    return ListTile(
      leading: CircleAvatar(child: Text('$times')),
      title: Text(product.name),
      subtitle: Text(
        [
          '$times ${times == 1 ? 'vez' : 'veces'} este mes',
          'promedio ${_fmt(avg)}/mes',
          if (product.lastPriceMinor != null)
            '${Money.format(product.lastPriceMinor!)} c/u',
        ].join(' · '),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (spent > 0)
            Text(Money.format(spent), style: theme.textTheme.titleSmall),
          if (estimate != null)
            Text(
              '~${Money.format(estimate)}/mes',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

/// 3.5 → "3,5"; 4.0 → "4".
String _fmt(double v) {
  final r = (v * 10).round() / 10;
  return r == r.roundToDouble()
      ? r.toStringAsFixed(0)
      : r.toStringAsFixed(1).replaceAll('.', ',');
}

/// Compra grande del mes: sugiere cada producto con la cantidad que usan
/// por mes (promedio de los últimos 3 meses).
class _MonthlyPlanSheet extends ConsumerStatefulWidget {
  const _MonthlyPlanSheet();

  @override
  ConsumerState<_MonthlyPlanSheet> createState() => _MonthlyPlanSheetState();
}

class _MonthlyPlanSheetState extends ConsumerState<_MonthlyPlanSheet> {
  final Set<String> _unchecked = {};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final month = ref.watch(currentPeriodProvider);
    final products = ref.watch(allProductsProvider).valueOrNull ?? const [];
    final suggestions = products
        .map((p) => (product: p, avg: p.averagePerMonth(month)))
        .where((s) => s.avg >= 0.5)
        .toList()
      ..sort((a, b) => b.avg.compareTo(a.avg));
    final selected =
        suggestions.where((s) => !_unchecked.contains(s.product.name)).toList();
    final estimate = selected.fold<int>(0, (sum, s) {
      final price = s.product.lastPriceMinor;
      return price == null ? sum : sum + price * s.avg.round().clamp(1, 99);
    });

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Compra del mes', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  'Lo que compran seguido, con la cantidad que usan por mes '
                  '(promedio de los últimos 3 meses). Destildá lo que no '
                  'quieras sumar.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Expanded(
            child: suggestions.isEmpty
                ? const EmptyState(
                    icon: Icons.hourglass_empty,
                    title: 'Todavía no hay historial',
                    message: 'Después de algunas compras terminadas, acá '
                        'aparece la lista sugerida.',
                  )
                : ListView(
                    controller: scroll,
                    children: [
                      for (final s in suggestions)
                        CheckboxListTile(
                          value: !_unchecked.contains(s.product.name),
                          onChanged: (v) => setState(() {
                            v == true
                                ? _unchecked.remove(s.product.name)
                                : _unchecked.add(s.product.name);
                          }),
                          title: Text(s.product.name),
                          subtitle: Text(
                            'Usan ${_fmt(s.avg)} por mes'
                            '${s.product.lastPriceMinor == null ? '' : ' · ${Money.format(s.product.lastPriceMinor!)} c/u'}',
                          ),
                          secondary: CircleAvatar(
                            child: Text('×${s.avg.round().clamp(1, 99)}'),
                          ),
                        ),
                    ],
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: FilledButton(
                onPressed: selected.isEmpty
                    ? null
                    : () {
                        final messenger = ScaffoldMessenger.of(context);
                        ref.read(shoppingRepositoryProvider).addMany(
                          {
                            for (final s in selected)
                              s.product.name: '×${s.avg.round().clamp(1, 99)}',
                          },
                          uid: ref.read(currentUidProvider),
                        );
                        Navigator.pop(context);
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              '${selected.length} productos agregados a la lista.',
                            ),
                          ),
                        );
                      },
                child: Text(
                  estimate > 0
                      ? 'Agregar ${selected.length} a la lista · ~${Money.format(estimate)}'
                      : 'Agregar ${selected.length} a la lista',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
