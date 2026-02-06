import 'dart:io'; // SocketException için gerekli
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ❌ main.dart navigation artık AUTH ROOT olduğu için BURAYA İHTİYAÇ YOK
// import 'package:routeappyeni/main.dart';

import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/auth/user_session.dart';
import 'register.dart';

// ----------------
// 🔒 GLOBAL SESSION CLEANUP
// (main.dart tarafından da kullanılıyor, DOKUNULMADI)
Future<void> globalSessionCleanup() async {
  debugPrint("OTURUM KURTARILAMADI. Zorunlu Çıkış Yapılıyor.");
  await Supabase.instance.client.auth.signOut();
  UserSession().clearSession();
}

// ----------------
// 🧪 DEBUG AMAÇLI TOKEN LOG
// PROD'DA kDebugMode ile sarman önerilir ama ŞİMDİLİK DOKUNMADIM
void _logRefreshToken() {
  final session = Supabase.instance.client.auth.currentSession;
  final refreshToken = session?.refreshToken;

  if (refreshToken == null) {
    debugPrint("✅ REFRESH TOKEN DURUMU: Jeton Yok (Null).");
  } else {
    debugPrint(
        "⚠️ REFRESH TOKEN DURUMU: Jeton VAR (Uzunluk: ${refreshToken.length}), User ID: ${session?.user.id}");
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _apiProvider = ApiProvider();

  late TabController _tabController;

  // ⚠️ TEST AMAÇLI HARDCODE – PROD ÖNCESİ SİL
  final _identifierController =
      TextEditingController(text: 'onurergencicegiii@gmail.com');
  final _passwordController = TextEditingController(text: 'Asus3248!');

  bool _keepLoggedIn = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();

    _tabController = TabController(length: 2, vsync: this);

    _logRefreshToken();

    // ❌ AUTH STATE DİNLEYİCİSİ KALDIRILDI
    // ------------------------------------------------------------
    // Bu navigation artık main.dart'ın sorumluluğu.
    // Login ekranı ASLA auth kararını vermez.
    //
    // Supabase.instance.client.auth.onAuthStateChange.listen((data) {
    //   final session = data.session;
    //   if (session != null && mounted) {
    //     Navigator.pushReplacement(
    //       context,
    //       MaterialPageRoute(builder: (context) => const HomeScreen()),
    //     );
    //   }
    // });
    // ------------------------------------------------------------
  }

  void _showSnackBar(String message, {bool isError = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }

  // ------------------------------------------------------------------
  // 🔐 LOGIN FONKSİYONU
  // - Backend doğrular
  // - Supabase session kurar
  // - ASLA navigation yapmaz
  // ------------------------------------------------------------------
  Future<void> _login() async {
    final identifier = _identifierController.text.trim();
    final password = _passwordController.text;

    if (identifier.isEmpty || password.isEmpty) {
      _showSnackBar("Email ve şifre gereklidir.");
      return;
    }

    setState(() => _isLoading = true);

    try {
      // 1️⃣ BACKEND (FLASK) LOGIN
      debugPrint("🟡 Backend'e istek gönderiliyor...");
      final data = await _apiProvider.loginSmart(
        identifier: identifier,
        password: password,
      );
      debugPrint("🟢 Backend yanıt verdi. Giriş bilgileri doğru.");

      // 2️⃣ SUPABASE SESSION KURULUMU
      final sessionData = data['session'];
      final refreshToken = sessionData?['refresh_token'];

      if (refreshToken != null) {
        try {
          debugPrint("🟡 Supabase oturumu kuruluyor...");

          // ⚠️ ÖNEMLİ:
          // Navigation YOK.
          // Sadece session kuruluyor.
          await Supabase.instance.client.auth.setSession(refreshToken);

          debugPrint("🟢 Supabase session başarıyla kuruldu.");

          // 🔹 Profil bilgileri LOCAL session'a yazılır
          final profile = data['profile'];
          if (profile != null) {
            UserSession().saveSession(
              nick: profile['nick_name'] ?? profile['user_name'],
              pfp: profile['profile_image_url'] ?? profile['pfp_image_url'],
            );
          }
        } catch (e) {
          // 🌐 OFFLINE / NETWORK / SDK HATALARI
          // Bilinçli olarak YUTULUR
          debugPrint("⚠️ Supabase bağlantı hatası (yutuldu): $e");

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  "Giriş yapıldı (Çevrimdışı Mod). Bulut özellikleri kısıtlı olabilir.",
                ),
                backgroundColor: Colors.orange,
                duration: Duration(seconds: 2),
              ),
            );
          }
        }
      }

      // ❌ BURADA NAVIGATION YOK
      // ------------------------------------------------
      // main.dart auth listener bunu yapacak
      // ------------------------------------------------
    } catch (e) {
      // ❌ SADECE BACKEND (FLASK) HATALARI
      debugPrint("❌ GİRİŞ HATASI: $e");

      final errMessage = e.toString();

      if (errMessage.contains('SocketException')) {
        _showSnackBar(
            "Sunucuya (Flask) bağlanılamadı. IP adresini kontrol edin.");
      } else {
        _showSnackBar("Hata: ${errMessage.replaceAll('Exception:', '')}");
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ------------------------------------------------------------------
  // 🔑 GOOGLE SIGN-IN
  // (BUNA DOKUNULMADI – main.dart auth state yönetecek)
  // ------------------------------------------------------------------
  Future<void> _signInWithGoogle() async {
    try {
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'io.supabase.flutter://login-callback/',
      );
    } on SocketException catch (_) {
      _showSnackBar("İnternet bağlantısı yok!", isError: true);
    } catch (e) {
      _showSnackBar("Google Sign-In Error: ${e.toString()}");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Login / Register")),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            TabBar(
              controller: _tabController,
              tabs: const [Tab(text: "Login"), Tab(text: "Sign Up")],
            ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildLoginTab(),
                        RegisterScreen(
                          onRegisterSuccess: () {
                            _tabController.animateTo(0);
                          },
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- UI KODLARINA DOKUNULMADI ----------------
  Widget _buildLoginTab() {
    return SingleChildScrollView(
      child: Column(
        children: [
          const SizedBox(height: 20),
          TextField(
            controller: _identifierController,
            decoration: const InputDecoration(
              labelText: "Email or Nickname",
              prefixIcon: Icon(Icons.person),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _passwordController,
            decoration: const InputDecoration(
              labelText: "Password",
              prefixIcon: Icon(Icons.lock),
              border: OutlineInputBorder(),
            ),
            obscureText: true,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Checkbox(
                value: _keepLoggedIn,
                onChanged: (value) =>
                    setState(() => _keepLoggedIn = value ?? false),
              ),
              const Text("Stay logged in"),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _login,
              child: const Text("Login"),
            ),
          ),
          const SizedBox(height: 20),
          const Divider(),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            icon: Image.asset(
              "assets/google_logo.png",
              height: 24,
              errorBuilder: (c, e, s) => const Icon(Icons.login),
            ),
            label: const Text("Sign in with Google"),
            onPressed: _signInWithGoogle,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
            ),
          )
        ],
      ),
    );
  }
}
