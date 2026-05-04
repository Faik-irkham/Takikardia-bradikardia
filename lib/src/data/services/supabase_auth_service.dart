import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Mengelola autentikasi Google via Supabase.
///
/// Menggunakan native Google Sign-In (bukan OAuth redirect browser)
/// sehingga dialog login muncul langsung dari OS — lebih mulus di Android & iOS.
class SupabaseAuthService {
  SupabaseAuthService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  // Web Client ID dari Google Cloud Console (OAuth 2.0 → Web application).
  // Dibutuhkan di Android & iOS untuk mendapatkan idToken yang valid untuk Supabase.
  // Lihat komentar setup di bawah untuk cara mendapatkannya.
  static const String _webClientId =
      '214612640503-3vqscs4h50kd26s44nrj0vcekps14t4f.apps.googleusercontent.com';

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    serverClientId: _webClientId,
  );

  // ─── Public API ────────────────────────────────────────────────────────────

  /// Apakah user sudah login.
  bool get isSignedIn => _client.auth.currentUser != null;

  /// Data user yang sedang login, atau null jika belum login.
  User? get currentUser => _client.auth.currentUser;

  /// Stream perubahan state autentikasi.
  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;

  /// Tampilkan dialog Google Sign-In dan buat sesi Supabase.
  ///
  /// Melempar [GoogleSignInCancelledException] jika user menutup dialog.
  /// Melempar [GoogleSignInException] jika terjadi error lain.
  Future<void> signInWithGoogle() async {
    final googleUser = await _googleSignIn.signIn();

    if (googleUser == null) {
      // User menutup dialog tanpa memilih akun.
      throw const GoogleSignInCancelledException();
    }

    final googleAuth = await googleUser.authentication;
    final idToken = googleAuth.idToken;

    if (idToken == null) {
      throw const GoogleSignInException(
        'Gagal mendapatkan ID token dari Google. '
        'Pastikan Web Client ID sudah dikonfigurasi dengan benar.',
      );
    }

    await _client.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      accessToken: googleAuth.accessToken,
    );
  }

  /// Keluar dari akun Google dan hapus sesi Supabase.
  Future<void> signOut() async {
    await Future.wait([
      _googleSignIn.signOut(),
      _client.auth.signOut(),
    ]);
  }
}

// ─── Custom Exceptions ─────────────────────────────────────────────────────

class GoogleSignInException implements Exception {
  const GoogleSignInException(this.message);
  final String message;

  @override
  String toString() => message;
}

class GoogleSignInCancelledException extends GoogleSignInException {
  const GoogleSignInCancelledException()
    : super('Login dibatalkan oleh pengguna.');
}
