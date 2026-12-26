class AppConfig {
  AppConfig._();

  static const String _rawSupabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://vvfzsfabgopyuxanqsrd.supabase.co',
  );

  /// Base Project URL Supabase (otomatis menghapus akhiran `/rest/v1/` jika ada).
  static String get supabaseUrl {
    final trimmed = _rawSupabaseUrl.trim();
    if (trimmed.endsWith('/rest/v1/')) {
      return trimmed.substring(0, trimmed.length - '/rest/v1/'.length);
    }
    if (trimmed.endsWith('/rest/v1')) {
      return trimmed.substring(0, trimmed.length - '/rest/v1'.length);
    }
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  /// Publishable Key (aman untuk client-side Flutter Web dengan RLS aktif).
  /// JANGAN PERNAH menaruh secret/service_role key di Flutter Web.
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_9MJZkAVbpfe9ev5b7LTMIA_FoWA3iPk',
  );

  static const String storageBucket = String.fromEnvironment(
    'SUPABASE_STORAGE_BUCKET',
    defaultValue: 'tax-vault',
  );

  static const String zipFunctionName = String.fromEnvironment(
    'SUPABASE_ZIP_FUNCTION',
    defaultValue: 'create-tax-zip',
  );

  static const int maxFileSizeBytes = 50 * 1024 * 1024; // 50 MB per file

  static const List<String> allowedExtensions = [
    'pdf',
    'zip',
    'xlsx',
    'xls',
    'csv',
    'jpg',
    'jpeg',
    'png',
    'webp',
  ];

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty &&
      supabaseAnonKey.trim().isNotEmpty &&
      !supabaseUrl.contains('YOUR_PROJECT_REF');
}
