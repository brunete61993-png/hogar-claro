import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/common.dart';
import '../domain/balance.dart';

/// Alta o edición de un ingreso. Con [income] nulo crea uno nuevo.
Future<void> showIncomeSheet(BuildContext context, {Income? income}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _IncomeSheet(original: income),
    );

class _IncomeSheet extends ConsumerStatefulWidget {
  const _IncomeSheet({this.original});

  final Income? original;

  @override
  ConsumerState<_IncomeSheet> createState() => _IncomeSheetState();
}

class _IncomeSheetState extends ConsumerState<_IncomeSheet> {
  late final _amount = TextEditingController(
    text: widget.original == null ? '' : Money.toInput(widget.original!.amountMinor),
  );
  late final _description =
      TextEditingController(text: widget.original?.description ?? '');
  late IncomeType _type = widget.original?.type ?? IncomeType.salary;
  late String _member =
      widget.original?.memberUid ?? ref.read(currentUidProvider);
  late DateTime _date = widget.original?.date ?? _defaultDate();
  String? _error;

  /// Hoy si se está viendo el mes actual; si no, el primer día del mes elegido.
  DateTime _defaultDate() {
    final month = ref.read(selectedMonthProvider);
    return month == ref.read(currentPeriodProvider)
        ? DateTime.now()
        : ref.read(periodCalendarProvider).startOf(month);
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  void _save() {
    final amount = Money.parse(_amount.text);
    if (amount == null) {
      setState(() => _error = 'Importe no válido');
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    ref.read(balanceRepositoryProvider).saveIncome(
          Income(
            id: widget.original?.id,
            description: _description.text,
            type: _type,
            amountMinor: amount,
            memberUid: _member,
            date: _date,
            periodKey: ref.read(periodCalendarProvider).periodOf(_date).id,
          ),
          previous: widget.original,
          uid: ref.read(currentUidProvider),
          onFailure: (e) => messenger.showSnackBar(
            SnackBar(content: Text('No se guardó el ingreso: ${e.message}')),
          ),
        );
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final original = widget.original!;
    final ok = await confirm(
      context,
      title: 'Eliminar ingreso',
      message: '${original.title} por ${Money.format(original.amountMinor)}.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    ref.read(balanceRepositoryProvider).deleteIncome(
          original,
          onFailure: (e) => messenger.showSnackBar(
            SnackBar(content: Text('No se eliminó: ${e.message}')),
          ),
        );
    Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final members = ref.watch(membersProvider).valueOrNull ?? const [];
    final uid = ref.watch(currentUidProvider);
    final ids = {...members.map((m) => m.uid), _member}.toList();
    final names = ref.watch(memberNamesProvider);
    String nameOf(String id) =>
        id == uid ? '${names[id] ?? 'Vos'} (vos)' : names[id] ?? 'Ex integrante';

    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.original == null ? 'Nuevo ingreso' : 'Editar ingreso',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                if (widget.original != null)
                  IconButton(
                    tooltip: 'Eliminar',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _delete,
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amount,
              autofocus: widget.original == null,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d,\.]')),
              ],
              style: theme.textTheme.headlineSmall,
              decoration: InputDecoration(
                labelText: 'Importe',
                prefixText: r'$ ',
                errorText: _error,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                for (final t in IncomeType.values)
                  ChoiceChip(
                    avatar: Icon(t.icon, size: 18),
                    label: Text(t.label),
                    selected: t == _type,
                    onSelected: (_) => setState(() => _type = t),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _member,
              decoration: const InputDecoration(labelText: '¿De quién?'),
              items: [
                for (final id in ids)
                  DropdownMenuItem(value: id, child: Text(nameOf(id))),
              ],
              onChanged: (v) => setState(() => _member = v ?? _member),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _description,
                    maxLength: 60,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Detalle (opcional)',
                      hintText: 'Ej.: Sueldo noviembre',
                      counterText: '',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 56)),
                  icon: const Icon(Icons.event_outlined),
                  label: Text(DateFormat.MMMd('es').format(_date)),
                  onPressed: _pickDate,
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _save,
              child: Text(widget.original == null ? 'Guardar ingreso' : 'Guardar cambios'),
            ),
          ],
        ),
      ),
    );
  }
}
