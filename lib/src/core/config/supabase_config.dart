/// Konfigurasi koneksi Supabase.
///
/// Ganti [url] dan [anonKey] dengan nilai dari dashboard Supabase:
/// Settings → API → Project URL & anon/public key.
class SupabaseConfig {
  SupabaseConfig._();

  static const String url = 'https://YOUR-PROJECT.supabase.co';
  static const String anonKey = 'YOUR-SUPABASE-ANON-KEY';
}
