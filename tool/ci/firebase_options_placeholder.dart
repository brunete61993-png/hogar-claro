// Configuración PROVISORIA usada solo por `flutter analyze` en CI cuando
// todavía no existe la real. Nunca se incluye en una APK.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => const FirebaseOptions(
        apiKey: 'placeholder',
        appId: '1:0:android:0',
        messagingSenderId: '0',
        projectId: 'placeholder',
      );
}
