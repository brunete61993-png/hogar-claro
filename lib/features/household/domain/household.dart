import 'package:cloud_firestore/cloud_firestore.dart';

/// Rol de un integrante dentro de un hogar.
enum HouseholdRole {
  admin('admin', 'Administrador'),
  member('member', 'Miembro'),
  guest('guest', 'Invitado');

  const HouseholdRole(this.id, this.label);

  final String id;
  final String label;

  static HouseholdRole fromId(String? id) => HouseholdRole.values.firstWhere(
        (r) => r.id == id,
        orElse: () => HouseholdRole.guest,
      );

  /// Puede crear y editar gastos, compras y pagos entre integrantes.
  bool get canEdit => this == admin || this == member;

  /// Puede invitar, cambiar roles y eliminar integrantes.
  bool get canManage => this == admin;

  String get description => switch (this) {
        admin => 'Gestiona el hogar, invita y elimina integrantes.',
        member => 'Gestiona compras y gastos.',
        guest => 'Solo lectura.',
      };
}

class Household {
  const Household({
    required this.id,
    required this.name,
    required this.currency,
    required this.ownerId,
    required this.roles,
    required this.createdAt,
  });

  factory Household.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    final rawRoles = (data['roles'] as Map<String, dynamic>?) ?? const {};
    return Household(
      id: doc.id,
      name: data['name'] as String? ?? 'Hogar',
      currency: data['currency'] as String? ?? 'UYU',
      ownerId: data['ownerId'] as String? ?? '',
      roles: rawRoles.map(
        (uid, role) => MapEntry(uid, HouseholdRole.fromId(role as String?)),
      ),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  final String id;
  final String name;
  final String currency;
  final String ownerId;

  /// uid → rol. Fuente de verdad para las reglas de seguridad.
  final Map<String, HouseholdRole> roles;
  final DateTime? createdAt;

  List<String> get memberIds => roles.keys.toList(growable: false);

  /// Integrantes que participan por defecto en un gasto "familiar".
  List<String> get contributingMemberIds => roles.entries
      .where((e) => e.value.canEdit)
      .map((e) => e.key)
      .toList(growable: false);

  HouseholdRole roleOf(String uid) => roles[uid] ?? HouseholdRole.guest;
}

class HouseholdMember {
  const HouseholdMember({
    required this.uid,
    required this.displayName,
    required this.email,
    required this.role,
    required this.joinedAt,
    required this.active,
  });

  factory HouseholdMember.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    return HouseholdMember(
      uid: doc.id,
      displayName: data['displayName'] as String? ?? 'Sin nombre',
      email: data['email'] as String? ?? '',
      role: HouseholdRole.fromId(data['role'] as String?),
      joinedAt: (data['joinedAt'] as Timestamp?)?.toDate(),
      active: data['active'] as bool? ?? true,
    );
  }

  final String uid;
  final String displayName;
  final String email;
  final HouseholdRole role;
  final DateTime? joinedAt;

  /// false si dejó el hogar: se conserva para mostrar su nombre en el
  /// historial de gastos y balances.
  final bool active;

  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    final first = parts.first[0];
    final second = parts.length > 1 ? parts[1][0] : '';
    return (first + second).toUpperCase();
  }
}

class HouseholdInvite {
  const HouseholdInvite({
    required this.code,
    required this.role,
    required this.expiresAt,
  });

  final String code;
  final HouseholdRole role;
  final DateTime expiresAt;
}
