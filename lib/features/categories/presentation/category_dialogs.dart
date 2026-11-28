import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/widgets/common.dart';
import '../domain/category.dart';

/// Crea una categoría propia. Devuelve su id, o null si se canceló.
Future<String?> showNewCategoryDialog(BuildContext context) =>
    showDialog<String>(context: context, builder: (_) => const _NewCategoryDialog());

/// Pregunta y elimina una categoría propia.
Future<void> confirmDeleteCategory(
  BuildContext context,
  WidgetRef ref,
  Category category,
) async {
  final ok = await confirm(
    context,
    title: 'Eliminar "${category.label}"',
    message: 'Los gastos que la usan quedan como "Sin categoría". '
        'Los importes no cambian.',
    confirmLabel: 'Eliminar',
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  ref.read(categoryRepositoryProvider).delete(
        category.id,
        onFailure: (e) {
          if (context.mounted) showError(context, e);
        },
      );
}

class _NewCategoryDialog extends ConsumerStatefulWidget {
  const _NewCategoryDialog();

  @override
  ConsumerState<_NewCategoryDialog> createState() => _NewCategoryDialogState();
}

class _NewCategoryDialogState extends ConsumerState<_NewCategoryDialog> {
  final _name = TextEditingController();
  String _icon = CategoryIcons.all.keys.first;
  Color _color = CategoryIcons.colors.first;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'Escribí al menos 2 letras.');
      return;
    }
    final exists = ref
        .read(categoriesProvider)
        .any((c) => c.label.toLowerCase() == name.toLowerCase());
    if (exists) {
      setState(() => _error = 'Ya existe una categoría con ese nombre.');
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final id = ref.read(categoryRepositoryProvider).add(
          name: name,
          iconKey: _icon,
          color: _color.toARGB32(),
          uid: ref.read(currentUidProvider),
          onFailure: (e) => messenger.showSnackBar(
            SnackBar(content: Text('No se creó la categoría: ${e.message}')),
          ),
        );
    Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Nueva categoría'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              maxLength: 30,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Nombre',
                hintText: 'Ej.: Nafta',
                errorText: _error,
                prefixIcon: Icon(CategoryIcons.byKey(_icon), color: _color),
              ),
            ),
            const SizedBox(height: 8),
            Text('Ícono', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final entry in CategoryIcons.all.entries)
                  IconButton(
                    isSelected: entry.key == _icon,
                    style: IconButton.styleFrom(
                      backgroundColor: entry.key == _icon
                          ? _color.withValues(alpha: 0.15)
                          : null,
                    ),
                    icon: Icon(
                      entry.value,
                      color: entry.key == _icon ? _color : null,
                    ),
                    onPressed: () => setState(() => _icon = entry.key),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Color', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in CategoryIcons.colors)
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _color = c),
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: c,
                      child: c == _color
                          ? const Icon(Icons.check, size: 18, color: Colors.white)
                          : null,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
          onPressed: _save,
          child: const Text('Crear'),
        ),
      ],
    );
  }
}
