class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabaseAnonKey,
    required this.defaultApiUrl,
  });

  factory AppConfig.fromEnvironment() => const AppConfig(
    supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
    supabaseAnonKey: String.fromEnvironment('SUPABASE_ANON_KEY'),
    defaultApiUrl: String.fromEnvironment(
      'API_URL',
      defaultValue: 'http://10.0.2.2:8080',
    ),
  );

  final String supabaseUrl;
  final String supabaseAnonKey;
  final String defaultApiUrl;

  bool get hasSupabase =>
      supabaseUrl.startsWith('https://') && supabaseAnonKey.isNotEmpty;
}
