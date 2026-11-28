import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../core/widgets/common.dart';
import '../domain/household.dart';
import 'household_dialogs.dart';

class HouseholdScreen extends ConsumerWidget {
  const HouseholdScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final householdAsync = ref.watch(currentHouseholdProvider);
    final households = ref.watch(myHouseholdsProvider).valueOrNull ?? const [];
    final role = ref.watch(currentRoleProvider);
    final uid = ref.watch(currentUidProvider);
    final user = ref.watch(authStateProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Hogar')),
      body: AsyncBody<Household?>(
        value: householdAsync,
        data: (household) {
          if (household == null) return const SizedBox.shrink();
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  leading: const Icon(Icons.home_outlined, size: 32),
                  title: Text(
                    household.name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  subtitle: Text('Tu rol: ${role.label}'),
                  trailing: role.canManage
                      ? IconButton(
                          tooltip: 'Renombrar',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => showRenameHouseholdDialog(
                            context,
                            ref,
                            householdId: household.id,
                            currentName: household.name,
                          ),
                        )
                      : null,
                ),
              ),
              if (households.length > 1) ...[
                const _SectionTitle('Cambiar de hogar'),
                Card(
                  child: Column(
                    children: [
                      for (final h in households)
                        RadioListTile<String>(
                          value: h.id,
                          groupValue: household.id,
                          title: Text(h.name),
                          subtitle: Text(h.roleOf(uid).label),
                          onChanged: (id) => ref
                              .read(selectedHouseholdIdProvider.notifier)
                              .select(id),
                        ),
                    ],
                  ),
                ),
              ],
              _SectionTitle(
                'Integrantes',
                trailing: role.canManage
                    ? TextButton.icon(
                        icon: const Icon(Icons.person_add_alt_1_outlined),
                        label: const Text('Invitar'),
                        onPressed: () => _showInviteSheet(context, household.id),
                      )
                    : null,
              ),
              _MembersCard(household: household, myRole: role, myUid: uid),
              const _SectionTitle('Cuenta'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: MemberAvatar(name: user?.displayName ?? '?'),
                      title: Text(user?.displayName ?? ''),
                      subtitle: Text(user?.email ?? ''),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.vpn_key_outlined),
                      title: const Text('Unirme a otro hogar'),
                      onTap: () async {
                        final hid = await showJoinHouseholdDialog(context, ref);
                        if (hid != null) {
                          await ref
                              .read(selectedHouseholdIdProvider.notifier)
                              .select(hid);
                        }
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.add_home_outlined),
                      title: const Text('Crear otro hogar'),
                      onTap: () async {
                        final hid = await showCreateHouseholdDialog(context, ref);
                        if (hid != null) {
                          await ref
                              .read(selectedHouseholdIdProvider.notifier)
                              .select(hid);
                        }
                      },
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.exit_to_app,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      title: const Text('Salir de este hogar'),
                      onTap: () => _leave(context, ref, household),
                    ),
                    ListTile(
                      leading: const Icon(Icons.logout),
                      title: const Text('Cerrar sesión'),
                      onTap: () async {
                        await ref.read(selectedHouseholdIdProvider.notifier).select(null);
                        await ref.read(authRepositoryProvider).signOut();
                      },
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.person_remove_outlined,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      title: const Text('Eliminar mi cuenta'),
                      onTap: () => _deleteAccount(context, ref),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _leave(
    BuildContext context,
    WidgetRef ref,
    Household household,
  ) async {
    final ok = await confirm(
      context,
      title: 'Salir de ${household.name}',
      message: 'Dejarás de ver sus gastos. Tus gastos y saldos quedan '
          'registrados para el resto del hogar.',
      confirmLabel: 'Salir',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(householdRepositoryProvider).leave(household.id);
      await ref.read(selectedHouseholdIdProvider.notifier).select(null);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final ok = await confirm(
      context,
      title: 'Eliminar mi cuenta',
      message: 'Saldrás de todos tus hogares y se borrará tu cuenta. Los '
          'hogares donde quedes solo se eliminan con todos sus datos. '
          'No se puede deshacer.',
      confirmLabel: 'Eliminar cuenta',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(selectedHouseholdIdProvider.notifier).select(null);
      await ref.read(authRepositoryProvider).deleteAccount();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  void _showInviteSheet(BuildContext context, String householdId) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _InviteSheet(householdId: householdId),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 24, 0, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      );
}

class _MembersCard extends ConsumerWidget {
  const _MembersCard({
    required this.household,
    required this.myRole,
    required this.myUid,
  });

  final Household household;
  final HouseholdRole myRole;
  final String myUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(membersProvider);
    return Card(
      child: AsyncBody<List<HouseholdMember>>(
        value: members,
        data: (list) => Column(
          children: [
            for (final m in list.where((m) => m.active))
              ListTile(
                leading: MemberAvatar(name: m.displayName),
                title: Text(m.uid == myUid ? '${m.displayName} (vos)' : m.displayName),
                subtitle: Text(m.role.label),
                trailing: myRole.canManage && m.uid != myUid
                    ? PopupMenuButton<String>(
                        tooltip: 'Opciones',
                        onSelected: (action) =>
                            _onAction(context, ref, m, action),
                        itemBuilder: (_) => [
                          for (final r in HouseholdRole.values)
                            if (r != m.role)
                              PopupMenuItem(
                                value: r.id,
                                child: Text('Hacer ${r.label.toLowerCase()}'),
                              ),
                          const PopupMenuDivider(),
                          const PopupMenuItem(
                            value: 'remove',
                            child: Text('Eliminar del hogar'),
                          ),
                        ],
                      )
                    : null,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _onAction(
    BuildContext context,
    WidgetRef ref,
    HouseholdMember member,
    String action,
  ) async {
    final repo = ref.read(householdRepositoryProvider);
    try {
      if (action == 'remove') {
        final ok = await confirm(
          context,
          title: 'Eliminar a ${member.displayName}',
          message: 'Ya no podrá ver ni editar el hogar. Su historial de '
              'gastos y saldos se conserva.',
          confirmLabel: 'Eliminar',
          destructive: true,
        );
        if (!ok) return;
        await repo.removeMember(householdId: household.id, uid: member.uid);
      } else {
        await repo.updateRole(
          householdId: household.id,
          uid: member.uid,
          role: HouseholdRole.fromId(action),
        );
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}

class _InviteSheet extends ConsumerStatefulWidget {
  const _InviteSheet({required this.householdId});

  final String householdId;

  @override
  ConsumerState<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends ConsumerState<_InviteSheet> {
  HouseholdRole _role = HouseholdRole.member;
  HouseholdInvite? _invite;
  bool _busy = false;

  Future<void> _generate() async {
    setState(() => _busy = true);
    try {
      final invite = await ref
          .read(householdRepositoryProvider)
          .createInvite(householdId: widget.householdId, role: _role);
      if (mounted) setState(() => _invite = invite);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final invite = _invite;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Invitar al hogar', style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            if (invite == null) ...[
              for (final r in HouseholdRole.values)
                RadioListTile<HouseholdRole>(
                  contentPadding: EdgeInsets.zero,
                  value: r,
                  groupValue: _role,
                  title: Text(r.label),
                  subtitle: Text(r.description),
                  onChanged: _busy ? null : (v) => setState(() => _role = v!),
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _generate,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const Text('Generar código'),
              ),
            ] else ...[
              Text(
                'Compartí este código. Vence el '
                '${DateFormat.MMMMd('es').add_Hm().format(invite.expiresAt)} '
                'y entra como ${invite.role.label.toLowerCase()}.',
              ),
              const SizedBox(height: 16),
              SelectableText(
                invite.code,
                textAlign: TextAlign.center,
                style: theme.textTheme.displaySmall?.copyWith(
                  letterSpacing: 6,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.copy),
                label: const Text('Copiar código'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: invite.code));
                  if (context.mounted) showMessage(context, 'Código copiado.');
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
