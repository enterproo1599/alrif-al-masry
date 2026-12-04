import 'package:flutter/foundation.dart' show kIsWeb;

/// Compile-time configuration. No secret is ever committed: pass values with
/// `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`.
class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabaseAnonKey,
    this.environment = 'production',
  });

  factory AppConfig.fromEnvironment() {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_ANON_KEY');
    const env = String.fromEnvironment('APP_ENV', defaultValue: 'production');
    return const AppConfig(
      supabaseUrl: url,
      supabaseAnonKey: key,
      environment: env,
    );
  }

  final String supabaseUrl;
  final String supabaseAnonKey;
  final String environment;

  bool get hasSupabase => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
  bool get isProduction => environment == 'production';
  bool get isWeb => kIsWeb;
}
