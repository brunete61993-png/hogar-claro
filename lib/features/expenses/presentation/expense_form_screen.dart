import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/common.dart';
import '../domain/expense.dart';
import '../domain/expense_nature.dart';
import '../../categories/presentation/category_dialogs.dart';
import '../domain/split.dart';

/// Alta y edición de gastos. Con [expenseId] nulo crea uno nuevo.
///
/// La casa comparte un solo presupuesto (ingresos − gastos), así que el
/// gasto no se reparte entre personas: solo se registra quién lo pagó.
class ExpenseFormScreen extends ConsumerStatefulWidget {
  const ExpenseFormScreen({super.key, this.expenseId});

  final String? expenseId;

  @override
  ConsumerState<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends ConsumerState<ExpenseFormScreen> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _description = TextEditingController();
  final _merchant = TextEditingController();

  bool _loading = false;
  Expense? _original;
  String _category = 'supermarket';
  ExpenseNature _nature = ExpenseNature.variable;

  /// Si el usuario eligió fijo/variable a mano, cambiar la categoría ya no
  /// lo modifica.
  bool _natureTouched = false;
  DateTime _date = DateTime.now();
  String? _paidBy;

  bool get _isEdit => widget.expenseId != null;

  @override
  void initState() {
    super.initState();
    _paidBy = ref.read(currentUidProvider);
    final month = ref.read(selectedMonthProvider);
    // Si se está viendo otro mes, el gasto va a ese mes.
    if (month != ref.read(currentPeriodProvider)) {
      _date = ref.read(periodCalendarProvider).startOf(month);
    }
    if (_isEdit) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final expense = await ref
        .read(expenseRepositoryProvider)
        .watchOne(widget.expenseId!)
        .first;
    if (!mounted) return;
    if (expense == null) {
      showMessage(context, 'El gasto ya no existe.');
      context.pop();
      return;
    }
    setState(() {
      _original = expense;
      _loading = false;
      _amount.text = Money.toInput(expense.amountMinor);
      _description.text = expense.description;
      _merchant.text = expense.merchant ?? '';
      _category = expense.categoryId;
      _nature = expense.nature;
      _natureTouched = true;
      _date = expense.date;
      _paidBy = expense.paidBy;
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    _merchant.dispose();
    super.dispose();
  }

  void _selectCategory(String id) => setState(() {
        _category = id;
        if (!_natureTouched) _nature = ExpenseNature.suggestedFor(id);
      });

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final uid = ref.read(currentUidProvider);
    final paidBy = _paidBy ?? uid;
    final amount = Money.parse(_amount.text)!;
    // Gasto de la casa: se registra a nombre de todos los integrantes.
    final members = ref.read(memberIdsProvider);
    final shares = SplitCalculator.equal(
      amount,
      members.isEmpty ? [paidBy] : members,
    );
    final expense = Expense(
      id: widget.expenseId,
      description: _description.text,
      merchant: _merchant.text,
      categoryId: _category,
      nature: _nature,
      amountMinor: amount,
      currency: householdCurrency,
      date: _date,
      kind: ExpenseKind.family,
      splitMode: SplitMode.equal,
      purchasedBy: paidBy,
      paidBy: paidBy,
      shares: shares,
      periodKey: ref.read(periodCalendarProvider).periodOf(_date).id,
    );
    final messenger = ScaffoldMessenger.of(context);
    ref.read(expenseRepositoryProvider).save(
          expense,
          previous: _original,
          uid: uid,
          onFailure: (e) => messenger.showSnackBar(
            SnackBar(content: Text('No se guardó el gasto: ${e.message}')),
          ),
        );
    context.pop();
  }

  Future<void> _delete() async {
    final original = _original;
    if (original == null) return;
    final ok = await confirm(
      context,
      title: 'Eliminar gasto',
      message: 'Se recalculará el balance del mes. No se puede deshacer.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    ref.read(expenseRepositoryProvider).delete(
          original,
          onFailure: (e) => messenger.showSnackBar(
            SnackBar(content: Text('No se eliminó: ${e.message}')),
          ),
        );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final theme = Theme.of(context);
    final members = ref.watch(membersProvider).valueOrNull ?? const [];
    final uid = ref.watch(currentUidProvider);
    final names = ref.watch(memberNamesProvider);
    final categories = ref.watch(categoriesProvider);
    final selected = ref.watch(categoryLookupProvider)(_category);
    String nameOf(String id) =>
        id == uid ? '${names[id] ?? 'Vos'} (vos)' : names[id] ?? 'Ex integrante';
    final payerOptions = {
      ...members.map((m) => m.uid),
      if (_paidBy != null) _paidBy!,
    }.toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Editar gasto' : 'Nuevo gasto'),
        actions: [
          if (_original != null)
            IconButton(
              tooltip: 'Eliminar',
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _save,
            child: Text(_isEdit ? 'Guardar cambios' : 'Guardar gasto'),
          ),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            TextFormField(
              controller: _amount,
              autofocus: !_isEdit,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d,\.]')),
              ],
              style: theme.textTheme.headlineMedium,
              decoration: const InputDecoration(
                labelText: 'Importe',
                prefixText: r'$ ',
              ),
              validator: (v) =>
                  Money.parse(v ?? '') == null ? 'Importe no válido' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _description,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Descripción',
                hintText: 'Ej.: Compra semanal',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _merchant,
                    textCapitalization: TextCapitalization.words,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      labelText: 'Comercio (opcional)',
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
            DropdownButtonFormField<String>(
              value: payerOptions.contains(_paidBy) ? _paidBy : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '¿Quién pagó?'),
              items: [
                for (final id in payerOptions)
                  DropdownMenuItem(value: id, child: Text(nameOf(id))),
              ],
              onChanged: (v) => setState(() => _paidBy = v),
              validator: (v) => v == null ? 'Elegí una persona' : null,
            ),
            const SizedBox(height: 16),
            SegmentedButton<ExpenseNature>(
              segments: [
                for (final n in ExpenseNature.values)
                  ButtonSegment(
                    value: n,
                    icon: Icon(n.icon),
                    label: Text(n.label),
                  ),
              ],
              selected: {_nature},
              onSelectionChanged: (v) => setState(() {
                _nature = v.first;
                _natureTouched = true;
              }),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Text(
                _nature == ExpenseNature.fixed
                    ? 'Se repite igual cada mes (alquiler, UTE, internet…).'
                    : 'Cambia de un mes a otro (súper, salidas, nafta…).',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 24, bottom: 8),
              child: Text('Categoría', style: theme.textTheme.titleSmall),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in categories)
                  GestureDetector(
                    // Mantener presionada una categoría propia para borrarla.
                    onLongPress: c.isCustom
                        ? () => confirmDeleteCategory(context, ref, c)
                        : null,
                    child: ChoiceChip(
                      avatar: Icon(c.icon, size: 18, color: c.color),
                      label: Text(c.label),
                      selected: c.id == _category,
                      onSelected: (_) => _selectCategory(c.id),
                    ),
                  ),
                if (!categories.any((c) => c.id == _category))
                  ChoiceChip(
                    avatar: Icon(selected.icon, size: 18),
                    label: Text(selected.label),
                    selected: true,
                    onSelected: (_) {},
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 18),
                  label: const Text('Nueva'),
                  onPressed: () async {
                    final id = await showNewCategoryDialog(context);
                    if (id != null) _selectCategory(id);
                  },
                ),
              ],
            ),
            if (categories.any((c) => c.isCustom))
              Padding(
                padding: const EdgeInsets.only(top: 8, left: 4),
                child: Text(
                  'Mantené presionada una categoría tuya para borrarla.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
