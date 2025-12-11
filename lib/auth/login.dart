import 'package:flutter/material.dart';
import 'package:routeappyeni/main.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// --- IMPORTLAR ---
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/auth/user_session.dart';
import 'register.dart';

// ----------------
Future<void> globalSessionCleanup() async {
  debugPrint("OTURUM KURTARILAMADI. Zorunlu Çıkış Yapılıyor.");

  // 1. Supabase'in lokal jetonunu temizle (Secure Storage)
  await Supabase.instance.client.auth.signOut();

  // 2. Uygulamanızın kaydettiği yerel kullanıcı verisini temizleyin
  UserSession().clearSession();
}

// Jeton kontrolü için daha sağlam yardımcı fonksiyon
void _logRefreshToken() {
  // currentSession yerine get_session kullanmak bazen daha güvenilir bilgi verebilir.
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

  // Varsayılan değerler burada ayarlanıyor:
  final _identifierController = TextEditingController(
      text: 'onurergencicegiii@gmail.com'); // <-- Varsayılan Nickname
  final _passwordController =
      TextEditingController(text: 'Asus3248!'); // <-- Varsayılan Şifre

  bool _keepLoggedIn = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    // Uygulama açılışında Refresh Token durumunu kontrol et
    _logRefreshToken(); // <-- Başlangıçta kontrol

    // Oturum durumunu dinleme mantığı
    Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      final session = data.session;

      if (session != null && mounted) {
        // Oturum BAŞARILIYLA kurtarıldıysa, ana ekrana yönlendir.
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const HomeScreen()),
        );
      }
    });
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

  // --- 1. AKILLI GİRİŞ ---
// LoginScreen.dart içinde

  // --- 1. AKILLI GİRİŞ ---
  Future<void> _login() async {
    final identifier = _identifierController.text.trim();
    final password = _passwordController.text;

    if (identifier.isEmpty || password.isEmpty) {
      _showSnackBar("Email/Nickname and password required");
      return;
    }

    setState(() => _isLoading = true);

    try {
      final data = await _apiProvider.loginSmart(
        identifier: identifier,
        password: password,
      );

      // --- DÜZELTME BURADA ---
      // Eskiden: final accessToken = data['session']['access_token'];
      // Doğrusu: setSession bizden REFRESH TOKEN ister.
      final refreshToken = data['session']['refresh_token'];

      if (refreshToken != null) {
        // Supabase'e oturumu REFRESH TOKEN ile kurduruyoruz.
        await Supabase.instance.client.auth.setSession(refreshToken);
      } else {
        throw Exception("Sunucu Refresh Token döndürmedi!");
      }
      // -----------------------

      _logRefreshToken(); // <-- Şimdi burada "Jeton VAR" yazmalı.

      final profile = data['profile'];
      if (profile != null) {
        UserSession().saveSession(
          id: profile['user_id'] ?? profile['id'],
          nick: profile['nick_name'] ?? profile['user_name'],
          pfp: profile['profile_image_url'] ?? profile['pfp_image_url'],
        );
      }
    } catch (e) {
      // ... (Hata yakalama kodlarınız aynı kalıyor) ...
      final errorString = e.toString().replaceAll('Exception: ', '');
      debugPrint("❌ YAKALANAN HATA: $errorString");
      _logRefreshToken();

      if (errorString.contains('Refresh token is not valid')) {
        debugPrint(
            "Giriş sonrası Refresh token hatası SnackBar'dan engellendi.");
        if (Supabase.instance.client.auth.currentSession == null) {
          await globalSessionCleanup();
          _showSnackBar(
              "Giriş başarılı, ancak oturumunuz kaydedilemedi. Lütfen tekrar deneyin.");
        }
      } else if (errorString.contains('Invalid login credentials') ||
          errorString.contains('Giriş başarısız')) {
        _showSnackBar("Giriş bilgileri hatalı veya kullanıcı onaylanmamış.",
            isError: true);
      } else {
        _showSnackBar(errorString);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // --- 3. GOOGLE GİRİŞ (DÜZELTİLDİ) ---
  Future<void> _signInWithGoogle() async {
    try {
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google, // <--- DÜZELTME BURADA: Provider -> OAuthProvider
        redirectTo: 'io.supabase.flutter://login-callback/',
      );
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

                        // Register Screen Çağrısı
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
              )),
          const SizedBox(height: 16),
          TextField(
              controller: _passwordController,
              decoration: const InputDecoration(
                labelText: "Password",
                prefixIcon: Icon(Icons.lock),
                border: OutlineInputBorder(),
              ),
              obscureText: true),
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
            child:
                ElevatedButton(onPressed: _login, child: const Text("Login")),
          ),
          const SizedBox(height: 20),
          const Divider(),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            icon: Image.asset("assets/google_logo.png",
                height: 24, errorBuilder: (c, e, s) => const Icon(Icons.login)),
            label: const Text("Sign in with Google"),
            onPressed: _signInWithGoogle,
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white, foregroundColor: Colors.black),
          )
        ],
      ),
    );
  }
}
