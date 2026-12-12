/// Centralized compile-time environment configuration loaded via
/// `--dart-define-from-file=../.env.local`.
///
/// Keeping credentials out of tracked source files protects public Git
/// repositories while enabling one-command builds via `mobile/scripts/build_apk.ps1`.
class EnvConfig {
  EnvConfig._();

  static const String supabaseUrl =
      String.fromEnvironment('SUPABASE_URL', defaultValue: '');
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');
  static const String supabaseServiceRoleKey =
      String.fromEnvironment('SUPABASE_SERVICE_ROLE_KEY', defaultValue: '');

  static const String wasenderApiKey =
      String.fromEnvironment('WASENDER_API_KEY', defaultValue: '');
  static const String mapboxAccessToken =
      String.fromEnvironment('MAPBOX_ACCESS_TOKEN', defaultValue: '');

  static const String firebaseApiKey =
      String.fromEnvironment('FIREBASE_API_KEY', defaultValue: '');
  static const String firebaseAppId =
      String.fromEnvironment('FIREBASE_APP_ID', defaultValue: '');
  static const String firebaseMessagingSenderId =
      String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID', defaultValue: '');
  static const String firebaseProjectId =
      String.fromEnvironment('FIREBASE_PROJECT_ID', defaultValue: '');
  static const String firebaseAuthDomain =
      String.fromEnvironment('FIREBASE_AUTH_DOMAIN', defaultValue: '');
  static const String firebaseStorageBucket =
      String.fromEnvironment('FIREBASE_STORAGE_BUCKET', defaultValue: '');
  static const String firebaseMeasurementId =
      String.fromEnvironment('FIREBASE_MEASUREMENT_ID', defaultValue: '');

  static const String googleWebClientId =
      String.fromEnvironment('GOOGLE_WEB_CLIENT_ID', defaultValue: '');
  static const String devTestPassword =
      String.fromEnvironment('DEV_TEST_PASSWORD', defaultValue: '');
  static const String tokenxUpiId =
      String.fromEnvironment('TOKENX_UPI_ID', defaultValue: '');
  static const String tokenxUpiName =
      String.fromEnvironment('TOKENX_UPI_NAME', defaultValue: '');
  static const String tokenxUpiMerchantCode =
      String.fromEnvironment('TOKENX_UPI_MC', defaultValue: '');

  static const String razorpayKeyId =
      String.fromEnvironment('RAZORPAY_KEY_ID', defaultValue: '');
  static const String razorpayMerchantName =
      String.fromEnvironment('RAZORPAY_MERCHANT_NAME', defaultValue: '');
  static const String razorpayFunctionsBaseUrl =
      String.fromEnvironment('RAZORPAY_FUNCTIONS_BASE_URL', defaultValue: '');

  static bool get hasSupabaseConfig =>
      supabaseUrl.isNotEmpty &&
      (supabaseServiceRoleKey.isNotEmpty || supabaseAnonKey.isNotEmpty);

  static bool get hasFirebaseConfig =>
      firebaseApiKey.isNotEmpty && firebaseAppId.isNotEmpty;
}
