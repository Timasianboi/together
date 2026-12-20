/// Build-time configuration, passed with `--dart-define-from-file=env.json`.
/// Only the public (anon / publishable) key belongs here — never the service-role key.
abstract final class Config {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Must match the App Group in Runner.entitlements and TogetherWidget.entitlements.
  static const appGroupId = String.fromEnvironment('APP_GROUP_ID', defaultValue: 'group.com.together.app');
  static const iOSWidgetKind = 'TogetherWidget';

  static bool get isConfigured => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
