import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../domain/household.dart';

/// Lecturas directas a Firestore; toda operación que cambia la membresía
/// pasa por Cloud Functions (transacciones del lado servidor), porque las
/// reglas de seguridad no pueden validar de forma segura que alguien se
/// agregue a sí mismo a un hogar ajeno.
class HouseholdRepository {
  HouseholdRepository(this._db, this._functions);

  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  Stream<List<Household>> watchMyHouseholds(String uid) => _db
      .collection(FirestorePaths.households)
      .where('memberIds', arrayContains: uid)
      .snapshots()
      .map(
        (snap) => snap.docs.map(Household.fromSnapshot).toList()
          ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
      );

  Stream<Household?> watchHousehold(String hid) => _db
      .doc(FirestorePaths.household(hid))
      .snapshots()
      .map((doc) => doc.exists ? Household.fromSnapshot(doc) : null);

  Stream<List<HouseholdMember>> watchMembers(String hid) => _db
      .collection(FirestorePaths.members(hid))
      .orderBy('joinedAt')
      .snapshots()
      .map((snap) => snap.docs.map(HouseholdMember.fromSnapshot).toList());

  Future<String> createHousehold({
    required String name,
    required String currency,
  }) async {
    final data = await _call('createHousehold', {
      'name': name.trim(),
      'currency': currency,
    });
    return data['householdId'] as String;
  }

  Future<HouseholdInvite> createInvite({
    required String householdId,
    required HouseholdRole role,
  }) async {
    final data = await _call('createInvite', {
      'householdId': householdId,
      'role': role.id,
    });
    return HouseholdInvite(
      code: data['code'] as String,
      role: HouseholdRole.fromId(data['role'] as String?),
      expiresAt: DateTime.fromMillisecondsSinceEpoch(data['expiresAt'] as int),
    );
  }

  /// Devuelve el id del hogar al que se unió.
  Future<String> acceptInvite(String code) async {
    final data = await _call('acceptInvite', {
      'code': code.trim().toUpperCase(),
    });
    return data['householdId'] as String;
  }

  Future<void> updateRole({
    required String householdId,
    required String uid,
    required HouseholdRole role,
  }) =>
      _call('updateMemberRole', {
        'householdId': householdId,
        'uid': uid,
        'role': role.id,
      });

  Future<void> removeMember({
    required String householdId,
    required String uid,
  }) =>
      _call('removeMember', {'householdId': householdId, 'uid': uid});

  Future<void> leave(String householdId) =>
      _call('leaveHousehold', {'householdId': householdId});

  Future<void> rename(String householdId, String name) => _db
      .doc(FirestorePaths.household(householdId))
      .update({'name': name.trim()});

  Future<Map<String, dynamic>> _call(
    String name,
    Map<String, dynamic> payload,
  ) async {
    try {
      final result = await _functions.httpsCallable(name).call<Object?>(payload);
      final data = result.data;
      return data is Map ? Map<String, dynamic>.from(data) : const {};
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
