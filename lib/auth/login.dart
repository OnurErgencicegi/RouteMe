import 'dart:io';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/auth/user_session.dart';
import 'register.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);

const _bgColor = Color(0xFFF7F5F2);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

// ─────────────────────────────────────────────────────────────────────────────

Future<void> globalSessionCleanup() async {
  debugPrint("OTURUM KURTARILAMADI. Zorunlu Çıkış Yapılıyor.");
  await Supabase.instance.client.auth.signOut();
  UserSession().clearSession();
}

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
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _logRefreshToken();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showSnackBar(String message, {bool isError = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? const Color(0xFFE05C5C) : _teal,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Future<void> _login() async {
    final identifier = _identifierController.text.trim();
    final password = _passwordController.text;

    if (identifier.isEmpty || password.isEmpty) {
      _showSnackBar("Email ve şifre gereklidir.");
      return;
    }

    setState(() => _isLoading = true);

    try {
      debugPrint("🟡 Backend'e istek gönderiliyor...");
      final data = await _apiProvider.loginSmart(
        identifier: identifier,
        password: password,
      );
      debugPrint("🟢 Backend yanıt verdi. Giriş bilgileri doğru.");

      final sessionData = data['session'];
      final refreshToken = sessionData?['refresh_token'];

      if (refreshToken != null) {
        try {
          debugPrint("🟡 Supabase oturumu kuruluyor...");
          await Supabase.instance.client.auth.setSession(refreshToken);
          debugPrint("🟢 Supabase session başarıyla kuruldu.");

          final profile = data['profile'];
          if (profile != null) {
            UserSession().saveSession(
              nick: profile['nick_name'] ?? profile['user_name'],
              pfp: profile['profile_image_url'] ?? profile['pfp_image_url'],
            );
          }
        } catch (e) {
          debugPrint("⚠️ Supabase bağlantı hatası (yutuldu): $e");
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text(
                    "Giriş yapıldı (Çevrimdışı Mod). Bulut özellikleri kısıtlı olabilir."),
                backgroundColor: Colors.orange,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                duration: const Duration(seconds: 2),
              ),
            );
          }
        }
      }
    } catch (e) {
      debugPrint("❌ GİRİŞ HATASI: $e");
      final errMessage = e.toString();
      if (errMessage.contains('SocketException')) {
        _showSnackBar("Sunucuya bağlanılamadı. IP adresini kontrol edin.");
      } else {
        _showSnackBar("Hata: ${errMessage.replaceAll('Exception:', '')}");
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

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
      backgroundColor: _bgColor,
      body: SafeArea(
        child: Column(
          children: [
            // ── Brand header ──────────────────────────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(28, 40, 28, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Logo mark
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: _teal,
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: [
                        BoxShadow(
                          color: _teal.withOpacity(0.30),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.route_rounded,
                        color: Colors.white, size: 26),
                  ),
                  const SizedBox(height: 20),
                  RichText(
                    text: const TextSpan(
                      children: [
                        TextSpan(
                          text: "Route",
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            color: _textPrimary,
                            letterSpacing: -1.0,
                          ),
                        ),
                        TextSpan(
                          text: "Me",
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            color: _teal,
                            letterSpacing: -1.0,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    "Gideceğin her yere bir rota var.",
                    style: TextStyle(
                      fontSize: 14,
                      color: _textMuted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),

            // ── Tab card ──────────────────────────────────────────────────
            Expanded(
              child: Container(
                decoration: const BoxDecoration(
                  color: _cardColor,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x0A000000),
                      blurRadius: 24,
                      offset: Offset(0, -4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Tab selector
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                      child: Container(
                        height: 46,
                        decoration: BoxDecoration(
                          color: _bgColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: _border),
                        ),
                        child: TabBar(
                          controller: _tabController,
                          indicator: BoxDecoration(
                            color: _teal,
                            borderRadius: BorderRadius.circular(11),
                            boxShadow: [
                              BoxShadow(
                                color: _teal.withOpacity(0.25),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          indicatorSize: TabBarIndicatorSize.tab,
                          dividerColor: Colors.transparent,
                          labelColor: Colors.white,
                          unselectedLabelColor: _textMuted,
                          labelStyle: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                          padding: const EdgeInsets.all(4),
                          tabs: const [
                            Tab(text: "Giriş Yap"),
                            Tab(text: "Kayıt Ol"),
                          ],
                        ),
                      ),
                    ),

                    Expanded(
                      child: _isLoading
                          ? const Center(
                              child: CircularProgressIndicator(color: _teal))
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
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoginTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Email field
          _FieldLabel(label: "Email veya Kullanıcı Adı"),
          const SizedBox(height: 6),
          _InputField(
            controller: _identifierController,
            hint: "ornek@mail.com",
            prefixIcon: Icons.person_outline_rounded,
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 16),

          // Password field
          _FieldLabel(label: "Şifre"),
          const SizedBox(height: 6),
          _InputField(
            controller: _passwordController,
            hint: "••••••••",
            prefixIcon: Icons.lock_outline_rounded,
            obscure: _obscurePassword,
            suffixIcon: GestureDetector(
              onTap: () => setState(() => _obscurePassword = !_obscurePassword),
              child: Icon(
                _obscurePassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: _textMuted,
                size: 20,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Stay logged in
          Row(
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: Checkbox(
                  value: _keepLoggedIn,
                  onChanged: (v) => setState(() => _keepLoggedIn = v ?? false),
                  activeColor: _teal,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4)),
                  side: const BorderSide(color: _border, width: 1.5),
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                "Oturumu açık tut",
                style: TextStyle(
                    fontSize: 13,
                    color: _textMuted,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Login button
          _PrimaryButton(
            label: "Giriş Yap",
            onTap: _login,
          ),
          const SizedBox(height: 20),

          // Divider
          Row(
            children: [
              const Expanded(child: Divider(color: _border)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  "veya",
                  style: TextStyle(
                      fontSize: 12,
                      color: _textMuted,
                      fontWeight: FontWeight.w600),
                ),
              ),
              const Expanded(child: Divider(color: _border)),
            ],
          ),
          const SizedBox(height: 20),

          // Google button
          _GoogleButton(onTap: _signInWithGoogle),
        ],
      ),
    );
  }
}

// ─── Shared Input Widgets ─────────────────────────────────────────────────────

class _FieldLabel extends StatelessWidget {
  final String label;
  const _FieldLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: _textPrimary,
        letterSpacing: 0.2,
      ),
    );
  }
}

class _InputField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData prefixIcon;
  final bool obscure;
  final Widget? suffixIcon;
  final TextInputType? keyboardType;

  const _InputField({
    required this.controller,
    required this.hint,
    required this.prefixIcon,
    this.obscure = false,
    this.suffixIcon,
    this.keyboardType,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _bgColor,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _border),
      ),
      child: TextField(
        controller: controller,
        obscureText: obscure,
        keyboardType: keyboardType,
        style: const TextStyle(
            fontSize: 14, fontWeight: FontWeight.w600, color: _textPrimary),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle:
              const TextStyle(color: _textMuted, fontWeight: FontWeight.w400),
          prefixIcon: Icon(prefixIcon, color: _textMuted, size: 19),
          suffixIcon: suffixIcon,
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _PrimaryButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: _teal,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: _teal.withOpacity(0.30),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Center(
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.3,
            ),
          ),
        ),
      ),
    );
  }
}

class _GoogleButton extends StatelessWidget {
  final VoidCallback onTap;
  const _GoogleButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: _cardColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border, width: 1.5),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              "assets/google_logo.png",
              height: 22,
              errorBuilder: (_, __, ___) =>
                  const Icon(Icons.login, size: 20, color: _textMuted),
            ),
            const SizedBox(width: 10),
            const Text(
              "Google ile devam et",
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
