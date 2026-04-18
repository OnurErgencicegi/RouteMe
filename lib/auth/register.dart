import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/auth/user_session.dart';
import 'verify_screen.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF7F5F2);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

// ─────────────────────────────────────────────────────────────────────────────

class RegisterScreen extends StatefulWidget {
  final VoidCallback onRegisterSuccess;

  const RegisterScreen({super.key, required this.onRegisterSuccess});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _apiProvider = ApiProvider();

  // ⚠️ TEST AMAÇLI HARDCODE – PROD ÖNCESİ SİL
  final _emailController =
      TextEditingController(text: "onurergencicegii@gmail.com");
  final _passwordController = TextEditingController(text: "Asus3248!");
  final _nicknameController = TextEditingController(text: "onur_erg07");

  bool _isLoading = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nicknameController.dispose();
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

  Future<void> _clearGhostSession() async {
    try {
      UserSession().clearSession();
      const storage = FlutterSecureStorage();
      await storage.delete(key: 'SUPABASE_SESSION');
      debugPrint("🧹 Register öncesi tam temizlik yapıldı.");
    } catch (e) {
      debugPrint("⚠️ Temizlik sırasında hata (görmezden gelindi): $e");
    }
  }

  bool _isAdult(DateTime birthDate) {
    final today = DateTime.now();
    int age = today.year - birthDate.year;
    if (today.month < birthDate.month ||
        (today.month == birthDate.month && today.day < birthDate.day)) {
      age--;
    }
    return age >= 18;
  }

  Future<void> _selectDateAndRegister() async {
    if (!_validateInputs()) return;
    FocusScope.of(context).unfocus();

    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: "DOĞUM TARİHİNİZİ SEÇİN",
      cancelText: "İPTAL",
      confirmText: "DEVAM ET",
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: _teal,
            onPrimary: Colors.white,
            surface: _cardColor,
          ),
        ),
        child: child!,
      ),
    );

    if (picked != null) {
      if (_isAdult(picked)) {
        _register(picked);
      } else {
        _showSnackBar(
            "Uygulamayı kullanmak için 18 yaşından büyük olmalısınız.");
      }
    }
  }

  bool _validateInputs() {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final nickname = _nicknameController.text.trim();

    if (email.isEmpty || password.isEmpty || nickname.isEmpty) {
      _showSnackBar("Tüm alanları doldurun.");
      return false;
    }
    if (nickname.length < 3 || nickname.length > 30) {
      _showSnackBar("Kullanıcı adı 3-30 karakter olmalıdır.");
      return false;
    }
    final validChars = RegExp(r'^[a-zA-Z0-9_.]+$');
    if (!validChars.hasMatch(nickname)) {
      _showSnackBar("Kullanıcı adı geçersiz karakterler içeriyor.");
      return false;
    }
    return true;
  }

  Future<void> _register(DateTime birthDate) async {
    setState(() => _isLoading = true);
    await _clearGhostSession();

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final nickname = _nicknameController.text.trim();
    final birthStr =
        "${birthDate.year}-${birthDate.month.toString().padLeft(2, '0')}-${birthDate.day.toString().padLeft(2, '0')}";

    try {
      await _apiProvider.registerInit(
        email: email,
        password: password,
        nickname: nickname,
        birthDate: birthStr,
      );

      _showSnackBar("Doğrulama kodu gönderildi.", isError: false);

      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => VerifyScreen(
              email: email,
              nickname: nickname,
              birthDate: birthStr,
              // RegisterScreen'in callback'ini doğrudan ilet.
              // Gerçek navigasyon main.dart'taki auth stream'i halleder;
              // bu callback sadece yedek/bildirim amaçlıdır.
              onVerificationSuccess: widget.onRegisterSuccess,
            ),
          ),
        );
      }
    } catch (e) {
      final msg = e.toString().replaceAll('Exception: ', '');
      if (msg.contains("Refresh token")) {
        debugPrint("Arka plan token hatası yutuldu: $msg");
      } else {
        _showSnackBar(msg);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // _isLoading true iken Scaffold olmadan doğrudan widget döndürmek
    // arka planı siyah gösterir. Container + _bgColor ile düzeltiyoruz.
    if (_isLoading) {
      return Container(
        color: _bgColor,
        child: const Center(
          child: CircularProgressIndicator(color: _teal),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Kullanıcı adı
          const _FieldLabel(label: "Kullanıcı Adı"),
          const SizedBox(height: 6),
          _InputField(
            controller: _nicknameController,
            hint: "onur_erg07",
            prefixIcon: Icons.badge_outlined,
            inputFormatters: [
              FilteringTextInputFormatter.deny(RegExp(r'\s')),
              FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_.]')),
              LengthLimitingTextInputFormatter(30),
            ],
          ),
          const SizedBox(height: 16),

          // Email
          const _FieldLabel(label: "Email"),
          const SizedBox(height: 6),
          _InputField(
            controller: _emailController,
            hint: "ornek@mail.com",
            prefixIcon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 16),

          // Şifre
          const _FieldLabel(label: "Şifre"),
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
          const SizedBox(height: 8),

          // Age note
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _tealPale,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _tealMid),
            ),
            child: Row(
              children: const [
                Icon(Icons.info_outline, size: 15, color: _teal),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Kayıt sırasında doğum tarihiniz istenecek. Uygulama 18+ içindir.",
                    style: TextStyle(
                        fontSize: 11,
                        color: _teal,
                        fontWeight: FontWeight.w600,
                        height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Kayıt Ol button
          _PrimaryButton(
            label: "Kayıt Ol",
            onTap: _selectDateAndRegister,
          ),
        ],
      ),
    );
  }
}

// ─── Shared Widgets ────────────────────────────────────────────────────────────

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
  final List<TextInputFormatter>? inputFormatters;

  const _InputField({
    required this.controller,
    required this.hint,
    required this.prefixIcon,
    this.obscure = false,
    this.suffixIcon,
    this.keyboardType,
    this.inputFormatters,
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
        inputFormatters: inputFormatters,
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
              color: _teal.withOpacity(0.28),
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
