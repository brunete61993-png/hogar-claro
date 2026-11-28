import 'package:firebase_auth/firebase_auth.dart';

/// Error de dominio con mensaje apto para mostrar al usuario.
class AppException implements Exception {
  const AppException(this.message, {this.cause});

  final String message;
  final Object? cause;

  /// Traduce excepciones de Firebase a mensajes claros en español.
  factory AppException.from(Object error) {
    if (error is AppException) return error;
    if (error is FirebaseAuthException) {
      final known = _authMessage(error.code);
      // Códigos genéricos ("unknown", "internal-error"): el detalle real
      // viene en el mensaje (p. ej. CONFIGURATION_NOT_FOUND).
      final detail = error.message ?? '';
      return AppException(
        known.endsWith('(${error.code}).') && detail.isNotEmpty
            ? '$known\n$detail'
            : known,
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
        'invalid-credential' ||
        'invalid-login-credentials' =>
          'Correo o contraseña incorrectos.',
        'requires-recent-login' =>
          'Por seguridad, cerrá sesión y volvé a entrar antes de hacer esto.',
        'email-already-in-use' => 'Ya existe una cuenta con ese correo.',
        'weak-password' => 'La contraseña es muy débil (mínimo 6 caracteres).',
        'too-many-requests' =>
          'Demasiados intentos. Esperá unos minutos y probá de nuevo.',
        'network-request-failed' => 'Sin conexión a internet.',
        'operation-not-allowed' =>
          'El ingreso con correo no está habilitado en Firebase '
              '(Authentication → Método de acceso).',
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
