import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../domain/member.dart';

class MemberRepository {
  MemberRepository(this._db);

  final FirebaseFirestore _db;

  Stream<List<Member>> watchAll() => _db
      .collection(FirestorePaths.members)
      .snapshots()
      .map(
        (s) => s.docs.map(Member.fromSnapshot).toList()
          ..sort((a, b) => a.displayName.compareTo(b.displayName)),
      );

  /// Crea o actualiza el perfil propio (nombre visible). No espera al
  /// servidor: el cambio se ve al instante y se sincroniza solo; un
  /// rechazo posterior se informa por [onFailure].
  void saveProfile({
    required String uid,
    required String displayName,
    String? email,
    void Function(AppException error)? onFailure,
  }) {
    final write = _db.doc(FirestorePaths.member(uid)).set(
      {
        'displayName': displayName.trim(),
        'email': email,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    unawaited(
      write.then<void>(
        (_) {},
        onError: (Object e) => onFailure?.call(AppException.from(e)),
      ),
    );
  }
}
