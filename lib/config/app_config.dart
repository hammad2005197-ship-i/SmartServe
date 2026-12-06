/// App configuration. NO secrets live here — everything comes from
/// `--dart-define` values (see README / run_config.example.json).
///
///   flutter run --dart-define-from-file=run_config.json
class AppConfig {
  AppConfig._();

  /// Backend base URL.
  /// Android emulator -> http://10.0.2.2:3000 (your PC's localhost)
  /// Real phone on same Wi-Fi -> http://<your-PC-IP>:3000
  /// Azure -> https://<your-app>.azurewebsites.net
  static const String apiBaseUrl =
      String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:3000');

  /// Web OAuth client ID from Google Cloud (public identifier, not a secret).
  static const String googleServerClientId =
      String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID', defaultValue: '');

  /// Set to true after you add MAPS_API_KEY to android/local.properties.
  static const bool mapsEnabled = bool.fromEnvironment('MAPS_ENABLED', defaultValue: false);

  // Firebase (public client identifiers from the Firebase console, not secrets)
  static const String firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY', defaultValue: '');
  static const String firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID', defaultValue: '');
  static const String firebaseSenderId =
      String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID', defaultValue: '');
  static const String firebaseProjectId =
      String.fromEnvironment('FIREBASE_PROJECT_ID', defaultValue: '');

  static bool get firebaseEnabled =>
      firebaseApiKey.isNotEmpty && firebaseAppId.isNotEmpty && firebaseProjectId.isNotEmpty;

  static bool get googleSignInEnabled => googleServerClientId.isNotEmpty;

  static const String appName = 'SMART SERVE';
  static const String tagline = 'Trusted home services, one tap away';
}
