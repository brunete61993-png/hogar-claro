import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/widgets/common.dart';
import 'household_dialogs.dart';

/// Primera pantalla de un usuario sin hogar: crear uno o unirse con código.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final name = ref.watch(authStateProvider).valueOrNull?.displayName;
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    name == null || name.isEmpty ? '¡Hola!' : '¡Hola, $name!',
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Para empezar, creá el hogar o unite al de tu familia '
                    'con el código que te compartieron.',
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 32),
                  FilledButton.icon(
                    icon: const Icon(Icons.add_home_outlined),
                    label: const Text('Crear un hogar'),
                    onPressed: () async {
                      final hid = await showCreateHouseholdDialog(context, ref);
                      if (hid != null) {
                        await ref
                            .read(selectedHouseholdIdProvider.notifier)
                            .select(hid);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    icon: const Icon(Icons.vpn_key_outlined),
                    label: const Text('Tengo un código de invitación'),
                    onPressed: () async {
                      final hid = await showJoinHouseholdDialog(context, ref);
                      if (hid != null) {
                        await ref
                            .read(selectedHouseholdIdProvider.notifier)
                            .select(hid);
                        if (context.mounted) {
                          showMessage(context, '¡Te uniste al hogar!');
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
