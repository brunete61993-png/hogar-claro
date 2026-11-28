import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/errors/app_exception.dart';

/// Solo ingreso: las cuentas se crean desde la consola de Firebase
/// (Authentication → Agregar usuario) y el registro público está
/// desactivado, así nadie más puede entrar al hogar.
class AuthRepository {
  AuthRepository(this._auth);

  final FirebaseAuth _auth;

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  Future<void> signIn(String email, String password) => _guard(
        () => _auth.signInWithEmailAndPassword(
          email: email.trim(),
          password: password,
        ),
      );

  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: email.trim()));

  Future<void> changePassword(String current, String next) => _guard(() async {
        final user = _auth.currentUser!;
        final cred = EmailAuthProvider.credential(
          email: user.email!,
          password: current,
        );
        await user.reauthenticateWithCredential(cred);
        await user.updatePassword(next);
      });

  Future<void> signOut() => _auth.signOut();

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
