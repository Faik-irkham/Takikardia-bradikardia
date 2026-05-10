import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Mengelola autentikasi via Supabase.
///
/// Menggunakan anonymous sign-in untuk development/testing.
class SupabaseAuthService {
  SupabaseAuthService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  // ─── Public API ────────────────────────────────────────────────────────────

  /// Apakah user sudah login.
  bool get isSignedIn => _client.auth.currentUser != null;

  /// Data user yang sedang login, atau null jika belum login.
  User? get currentUser => _client.auth.currentUser;

  /// Stream perubahan state autentikasi.
  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  /// Login sebagai anonymous user.
  ///
  /// Anonymous user bisa menggunakan app tanpa registrasi.
  /// Data akan tetap tersimpan dan bisa di-link ke akun permanen nanti.
  Future<void> signInAnonymously() async {
    try {
      debugPrint('[Auth] Memulai anonymous sign-in...');
      await _client.auth.signInAnonymously();
      debugPrint('[Auth] Anonymous sign-in berhasil!');
    } catch (e, stack) {
      debugPrint('[Auth] ERROR: $e');
      debugPrint('[Auth] STACK: $stack');
      rethrow;
    }
  }

  /// Keluar dari akun dan hapus sesi Supabase.
  Future<void> signOut() async {
    await _client.auth.signOut();
    debugPrint('[Auth] Sign out berhasil.');
  }
}
