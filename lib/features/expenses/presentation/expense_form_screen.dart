import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/common.dart';
import '../../household/domain/household.dart';
import '../domain/expense.dart';
import '../domain/expense_category.dart';
import '../domain/split.dart';

/// Alta y edición de gastos. Con [expenseId] nulo crea uno nuevo.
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

  /// Entradas por integrante para porcentajes o importes exactos.
  final Map<String, TextEditingController> _splitInputs = {};

  bool _loading = false;
  Expense? _original;

  ExpenseCategory _category = ExpenseCategory.supermarket;
  DateTime _date = DateTime.now();
  ExpenseKind _kind = ExpenseKind.shared;
  SplitMode _mode = SplitMode.equal;
  String? _paidBy;
  String? _purchasedBy;
  String? _beneficiary;
  Set<String> _participants = {};

  bool get _isEdit => widget.expenseId != null;

  @override
  void initState() {
    super.initState();
    final uid = ref.read(currentUidProvider);
    _paidBy = uid;
    _purchasedBy = uid;
    _beneficiary = uid;
    final household = ref.read(currentHouseholdProvider).valueOrNull;
    _participants = {...?household?.contributingMemberIds};
    _amount.addListener(_refresh);
    if (_isEdit) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final hid = ref.read(currentHouseholdIdProvider);
    final expense = await ref
        .read(expenseRepositoryProvider)
        .watchOne(hid, widget.expenseId!)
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
      _category = expense.category;
      _date = expense.date;
      _kind = expense.kind;
      _mode = expense.splitMode;
      _paidBy = expense.paidBy;
      _purchasedBy = expense.purchasedBy;
      _participants = expense.shares.keys.toSet();
      _beneficiary = expense.participants.firstOrNull;
      for (final entry in expense.shares.entries) {
        _input(entry.key).text = switch (_mode) {
          SplitMode.amount => Money.toInput(entry.value),
          SplitMode.percentage => _percentText(entry.value, expense.amountMinor),
          SplitMode.equal => '',
        };
      }
    });
  }

  static String _percentText(int share, int total) {
    final pct = share * 100 / total;
    return pct == pct.roundToDouble()
        ? pct.toStringAsFixed(0)
        : pct.toStringAsFixed(2).replaceAll('.', ',');
  }

  TextEditingController _input(String uid) => _splitInputs.putIfAbsent(uid, () {
        final c = TextEditingController();
        c.addListener(_refresh);
        return c;
      });

  void _refresh() => setState(() {});

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    _merchant.dispose();
    for (final c in _splitInputs.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Participantes efectivos según el tipo de gasto.
  List<String> _effectiveParticipants(Household household) => switch (_kind) {
        ExpenseKind.individual => [if (_beneficiary != null) _beneficiary!],
        ExpenseKind.family => household.contributingMemberIds,
        ExpenseKind.shared =>
          _participants.where(_people(household).contains).toList(),
      };

  /// Integrantes actuales más quienes ya figuraban en el gasto editado
  /// (ex integrantes), para no re-dividir un gasto viejo sin querer.
  List<String> _people(Household household) => {
        ...household.memberIds,
        ...?_original?.shares.keys,
      }.toList();

  /// Calcula las partes o lanza [SplitException] con un mensaje claro.
  Map<String, int> _computeShares(Household household) {
    final total = Money.parse(_amount.text);
    if (total == null) throw const SplitException('Ingresá el importe.');
    final people = _effectiveParticipants(household);
    if (_kind != ExpenseKind.shared || _mode == SplitMode.equal) {
      return SplitCalculator.equal(total, people);
    }
    if (_mode == SplitMode.amount) {
      return SplitCalculator.byAmount(total, {
        for (final uid in people) uid: Money.parse(_input(uid).text) ?? 0,
      });
    }
    return SplitCalculator.byPercentage(total, {
      for (final uid in people) uid: _parseBasisPoints(_input(uid).text),
    });
  }

  /// "33,33" → 3333 puntos básicos.
  static int _parseBasisPoints(String text) {
    final normalized = text.trim().replaceAll(',', '.');
    final value = double.tryParse(normalized);
    if (value == null || value < 0) return 0;
    return (value * 100).round();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(
        () => _date = DateTime(picked.year, picked.month, picked.day, 12),
      );
    }
  }

  void _save(Household household) {
    if (!_form.currentState!.validate()) return;
    final Map<String, int> shares;
    try {
      shares = _computeShares(household);
    } on SplitException catch (e) {
      showMessage(context, e.message);
      return;
    }
    final uid = ref.read(currentUidProvider);
    final expense = Expense(
      id: widget.expenseId,
      description: _description.text,
      merchant: _merchant.text,
      category: _category,
      amountMinor: Money.parse(_amount.text)!,
      currency: household.currency,
      date: _date,
      kind: _kind,
      splitMode: _kind == ExpenseKind.shared ? _mode : SplitMode.equal,
      purchasedBy: _purchasedBy ?? uid,
      paidBy: _paidBy ?? uid,
      shares: shares,
    );
    // Captura el messenger antes de cerrar: el error puede llegar después.
    final messenger = ScaffoldMessenger.of(context);
    ref.read(expenseRepositoryProvider).save(
          household.id,
          expense,
          uid: uid,
          onFailure: (e) => messenger.showSnackBar(
            SnackBar(content: Text('No se guardó el gasto: ${e.message}')),
          ),
        );
    context.pop();
  }

  Future<void> _delete(Household household) async {
    final ok = await confirm(
      context,
      title: 'Eliminar gasto',
      message: 'Se recalcularán los balances. No se puede deshacer.',
      confirmLabel: 'Eliminar',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    context.pop();
    try {
      await ref
          .read(expenseRepositoryProvider)
          .delete(household.id, widget.expenseId!);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final household = ref.watch(currentHouseholdProvider).valueOrNull;
    final members = ref.watch(membersProvider).valueOrNull ?? const [];
    final role = ref.watch(currentRoleProvider);
    final uid = ref.watch(currentUidProvider);

    if (household == null || _loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final canDelete = _isEdit &&
        (role.canManage || (role.canEdit && _original?.createdBy == uid));
    final readOnly = !role.canEdit;
    // Integrantes actuales + ex integrantes que aparecen en el gasto.
    final names = {for (final m in members) m.uid: m.displayName};
    String nameOf(String id) =>
        id == uid ? '${names[id] ?? 'Vos'} (vos)' : names[id] ?? 'Ex integrante';
    final payerOptions = {
      ...household.memberIds,
      if (_paidBy != null) _paidBy!,
      if (_purchasedBy != null) _purchasedBy!,
    }.toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          readOnly ? 'Detalle del gasto' : (_isEdit ? 'Editar gasto' : 'Nuevo gasto'),
        ),
        actions: [
          if (canDelete)
            IconButton(
              tooltip: 'Eliminar',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(household),
            ),
        ],
      ),
      bottomNavigationBar: readOnly
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: () => _save(household),
                  child: Text(_isEdit ? 'Guardar cambios' : 'Guardar gasto'),
                ),
              ),
            ),
      // AbsorbPointer va dentro del ListView para que los invitados puedan
      // desplazarse aunque no puedan editar.
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            AbsorbPointer(
              absorbing: readOnly,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              TextFormField(
                controller: _amount,
                autofocus: !_isEdit,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[\d,\.]')),
                ],
                style: Theme.of(context).textTheme.headlineMedium,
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
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 56),
                    ),
                    icon: const Icon(Icons.event_outlined),
                    label: Text(DateFormat.MMMd('es').format(_date)),
                    onPressed: _pickDate,
                  ),
                ],
              ),
              const _Label('Categoría'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in ExpenseCategory.values)
                    ChoiceChip(
                      avatar: Icon(c.icon, size: 18),
                      label: Text(c.label),
                      selected: c == _category,
                      onSelected: (_) => setState(() => _category = c),
                    ),
                ],
              ),
              const _Label('¿Quién?'),
              Row(
                children: [
                  Expanded(
                    child: _MemberDropdown(
                      label: 'Pagó',
                      value: _paidBy,
                      options: payerOptions,
                      nameOf: nameOf,
                      onChanged: (v) => setState(() => _paidBy = v),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MemberDropdown(
                      label: 'Compró',
                      value: _purchasedBy,
                      options: payerOptions,
                      nameOf: nameOf,
                      onChanged: (v) => setState(() => _purchasedBy = v),
                    ),
                  ),
                ],
              ),
              const _Label('Tipo de gasto'),
              SegmentedButton<ExpenseKind>(
                segments: [
                  for (final k in ExpenseKind.values)
                    ButtonSegment(value: k, label: Text(k.label)),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => setState(() => _kind = s.first),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(
                  _kind.hint,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 12),
              ..._buildSplitSection(household, nameOf),
              const SizedBox(height: 16),
              _SharesPreview(
                compute: () => _computeShares(household),
                nameOf: nameOf,
              ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildSplitSection(
    Household household,
    String Function(String) nameOf,
  ) {
    switch (_kind) {
      case ExpenseKind.individual:
        return [
          _MemberDropdown(
            label: '¿De quién es el gasto?',
            value: _beneficiary,
            options: _people(household),
            nameOf: nameOf,
            onChanged: (v) => setState(() => _beneficiary = v),
          ),
        ];
      case ExpenseKind.family:
        return [
          Text(
            'Se divide en partes iguales entre: '
            '${household.contributingMemberIds.map(nameOf).join(', ')}.',
          ),
        ];
      case ExpenseKind.shared:
        return [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final id in _people(household))
                FilterChip(
                  label: Text(nameOf(id)),
                  selected: _participants.contains(id),
                  onSelected: (on) => setState(() {
                    on ? _participants.add(id) : _participants.remove(id);
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<SplitMode>(
            value: _mode,
            decoration: const InputDecoration(labelText: 'Cómo dividir'),
            items: [
              for (final m in SplitMode.values)
                DropdownMenuItem(value: m, child: Text(m.label)),
            ],
            onChanged: (m) => setState(() => _mode = m ?? SplitMode.equal),
          ),
          if (_mode != SplitMode.equal)
            for (final id in _effectiveParticipants(household))
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextField(
                  controller: _input(id),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[\d,\.]')),
                  ],
                  decoration: InputDecoration(
                    labelText: nameOf(id),
                    prefixText: _mode == SplitMode.amount ? r'$ ' : null,
                    suffixText: _mode == SplitMode.percentage ? '%' : null,
                  ),
                ),
              ),
        ];
    }
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Text(text, style: Theme.of(context).textTheme.titleSmall),
      );
}

class _MemberDropdown extends StatelessWidget {
  const _MemberDropdown({
    required this.label,
    required this.value,
    required this.options,
    required this.nameOf,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final List<String> options;
  final String Function(String) nameOf;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
        value: options.contains(value) ? value : null,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final id in options)
            DropdownMenuItem(
              value: id,
              child: Text(nameOf(id), overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: onChanged,
        validator: (v) => v == null ? 'Elegí una persona' : null,
      );
}

/// Muestra en vivo cuánto le toca a cada uno, o por qué no cierra.
class _SharesPreview extends StatelessWidget {
  const _SharesPreview({required this.compute, required this.nameOf});

  final Map<String, int> Function() compute;
  final String Function(String) nameOf;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Map<String, int>? shares;
    String? problem;
    try {
      shares = compute();
    } on SplitException catch (e) {
      problem = e.message;
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cómo queda', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            if (problem != null)
              Text(problem, style: TextStyle(color: theme.colorScheme.error))
            else
              for (final entry in shares!.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Expanded(child: Text(nameOf(entry.key))),
                      Text(Money.format(entry.value)),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
