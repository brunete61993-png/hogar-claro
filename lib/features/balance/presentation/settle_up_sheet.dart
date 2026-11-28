import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/money/money.dart';
import '../../../core/widgets/common.dart';
import '../domain/balance.dart';

/// Registra que un integrante le pagó a otro (total o parcial).
Future<void> showSettleUpSheet(BuildContext context, {required Debt debt}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _SettleUpSheet(debt: debt),
    );

class _SettleUpSheet extends ConsumerStatefulWidget {
  const _SettleUpSheet({required this.debt});

  final Debt debt;

  @override
  ConsumerState<_SettleUpSheet> createState() => _SettleUpSheetState();
}

class _SettleUpSheetState extends ConsumerState<_SettleUpSheet> {
  late final _amount =
      TextEditingController(text: Money.toInput(widget.debt.amountMinor));
  final _note = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final amount = Money.parse(_amount.text);
    if (amount == null) {
      setState(() => _error = 'Importe no válido');
      return;
    }
    if (amount > widget.debt.amountMinor) {
      setState(
        () => _error =
            'No puede superar la deuda (${Money.format(widget.debt.amountMinor)}).',
      );
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    ref.read(balanceRepositoryProvider).recordSettlement(
          ref.read(currentHouseholdIdProvider),
          Settlement(
            fromUid: widget.debt.from,
            toUid: widget.debt.to,
            amountMinor: amount,
            date: DateTime.now(),
            note: _note.text,
          ),
          uid: ref.read(currentUidProvider),
          onFailure: (e) => messenger.showSnackBar(
            SnackBar(content: Text('No se registró el pago: ${e.message}')),
          ),
        );
    Navigator.pop(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('Pago registrado. Los saldos se actualizan en segundos.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final names = ref.watch(memberNamesProvider);
    final from = names[widget.debt.from] ?? 'Ex integrante';
    final to = names[widget.debt.to] ?? 'Ex integrante';
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Registrar pago', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          Row(
            children: [
              MemberAvatar(name: from),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Icon(Icons.arrow_forward),
              ),
              MemberAvatar(name: to),
              const SizedBox(width: 12),
              Expanded(child: Text('$from le paga a $to')),
            ],
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[\d,\.]')),
            ],
            decoration: InputDecoration(
              labelText: 'Importe',
              prefixText: r'$ ',
              errorText: _error,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Nota (opcional)',
              hintText: 'Ej.: transferencia BROU',
              counterText: '',
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _submit, child: const Text('Registrar pago')),
        ],
      ),
    );
  }
}
