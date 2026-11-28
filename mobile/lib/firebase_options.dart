import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'services/env_config.dart';

/// Default [FirebaseOptions] sourced from `--dart-define-from-file=../.env.local`.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    return const FirebaseOptions(
      apiKey: EnvConfig.firebaseApiKey,
      appId: EnvConfig.firebaseAppId,
      messagingSenderId: EnvConfig.firebaseMessagingSenderId,
      projectId: EnvConfig.firebaseProjectId,
      authDomain: EnvConfig.firebaseAuthDomain,
      storageBucket: EnvConfig.firebaseStorageBucket,
      measurementId: EnvConfig.firebaseMeasurementId,
    );
  }
}
