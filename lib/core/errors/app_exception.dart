import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

/// Error de dominio con mensaje apto para mostrar al usuario.
class AppException implements Exception {
  const AppException(this.message, {this.cause});

  final String message;
  final Object? cause;

  /// Traduce excepciones de Firebase a mensajes claros en español.
  factory AppException.from(Object error) {
    if (error is AppException) return error;
    if (error is FirebaseAuthException) {
      return AppException(_authMessage(error.code), cause: error);
    }
    if (error is FirebaseFunctionsException) {
      // Las funciones devuelven mensajes ya redactados para el usuario.
      return AppException(
        error.message ?? 'No se pudo completar la operación.',
        cause: error,
      );
    }
    if (error is FirebaseException) {
      return AppException(_firestoreMessage(error.code), cause: error);
    }
    return AppException('Ocurrió un error inesperado.', cause: error);
  }

  static String _authMessage(String code) => switch (code) {
        'invalid-email' => 'El correo no es válido.',
        'user-disabled' => 'Esta cuenta está deshabilitada.',
        'user-not-found' ||
        'wrong-password' ||
        'invalid-credential' =>
          'Correo o contraseña incorrectos.',
        'email-already-in-use' => 'Ya existe una cuenta con ese correo.',
        'weak-password' => 'La contraseña debe tener al menos 8 caracteres.',
        'too-many-requests' =>
          'Demasiados intentos. Esperá unos minutos y probá de nuevo.',
        'network-request-failed' => 'Sin conexión a internet.',
        _ => 'No se pudo iniciar sesión ($code).',
      };

  static String _firestoreMessage(String code) => switch (code) {
        'permission-denied' => 'No tenés permiso para hacer esto.',
        'unavailable' =>
          'Sin conexión. Los cambios se guardarán al recuperarla.',
        'not-found' => 'El elemento ya no existe.',
        _ => 'Error al acceder a los datos ($code).',
      };

  @override
  String toString() => message;
}
