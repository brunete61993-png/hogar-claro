import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../core/money/money.dart';
import '../../../core/utils/strings.dart';
import '../../categories/domain/category.dart';
import '../domain/balance.dart';

/// Abrevia importes para ejes: 12500000 → "125k".
String _compact(double units) {
  if (units >= 1000000) return '${(units / 1000000).toStringAsFixed(1)}M';
  if (units >= 1000) return '${(units / 1000).round()}k';
  return units.round().toString();
}

/// Torta de gasto por categoría con leyenda.
class CategoryPieChart extends StatelessWidget {
  const CategoryPieChart({
    super.key,
    required this.byCategory,
    required this.lookup,
  });

  final Map<String, int> byCategory;
  final Category Function(String id) lookup;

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
                    color: lookup(e.key).color,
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
                        color: lookup(e.key).color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        lookup(e.key).label,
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

/// Ingresos frente a gastos de los últimos meses.
class MonthlyTrendChart extends StatelessWidget {
  const MonthlyTrendChart({super.key, required this.months});

  final List<MonthlyStats> months;

  static const incomeColor = Color(0xFF2E7D32);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final expenseColor = theme.colorScheme.error;
    final maxMinor = months.fold<int>(
      0,
      (m, s) => [m, s.totalMinor, s.incomeMinor].reduce((a, b) => a > b ? a : b),
    );
    final maxY = maxMinor == 0 ? 1.0 : maxMinor / Money.minorPerUnit * 1.15;

    return Column(
      children: [
        SizedBox(
          height: 190,
          child: BarChart(
            BarChartData(
              maxY: maxY,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipItem: (group, _, rod, rodIndex) {
                    final m = months[group.x];
                    return BarTooltipItem(
                      '${rodIndex == 0 ? 'Ingresos' : 'Gastos'}\n'
                      '${Money.format(rodIndex == 0 ? m.incomeMinor : m.totalMinor)}',
                      TextStyle(color: theme.colorScheme.onInverseSurface),
                    );
                  },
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
                    barsSpace: 3,
                    barRods: [
                      BarChartRodData(
                        toY: months[i].incomeMinor / Money.minorPerUnit,
                        width: 10,
                        color: incomeColor,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                      BarChartRodData(
                        toY: months[i].totalMinor / Money.minorPerUnit,
                        width: 10,
                        color: expenseColor,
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
            const _LegendDot(color: incomeColor, label: 'Ingresos'),
            const SizedBox(width: 20),
            _LegendDot(color: expenseColor, label: 'Gastos'),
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
