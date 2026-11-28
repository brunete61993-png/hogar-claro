import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/widgets/common.dart';

/// Diálogo genérico de texto con acción asíncrona y estado de carga.
/// Es un StatefulWidget (y no un StatefulBuilder) para que el controlador
/// sobreviva a las reconstrucciones del diálogo, p. ej. al abrir el teclado.
Future<String?> _asyncTextDialog(
  BuildContext context, {
  required String title,
  required String label,
  required String actionLabel,
  required Future<String> Function(String value) onSubmit,
  String? hint,
  String initial = '',
  TextCapitalization capitalization = TextCapitalization.sentences,
  List<TextInputFormatter>? formatters,
  String? Function(String value)? validate,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _AsyncTextDialog(
      title: title,
      label: label,
      actionLabel: actionLabel,
      onSubmit: onSubmit,
      hint: hint,
      initial: initial,
      capitalization: capitalization,
      formatters: formatters,
      validate: validate,
    ),
  );
}

class _AsyncTextDialog extends StatefulWidget {
  const _AsyncTextDialog({
    required this.title,
    required this.label,
    required this.actionLabel,
    required this.onSubmit,
    required this.initial,
    required this.capitalization,
    this.hint,
    this.formatters,
    this.validate,
  });

  final String title;
  final String label;
  final String actionLabel;
  final Future<String> Function(String value) onSubmit;
  final String? hint;
  final String initial;
  final TextCapitalization capitalization;
  final List<TextInputFormatter>? formatters;
  final String? Function(String value)? validate;

  @override
  State<_AsyncTextDialog> createState() => _AsyncTextDialogState();
}

class _AsyncTextDialogState extends State<_AsyncTextDialog> {
  late final _controller = TextEditingController(text: widget.initial);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final value = _controller.text.trim();
    final problem = widget.validate?.call(value);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.onSubmit(value);
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        enabled: !_busy,
        textCapitalization: widget.capitalization,
        inputFormatters: widget.formatters,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          errorText: _error,
          errorMaxLines: 3,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.actionLabel),
        ),
      ],
    );
  }
}

/// Devuelve el id del hogar creado, o null si se canceló.
Future<String?> showCreateHouseholdDialog(BuildContext context, WidgetRef ref) =>
    _asyncTextDialog(
      context,
      title: 'Nuevo hogar',
      label: 'Nombre',
      hint: 'Ej.: Casa Pocitos',
      actionLabel: 'Crear',
      capitalization: TextCapitalization.words,
      validate: (v) => v.length < 2 ? 'Poné un nombre de al menos 2 letras.' : null,
      onSubmit: (name) => ref
          .read(householdRepositoryProvider)
          .createHousehold(name: name, currency: 'UYU'),
    );

/// Devuelve el id del hogar al que se unió, o null si se canceló.
Future<String?> showJoinHouseholdDialog(BuildContext context, WidgetRef ref) =>
    _asyncTextDialog(
      context,
      title: 'Unirme a un hogar',
      label: 'Código de invitación',
      hint: 'Ej.: K7M2QX9P',
      actionLabel: 'Unirme',
      capitalization: TextCapitalization.characters,
      formatters: [
        FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
        LengthLimitingTextInputFormatter(8),
      ],
      validate: (v) => v.length != 8 ? 'El código tiene 8 caracteres.' : null,
      onSubmit: (code) =>
          ref.read(householdRepositoryProvider).acceptInvite(code),
    );

Future<void> showRenameHouseholdDialog(
  BuildContext context,
  WidgetRef ref, {
  required String householdId,
  required String currentName,
}) async {
  final result = await _asyncTextDialog(
    context,
    title: 'Renombrar hogar',
    label: 'Nombre',
    initial: currentName,
    actionLabel: 'Guardar',
    capitalization: TextCapitalization.words,
    validate: (v) => v.length < 2 ? 'Poné un nombre de al menos 2 letras.' : null,
    onSubmit: (name) async {
      await ref.read(householdRepositoryProvider).rename(householdId, name);
      return name;
    },
  );
  if (result != null && context.mounted) showMessage(context, 'Nombre actualizado.');
}
