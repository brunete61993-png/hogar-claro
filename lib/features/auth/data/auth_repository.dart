import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/errors/app_exception.dart';

class AuthRepository {
  AuthRepository(this._auth, this._db, this._functions);

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  Stream<User?> authStateChanges() => _auth.userChanges();

  User? get currentUser => _auth.currentUser;

  Future<void> signIn(String email, String password) => _guard(
        () => _auth.signInWithEmailAndPassword(
          email: email.trim(),
          password: password,
        ),
      );

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) =>
      _guard(() async {
        final cred = await _auth.createUserWithEmailAndPassword(
          email: email.trim(),
          password: password,
        );
        final user = cred.user!;
        await user.updateDisplayName(name.trim());
        await user.reload();
        // Perfil público mínimo: lo usan las funciones al unir el usuario
        // a un hogar. No se espera ni bloquea el registro: si falla (sin
        // conexión, reglas aún no publicadas), las funciones usan el nombre
        // de la cuenta de Authentication.
        unawaited(
          _db.doc('users/${user.uid}').set({
            'displayName': name.trim(),
            'email': user.email,
            'createdAt': FieldValue.serverTimestamp(),
          }).catchError((Object _) {}),
        );
      });

  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: email.trim()));

  Future<void> signOut() => _auth.signOut();

  /// Elimina la cuenta y sus datos personales (requisito de Google Play).
  /// Lo hace una Cloud Function porque debe tocar todos los hogares del
  /// usuario en transacciones y borrar la cuenta con privilegios de admin.
  Future<void> deleteAccount() => _guard(() async {
        await _functions.httpsCallable('deleteAccount').call<Object?>();
        await _auth.signOut();
      });

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
