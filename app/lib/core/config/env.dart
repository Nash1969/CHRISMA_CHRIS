/// Build-time configuration, passed with `--dart-define-from-file=env/<name>.json` (never committed).
/// Only PUBLIC client values belong here: the Supabase URL and anon key, and Firebase client identifiers.
/// Service-role keys, database passwords, Firebase service accounts and signing secrets must never be added.
abstract final class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  /// Supabase client key: the new publishable key (sb_publishable_…) or, for older projects, the legacy anon key.
  static const supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY',
      defaultValue: String.fromEnvironment('SUPABASE_ANON_KEY'));
  static const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID');
  static const firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const firebaseProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '1.0.6+7');

  /// Debug builds only: start with fictional demo data and the scenario switcher. Ignored in release builds.
  static const demo = bool.fromEnvironment('CHRISMA_DEMO');

  static bool get hasBackend => supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
  static bool get hasFirebase =>
      firebaseApiKey.isNotEmpty && firebaseAppId.isNotEmpty && firebaseSenderId.isNotEmpty && firebaseProjectId.isNotEmpty;
}
