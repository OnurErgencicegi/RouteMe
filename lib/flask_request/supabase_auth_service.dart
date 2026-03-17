import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAuthService {
  final SupabaseClient _client = Supabase.instance.client;

  Session? get currentSession => _client.auth.currentSession;

  // Senkron getter — hâlâ kullanılabilir (cache'den okur)
  String? get accessToken {
    return _client.auth.currentSession?.accessToken;
  }

  // ✅ Async getter — expire kontrolü + otomatik refresh
  Future<String?> getValidAccessToken() async {
    final session = _client.auth.currentSession;
    if (session == null) return null;

    final expiresAt = session.expiresAt;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    if (expiresAt != null && expiresAt - now < 300) {
      // 5 dakikadan az kalmışsa refresh et
      try {
        final refreshed = await _client.auth.refreshSession();
        return refreshed.session?.accessToken;
      } catch (e) {
        // Refresh başarısız — oturumu sonlandır
        await _client.auth.signOut();
        return null;
      }
    }

    return session.accessToken;
  }

  // --------------------------------------------------
  // GİRİŞ
  // --------------------------------------------------
  Future<AuthResponse> signInWithEmail(String email, String password) async {
    return await _client.auth.signInWithPassword(
      email: email,
      password: password,
    );
  }

  // --------------------------------------------------
  // KAYIT (OTP MAIL GÖNDERİR)
  // --------------------------------------------------
  Future<AuthResponse> signUpWithEmail(String email, String password) async {
    return await _client.auth.signUp(
      email: email,
      password: password,
    );
  }

  // ⚠️ NOT:
  // verifySignupOtp ve resendSignupOtp
  // BACKEND DOĞRULAMA KULLANIYORSAN ÇAĞRILMAMALI

  // --------------------------------------------------
  // GOOGLE LOGIN
  // --------------------------------------------------
  Future<void> signInWithGoogle() async {
    await _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: 'io.supabase.routeappyeni://login-callback',
    );
  }

  // --------------------------------------------------
  // ÇIKIŞ
  // --------------------------------------------------
  Future<void> signOut() async {
    await _client.auth.signOut();
  }
}
