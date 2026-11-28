import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/widgets/common.dart';

/// Se muestra la primera vez que alguien ingresa: elige el nombre con el
/// que aparece en gastos y balances. Al guardarlo, el router sigue solo.
class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final user = ref.read(authStateProvider).valueOrNull;
    if (user == null) return;
    final messenger = ScaffoldMessenger.of(context);
    ref.read(memberRepositoryProvider).saveProfile(
          uid: user.uid,
          displayName: _name.text,
          email: user.email,
          onFailure: (e) => messenger.showSnackBar(
            SnackBar(content: Text('No se guardó tu nombre: ${e.message}')),
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        actions: [
          TextButton(
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
            child: const Text('Salir'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('¡Bienvenido!', style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    Text(
                      '¿Cómo querés que te vea el resto de la casa?',
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: _name,
                      autofocus: true,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 30,
                      decoration: const InputDecoration(
                        labelText: 'Tu nombre',
                        hintText: 'Ej.: Bruno',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      onFieldSubmitted: (_) => _save(),
                      validator: (v) => (v?.trim().length ?? 0) < 2
                          ? 'Escribí al menos 2 letras'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: _save, child: const Text('Continuar')),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Diálogo para cambiar el nombre propio desde Ajustes.
Future<void> showRenameDialog(BuildContext context, WidgetRef ref, String current) async {
  final controller = TextEditingController(text: current);
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Tu nombre'),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: 30,
        textCapitalization: TextCapitalization.words,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
          onPressed: () => Navigator.pop(ctx, controller.text.trim()),
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
  controller.dispose();
  if (name == null || name.length < 2 || !context.mounted) return;
  final user = ref.read(authStateProvider).valueOrNull;
  if (user == null) return;
  ref.read(memberRepositoryProvider).saveProfile(
        uid: user.uid,
        displayName: name,
        email: user.email,
        onFailure: (e) => showError(context, e),
      );
}
