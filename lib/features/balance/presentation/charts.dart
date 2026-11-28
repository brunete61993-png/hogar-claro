import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../core/money/money.dart';
import '../../../core/utils/strings.dart';
import '../../../core/widgets/common.dart';
import '../../expenses/domain/expense_category.dart';
import '../domain/balance.dart';

/// Abrevia importes para ejes: 12500000 → "125k".
String _compact(double units) {
  if (units >= 1000000) return '${(units / 1000000).toStringAsFixed(1)}M';
  if (units >= 1000) return '${(units / 1000).round()}k';
  return units.round().toString();
}

/// Torta de gasto por categoría con leyenda.
class CategoryPieChart extends StatelessWidget {
  const CategoryPieChart({super.key, required this.byCategory});

  final Map<String, int> byCategory;

  @override
  Widget build(BuildContext context) {
    final entries = byCategory.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = entries.fold<int>(0, (s, e) => s + e.value);
    if (total == 0) return const SizedBox.shrink();
    final theme = Theme.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final chart = SizedBox.square(
          dimension: 160,
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 44,
              sections: [
                for (final e in entries)
                  PieChartSectionData(
                    value: e.value.toDouble(),
                    color: ExpenseCategory.fromId(e.key).color,
                    radius: 30,
                    showTitle: false,
                  ),
              ],
            ),
          ),
        );
        final legend = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final e in entries.take(6))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: ExpenseCategory.fromId(e.key).color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        ExpenseCategory.fromId(e.key).label,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '${(e.value * 100 / total).round()} %',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
          ],
        );
        return Row(
          children: [
            chart,
            const SizedBox(width: 20),
            Expanded(child: legend),
          ],
        );
      },
    );
  }
}

/// Barras de gasto total de los últimos meses.
class MonthlyTrendChart extends StatelessWidget {
  const MonthlyTrendChart({super.key, required this.months});

  final List<MonthlyStats> months;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxMinor =
        months.fold<int>(0, (m, s) => s.totalMinor > m ? s.totalMinor : m);
    final maxY = maxMinor == 0 ? 1.0 : maxMinor / Money.minorPerUnit * 1.15;

    return SizedBox(
      height: 180,
      child: BarChart(
        BarChartData(
          maxY: maxY,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipItem: (group, _, rod, __) => BarTooltipItem(
                Money.format(months[group.x].totalMinor),
                TextStyle(color: theme.colorScheme.onInverseSurface),
              ),
            ),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                getTitlesWidget: (value, meta) => value == meta.max
                    ? const SizedBox.shrink()
                    : Text(_compact(value), style: theme.textTheme.bodySmall),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, _) {
                  final i = value.toInt();
                  if (i < 0 || i >= months.length) return const SizedBox();
                  final label = months[i].month.label.split(' ').first;
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      label.substring(0, 3).capitalized,
                      style: theme.textTheme.bodySmall,
                    ),
                  );
                },
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < months.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: months[i].totalMinor / Money.minorPerUnit,
                    width: 18,
                    color: i == months.length - 1
                        ? theme.colorScheme.primary
                        : theme.colorScheme.primary.withValues(alpha: 0.35),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(6),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Por integrante: cuánto aportó (pagó) frente a cuánto le correspondía.
class ContributionChart extends StatelessWidget {
  const ContributionChart({
    super.key,
    required this.stats,
    required this.names,
  });

  final MonthlyStats stats;
  final Map<String, String> names;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final uids = {...stats.paidBy.keys, ...stats.consumedBy.keys}.toList()
      ..sort((a, b) => (names[a] ?? '').compareTo(names[b] ?? ''));
    if (uids.isEmpty) return const SizedBox.shrink();

    final maxMinor = [
      ...stats.paidBy.values,
      ...stats.consumedBy.values,
    ].fold<int>(0, (m, v) => v > m ? v : m);
    final maxY = maxMinor == 0 ? 1.0 : maxMinor / Money.minorPerUnit * 1.15;
    final paidColor = theme.colorScheme.primary;
    final consumedColor = theme.colorScheme.tertiary;

    return Column(
      children: [
        SizedBox(
          height: 200,
          child: BarChart(
            BarChartData(
              maxY: maxY,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipItem: (group, _, rod, rodIndex) => BarTooltipItem(
                    '${rodIndex == 0 ? 'Aportó' : 'Le tocó'}\n'
                    '${Money.format((rod.toY * Money.minorPerUnit).round())}',
                    TextStyle(color: theme.colorScheme.onInverseSurface),
                  ),
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 40,
                    getTitlesWidget: (value, meta) => value == meta.max
                        ? const SizedBox.shrink()
                        : Text(
                            _compact(value),
                            style: theme.textTheme.bodySmall,
                          ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 28,
                    getTitlesWidget: (value, _) {
                      final i = value.toInt();
                      if (i < 0 || i >= uids.length) return const SizedBox();
                      final name = names[uids[i]] ?? 'Ex integrante';
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          name.split(' ').first,
                          style: theme.textTheme.bodySmall,
                        ),
                      );
                    },
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < uids.length; i++)
                  BarChartGroupData(
                    x: i,
                    barsSpace: 4,
                    barRods: [
                      BarChartRodData(
                        toY: (stats.paidBy[uids[i]] ?? 0) / Money.minorPerUnit,
                        width: 14,
                        color: paidColor,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                      BarChartRodData(
                        toY: (stats.consumedBy[uids[i]] ?? 0) /
                            Money.minorPerUnit,
                        width: 14,
                        color: consumedColor,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _LegendDot(color: paidColor, label: 'Aportó'),
            const SizedBox(width: 20),
            _LegendDot(color: consumedColor, label: 'Le tocó'),
          ],
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      );
}

/// Fila "Nombre ............ +$ 2.000" con color por signo.
class NetBalanceRow extends StatelessWidget {
  const NetBalanceRow({super.key, required this.name, required this.net});

  final String name;
  final int net;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = net > 0
        ? const Color(0xFF2E7D32)
        : net < 0
            ? theme.colorScheme.error
            : theme.colorScheme.onSurfaceVariant;
    final caption = net > 0
        ? 'le deben'
        : net < 0
            ? 'debe'
            : 'al día';
    return ListTile(
      leading: MemberAvatar(name: name),
      title: Text(name),
      subtitle: Text(caption),
      trailing: Text(
        '${net > 0 ? '+' : net < 0 ? '−' : ''}${Money.format(net.abs())}',
        style: theme.textTheme.titleMedium?.copyWith(color: color),
      ),
    );
  }
}
