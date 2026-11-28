import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../core/money/money.dart';
import '../../../core/utils/month_key.dart';
import '../../../core/utils/strings.dart';
import '../../../core/widgets/common.dart';

/// "Finalizar mes": cuando cobran antes de fin de mes, el mes siguiente
/// arranca ese día. Muestra el cierre del mes y mueve lo cargado desde esa
/// fecha al mes nuevo.
Future<void> showCloseMonthSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _CloseMonthSheet(),
    );

/// Deshace un "Finalizar mes": [month] vuelve a empezar el día 1.
Future<void> reopenMonth(BuildContext context, WidgetRef ref, MonthKey month) async {
  final calendar = ref.read(periodCalendarProvider);
  final ok = await confirm(
    context,
    title: 'Volver a empezar el 1°',
    message: '${month.label.capitalized} empezó el '
        '${DateFormat.MMMMd('es').format(calendar.startOf(month))}. '
        'Si lo deshacés, lo cargado antes del 1° vuelve a '
        '${month.previous.label}.',
    confirmLabel: 'Deshacer',
  );
  if (!ok || !context.mounted) return;
  try {
    await ref
        .read(periodRepositoryProvider)
        .reopen(month, uid: ref.read(currentUidProvider));
    final balance = ref.read(balanceRepositoryProvider);
    await balance.recomputeMonth(month.previous);
    await balance.recomputeMonth(month);
    if (context.mounted) showMessage(context, 'Listo, el mes vuelve a empezar el 1°.');
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

class _CloseMonthSheet extends ConsumerStatefulWidget {
  const _CloseMonthSheet();

  @override
  ConsumerState<_CloseMonthSheet> createState() => _CloseMonthSheetState();
}

class _CloseMonthSheetState extends ConsumerState<_CloseMonthSheet> {
  late final MonthKey _month = ref.read(currentPeriodProvider);
  DateTime _nextStart = DateTime.now();
  bool _busy = false;

  Future<void> _pickDate() async {
    final calendar = ref.read(periodCalendarProvider);
    final first = calendar.startOf(_month).add(const Duration(days: 1));
    final picked = await showDatePicker(
      context: context,
      initialDate: _nextStart.isBefore(first) ? first : _nextStart,
      firstDate: first,
      lastDate: _month.next.start,
      helpText: '¿Desde qué día empieza ${_month.next.label}?',
    );
    if (picked != null) setState(() => _nextStart = picked);
  }

  Future<void> _close() async {
    final calendar = ref.read(periodCalendarProvider);
    final problem = calendar.validateClose(_month, _nextStart);
    if (problem != null) {
      showMessage(context, problem);
      return;
    }
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref.read(periodRepositoryProvider).closeMonth(
            _month,
            _nextStart,
            uid: ref.read(currentUidProvider),
          );
      final balance = ref.read(balanceRepositoryProvider);
      await balance.recomputeMonth(_month);
      await balance.recomputeMonth(_month.next);
      ref.read(selectedMonthProvider.notifier).state = _month.next;
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${_month.label.capitalized} cerrado. Ya están en '
            '${_month.next.label}.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stats = ref.watch(monthStatsProvider).valueOrNull;
    final showingThisMonth = ref.watch(selectedMonthProvider) == _month;
    final lastDay = _nextStart.subtract(const Duration(days: 1));

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Finalizar ${_month.label.split(' ').first}',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              '¿Cobraron antes? Desde el día que elijas, todo lo que carguen '
              '(sueldos incluidos) cuenta para ${_month.next.label}.',
            ),
            if (showingThisMonth && stats != null && !stats.isEmpty) ...[
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Cómo cierra el mes', style: theme.textTheme.titleSmall),
                      const SizedBox(height: 8),
                      _row('Ingresos', Money.format(stats.incomeMinor)),
                      _row('Gastos', Money.format(stats.totalMinor)),
                      _row('Fijos', Money.format(stats.fixedMinor)),
                      _row('Variables', Money.format(stats.variableMinor)),
                      const Divider(),
                      _row(
                        stats.balanceMinor >= 0 ? 'Les quedó' : 'Gastaron de más',
                        Money.format(stats.balanceMinor.abs()),
                        bold: true,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              icon: const Icon(Icons.event_outlined),
              label: Text(
                '${_month.next.label.split(' ').first.capitalized} empieza el '
                '${DateFormat.MMMMd('es').format(_nextStart)}',
              ),
              onPressed: _busy ? null : _pickDate,
            ),
            const SizedBox(height: 4),
            Text(
              '${_month.label.split(' ').first.capitalized} termina el '
              '${DateFormat.MMMMd('es').format(lastDay)}.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _close,
              child: _busy
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : Text('Finalizar ${_month.label.split(' ').first}'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) {
    final style = bold
        ? Theme.of(context).textTheme.titleMedium
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style),
        ],
      ),
    );
  }
}
