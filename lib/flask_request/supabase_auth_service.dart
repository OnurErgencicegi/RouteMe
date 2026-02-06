import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAuthService {
  final SupabaseClient _client = Supabase.instance.client;

  Session? get currentSession => _client.auth.currentSession;

  // 🔧 async kaldırıldı
  String? get accessToken {
    return _client.auth.currentSession?.accessToken;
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
