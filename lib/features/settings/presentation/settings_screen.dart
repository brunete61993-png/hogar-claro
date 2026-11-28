import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/widgets/common.dart';
import '../../members/presentation/profile_setup_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final me = ref.watch(myProfileProvider).valueOrNull;
    final user = ref.watch(authStateProvider).valueOrNull;
    final members = ref.watch(membersProvider).valueOrNull ?? const [];
    final uid = ref.watch(currentUidProvider);

    Widget title(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 24, 0, 8),
          child: Text(
            text,
            style: theme.textTheme.titleSmall
                ?.copyWith(color: theme.colorScheme.primary),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          title('Tu cuenta'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: MemberAvatar(name: me?.displayName ?? '?'),
                  title: Text(me?.displayName ?? ''),
                  subtitle: Text(user?.email ?? ''),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () =>
                      showRenameDialog(context, ref, me?.displayName ?? ''),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Cambiar contraseña'),
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => const _ChangePasswordDialog(),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('Cerrar sesión'),
                  onTap: () => ref.read(authRepositoryProvider).signOut(),
                ),
              ],
            ),
          ),
          title('La casa'),
          Card(
            child: Column(
              children: [
                for (final m in members)
                  ListTile(
                    leading: MemberAvatar(name: m.displayName),
                    title: Text(m.uid == uid ? '${m.displayName} (vos)' : m.displayName),
                    subtitle: m.email == null ? null : Text(m.email!),
                  ),
                if (members.length < 2)
                  const ListTile(
                    leading: Icon(Icons.info_outline),
                    title: Text('Falta que ingrese la otra persona'),
                    subtitle: Text(
                      'Aparece acá cuando entre por primera vez con su cuenta.',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChangePasswordDialog extends ConsumerStatefulWidget {
  const _ChangePasswordDialog();

  @override
  ConsumerState<_ChangePasswordDialog> createState() =>
      _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends ConsumerState<_ChangePasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_next.text.length < 6) {
      setState(() => _error = 'La nueva contraseña necesita 6 caracteres o más.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .changePassword(_current.text, _next.text);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        const SnackBar(content: Text('Contraseña actualizada.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Cambiar contraseña'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _current,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Contraseña actual'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _next,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'Nueva contraseña',
                errorText: _error,
                errorMaxLines: 3,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
            onPressed: _busy ? null : _submit,
            child: const Text('Cambiar'),
          ),
        ],
      );
}
