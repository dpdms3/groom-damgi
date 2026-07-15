class SupabaseConfig {
  const SupabaseConfig();

  static const String url = String.fromEnvironment('SUPABASE_URL');
  static const String anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;
}
