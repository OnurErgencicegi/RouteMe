import 'dart:io';
import 'package:flutter/material.dart';
import 'package:routeappyeni/auth/exceptions.dart';
import 'package:routeappyeni/auth/secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/auth/user_session.dart';
import 'register.dart';
import 'reset_password_screen.dart'; // ✅ YENİ

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);

const _bgColor = Color(0xFFF4F6F8);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

// ─── Constants ────────────────────────────────────────────────────────────────

const _kMinPasswordLength = 6;
const _kOAuthRedirect = String.fromEnvironment(
  'OAUTH_REDIRECT',
  defaultValue: 'io.supabase.flutter://login-callback/',
);

// ─────────────────────────────────────────────────────────────────────────────

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _apiProvider = ApiProvider();
  final _secureStorage = SecureLocalStorage();

  late TabController _tabController;

  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _keepLoggedIn = true;
  bool _isLoading = false;
  bool _obscurePassword = true;

  String? _identifierError;
  String? _passwordError;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadKeepLoggedInPreference();
  }

  /// Kutu her girişte işaretli başlar; eski sürümde kaydedilmiş "kapalı"
  /// tercihi yeni girişe taşınmaz.
  Future<void> _loadKeepLoggedInPreference() async {
    if (mounted) setState(() => _keepLoggedIn = true);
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

  bool _validateInputs() {
    final identifier = _identifierController.text.trim();
    final password = _passwordController.text;
    bool valid = true;

    String? identifierErr;
    String? passwordErr;

    if (identifier.isEmpty) {
      identifierErr = "Email veya kullanıcı adı gerekli.";
      valid = false;
    } else if (identifier.contains('@')) {
      final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
      if (!emailRegex.hasMatch(identifier)) {
        identifierErr = "Geçerli bir e-posta adresi girin.";
        valid = false;
      }
    } else if (identifier.length < 3) {
      identifierErr = "Kullanıcı adı en az 3 karakter olmalı.";
      valid = false;
    }

    if (password.isEmpty) {
      passwordErr = "Şifre gerekli.";
      valid = false;
    } else if (password.length < _kMinPasswordLength) {
      passwordErr = "Şifre en az $_kMinPasswordLength karakter olmalı.";
      valid = false;
    }

    setState(() {
      _identifierError = identifierErr;
      _passwordError = passwordErr;
    });

    return valid;
  }

  Future<void> _login() async {
    if (!_validateInputs()) return;

    final identifier = _identifierController.text.trim();
    final password = _passwordController.text;

    setState(() => _isLoading = true);

    try {
      final data = await _apiProvider.loginSmart(
        identifier: identifier,
        password: password,
      );

      await _secureStorage.setKeepLoggedIn(_keepLoggedIn);

      final sessionData = data['session'];
      final refreshToken = sessionData?['refresh_token'];

      if (refreshToken != null) {
        try {
          await Supabase.instance.client.auth.setSession(refreshToken);
          final profile = data['profile'];
          if (profile != null) {
            UserSession().saveSession(
              nick: profile['nick_name'] ?? profile['user_name'],
              pfp: profile['profile_image_url'] ?? profile['pfp_image_url'],
            );
          }
        } catch (e) {
          debugPrint('⚠️ Supabase setSession hatası: $e');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('Giriş yapıldı (Çevrimdışı Mod).'),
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
    } on SocketException {
      _showSnackBar(
          'Sunucuya bağlanılamadı. İnternet bağlantınızı kontrol edin.');
    } on BannedAccountException catch (e) {
      // ← YENİ SATIR
      _showBannedDialog(bannedUntil: e.bannedUntil);
    } catch (e) {
      debugPrint('❌ GİRİŞ HATASI: $e');
      _showSnackBar(
          'Giriş başarısız. Bilgilerinizi kontrol edip tekrar deneyin.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    try {
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: _kOAuthRedirect,
      );
    } on SocketException {
      _showSnackBar("İnternet bağlantısı yok!");
    } catch (e) {
      debugPrint('❌ Google Sign-In hatası: $e');
      _showSnackBar("Google ile giriş başarısız. Lütfen tekrar deneyin.");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      body: SafeArea(
        child: Column(
          children: [
            Stack(
              children: [
                // Arka plan görseli
                Positioned.fill(
                  child: Image.asset(
                    'assets/images/login.png',
                    fit: BoxFit.cover,
                  ),
                ),
                // Üzerine hafif karartma (yazı okunabilsin)
                Positioned.fill(
                  child: Container(
                    color: Colors.black.withValues(alpha: 0.25),
                  ),
                ),
                // İçerik
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(28, 40, 28, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: _teal,
                          borderRadius: BorderRadius.circular(15),
                          boxShadow: [
                            BoxShadow(
                              color: _teal.withValues(alpha: 0.30),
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
                                color: Colors.white,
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
                          color: Colors.white70,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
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
                                color: _teal.withValues(alpha: 0.25),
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
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _buildLoginTab(),
                          RegisterScreen(
                            onRegisterSuccess: () =>
                                _tabController.animateTo(0),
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
    return AbsorbPointer(
      absorbing: _isLoading,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _FieldLabel(label: "Email veya Kullanıcı Adı"),
            const SizedBox(height: 6),
            _InputField(
              controller: _identifierController,
              hint: "",
              prefixIcon: Icons.person_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              errorText: _identifierError,
              onChanged: (_) {
                if (_identifierError != null) {
                  setState(() => _identifierError = null);
                }
              },
            ),
            const SizedBox(height: 16),
            const _FieldLabel(label: "Şifre"),
            const SizedBox(height: 6),
            _InputField(
              controller: _passwordController,
              hint: "",
              prefixIcon: Icons.lock_outline_rounded,
              obscure: _obscurePassword,
              errorText: _passwordError,
              onChanged: (_) {
                if (_passwordError != null) {
                  setState(() => _passwordError = null);
                }
              },
              suffixIcon: GestureDetector(
                onTap: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: Checkbox(
                        value: _keepLoggedIn,
                        onChanged: (v) =>
                            setState(() => _keepLoggedIn = v ?? false),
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
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                GestureDetector(
                  onTap: _onForgotPassword,
                  child: const Text(
                    "Şifremi Unuttum",
                    style: TextStyle(
                      fontSize: 13,
                      color: _teal,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            _PrimaryButton(
              label: _isLoading ? "Giriş yapılıyor..." : "Giriş Yap",
              isLoading: _isLoading,
              onTap: _login,
            ),
            const SizedBox(height: 20),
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
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Expanded(child: Divider(color: _border)),
              ],
            ),
            const SizedBox(height: 20),
            _GoogleButton(onTap: _signInWithGoogle),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  // ── Şifremi Unuttum ───────────────────────────────────────────────────────

  void _onForgotPassword() {
    final emailController = TextEditingController();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 28,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 28,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                "Şifremi Sıfırla",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                "E-posta adresinize 6 haneli doğrulama kodu göndereceğiz.",
                style: TextStyle(fontSize: 13, color: _textMuted),
              ),
              const SizedBox(height: 20),
              _InputField(
                controller: emailController,
                hint: "ornek@mail.com",
                prefixIcon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 20),
              _PrimaryButton(
                label: "Kod Gönder",
                onTap: () async {
                  final email = emailController.text.trim();
                  final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
                  if (email.isEmpty || !emailRegex.hasMatch(email)) {
                    _showSnackBar("Geçerli bir e-posta adresi girin.");
                    return;
                  }
                  try {
                    // ✅ OTP kodu gönder — link değil
                    await Supabase.instance.client.auth
                        .resetPasswordForEmail(email);
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    // ✅ Kod + yeni şifre ekranına geç
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ResetPasswordScreen(email: email),
                      ),
                    );
                  } catch (e) {
                    debugPrint('❌ OTP gönderme hatası: $e');
                    _showSnackBar(
                        "Kod gönderilemedi. E-posta adresinizi kontrol edin.");
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _showBannedDialog({String? bannedUntil}) {
    if (!mounted) return;

    String subtitle = 'Hesabın topluluk kurallarını ihlal ettiği için '
        'askıya alınmıştır.';
    if (bannedUntil != null) {
      try {
        final dt = DateTime.parse(bannedUntil).toLocal();
        final formatted =
            '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}.${dt.year} '
            '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
        subtitle += '\n\nBan bitiş tarihi: $formatted';
      } catch (_) {}
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: _cardColor,
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEBEE),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.block_rounded,
                  color: Color(0xFFE53935),
                  size: 32,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Hesap Askıya Alındı',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 13,
                  color: _textMuted,
                  height: 1.55,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: TextButton.styleFrom(
                    backgroundColor: const Color(0xFFFFEBEE),
                    foregroundColor: const Color(0xFFE53935),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text(
                    'Tamam',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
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
  final String? errorText;
  final ValueChanged<String>? onChanged;

  const _InputField({
    required this.controller,
    required this.hint,
    required this.prefixIcon,
    this.obscure = false,
    this.suffixIcon,
    this.keyboardType,
    this.errorText,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null && errorText!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: _bgColor,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: hasError ? const Color(0xFFE05C5C) : _border,
              width: hasError ? 1.5 : 1.0,
            ),
          ),
          child: TextField(
            controller: controller,
            obscureText: obscure,
            keyboardType: keyboardType,
            onChanged: onChanged,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: _textPrimary,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(
                  color: _textMuted, fontWeight: FontWeight.w400),
              prefixIcon: Icon(prefixIcon, color: _textMuted, size: 19),
              suffixIcon: suffixIcon,
              border: InputBorder.none,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: 5),
          Text(
            errorText!,
            style: const TextStyle(
              fontSize: 11,
              color: Color(0xFFE05C5C),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool isLoading;

  const _PrimaryButton({
    required this.label,
    required this.onTap,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 52,
        decoration: BoxDecoration(
          color: isLoading ? _teal.withValues(alpha: 0.65) : _teal,
          borderRadius: BorderRadius.circular(14),
          boxShadow: isLoading
              ? []
              : [
                  BoxShadow(
                    color: _teal.withValues(alpha: 0.30),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
        ),
        child: Center(
          child: isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    valueColor: AlwaysStoppedAnimation(Colors.white),
                  ),
                )
              : Text(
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
