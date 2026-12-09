import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/auth/user_session.dart';
import 'package:url_launcher/url_launcher.dart';
import 'verify_screen.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF4F6F8);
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

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nicknameController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _privacyAccepted = false;

  String? _nicknameError;
  String? _emailError;
  String? _passwordError;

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
    return age >= 16;
  }

  Future<void> _selectDateAndRegister() async {
    if (!_validateInputs()) return;
    FocusScope.of(context).unfocus();

    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 16, now.month, now.day),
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
            "Uygulamayı kullanmak için 16 yaşından büyük olmalısınız.");
      }
    }
  }

  bool _validateInputs() {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final nickname = _nicknameController.text.trim();

    bool valid = true;

    String? nicknameErr;
    String? emailErr;
    String? passwordErr;

    if (nickname.isEmpty) {
      nicknameErr = "Kullanıcı adı gerekli.";
      valid = false;
    } else if (nickname.length < 3 || nickname.length > 30) {
      nicknameErr = "Kullanıcı adı 3-30 karakter olmalıdır.";
      valid = false;
    } else if (!RegExp(r'^[a-zA-Z0-9_.]+$').hasMatch(nickname)) {
      nicknameErr = "Kullanıcı adı geçersiz karakterler içeriyor.";
      valid = false;
    }

    if (email.isEmpty) {
      emailErr = "Email gerekli.";
      valid = false;
    } else if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      emailErr = "Geçerli bir e-posta adresi girin.";
      valid = false;
    }

    if (password.isEmpty) {
      passwordErr = "Şifre gerekli.";
      valid = false;
    } else if (password.length < 6) {
      passwordErr = "Şifre en az 6 karakter olmalı.";
      valid = false;
    }

    if (!_privacyAccepted) {
      _showSnackBar("Gizlilik Politikası'nı kabul etmelisiniz.");
      valid = false;
    }

    setState(() {
      _nicknameError = nicknameErr;
      _emailError = emailErr;
      _passwordError = passwordErr;
    });

    return valid;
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
    if (_isLoading) {
      return Container(
        color: _bgColor,
        child: const Center(
          child: CircularProgressIndicator(color: _teal),
        ),
      );
    }

    return AbsorbPointer(
      absorbing: _isLoading,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Kullanıcı adı
            const _FieldLabel(label: "Kullanıcı Adı"),
            const SizedBox(height: 6),
            _InputField(
              controller: _nicknameController,
              hint: "",
              prefixIcon: Icons.badge_outlined,
              errorText: _nicknameError,
              inputFormatters: [
                FilteringTextInputFormatter.deny(RegExp(r'\s')),
                FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_.]')),
                LengthLimitingTextInputFormatter(30),
              ],
              onChanged: (_) {
                if (_nicknameError != null) {
                  setState(() => _nicknameError = null);
                }
              },
            ),
            const SizedBox(height: 16),

            // Email
            const _FieldLabel(label: "Email"),
            const SizedBox(height: 6),
            _InputField(
              controller: _emailController,
              hint: "",
              prefixIcon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
              errorText: _emailError,
              onChanged: (_) {
                if (_emailError != null) {
                  setState(() => _emailError = null);
                }
              },
            ),
            const SizedBox(height: 16),

            // Şifre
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
              child: const Row(
                children: [
                  Icon(Icons.info_outline, size: 15, color: _teal),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "Kayıt sırasında doğum tarihiniz istenecek. Uygulama 16+ içindir.",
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
            const SizedBox(height: 16),

            // Privacy Policy checkbox
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Checkbox(
                  value: _privacyAccepted,
                  activeColor: _teal,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4)),
                  onChanged: (val) =>
                      setState(() => _privacyAccepted = val ?? false),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () =>
                        setState(() => _privacyAccepted = !_privacyAccepted),
                    child: RichText(
                      text: TextSpan(
                        style: const TextStyle(
                            fontSize: 12, color: _textMuted, height: 1.4),
                        children: [
                          const TextSpan(text: "Okudum ve kabul ediyorum: "),
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: GestureDetector(
                              onTap: () => launchUrl(
                                Uri.parse(
                                    "https://onurergencicegi.github.io/Rotala-privacy-policy/privacy_policy.html"),
                                mode: LaunchMode.externalApplication,
                              ),
                              child: const Text(
                                "Gizlilik Politikası",
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _teal,
                                  fontWeight: FontWeight.w700,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Kayıt Ol button
            _PrimaryButton(
              label: "Kayıt Ol",
              onTap: _selectDateAndRegister,
            ),
          ],
        ),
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
  final List<TextInputFormatter>? inputFormatters;
  final String? errorText;
  final ValueChanged<String>? onChanged;

  const _InputField({
    required this.controller,
    required this.hint,
    required this.prefixIcon,
    this.obscure = false,
    this.suffixIcon,
    this.keyboardType,
    this.inputFormatters,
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
            inputFormatters: inputFormatters,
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
              color: _teal.withValues(alpha: 0.28),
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
