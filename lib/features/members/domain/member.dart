import 'package:cloud_firestore/cloud_firestore.dart';

/// Integrante del hogar. Se crea la primera vez que la persona ingresa
/// y elige el nombre con el que la ven los demás.
class Member {
  const Member({required this.uid, required this.displayName, this.email});

  factory Member.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    return Member(
      uid: doc.id,
      displayName: data['displayName'] as String? ?? 'Sin nombre',
      email: data['email'] as String?,
    );
  }

  final String uid;
  final String displayName;
  final String? email;
}
