import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // Supabase eklendi
import 'package:routeappyeni/auth/user_session.dart'; // UserSession eklendi
import 'verify_screen.dart';

class RegisterScreen extends StatefulWidget {
  final VoidCallback onRegisterSuccess;

  const RegisterScreen({
    super.key,
    required this.onRegisterSuccess,
  });

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _apiProvider = ApiProvider();

  // --- CONTROLLERLAR ---
  final _emailController =
      TextEditingController(text: "onurergencicegii@gmail.com");
  final _passwordController = TextEditingController(text: "qwe12345");
  final _nicknameController = TextEditingController(text: "onur_erg07");

  bool _isLoading = false;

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
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }

  // --- ÖNEMLİ: ZOMBİ OTURUM TEMİZLİĞİ ---
  // Kayıt olmadan önce cihazdaki eski kalıntıları temizler.
  Future<void> _clearGhostSession() async {
    try {
      // 1. Supabase'den çıkış yap (Varsa eski tokeni siler)
      await Supabase.instance.client.auth.signOut();

      // 2. Sizin lokal session yöneticinizi temizle
      UserSession().clearSession();

      debugPrint("🧹 Kayıt öncesi temizlik yapıldı.");
    } catch (e) {
      debugPrint("Temizlik sırasında önemsiz hata: $e");
    }
  }

  // --- YAŞ KONTROLÜ (18+) ---
  bool _isAdult(DateTime birthDate) {
    DateTime today = DateTime.now();
    int age = today.year - birthDate.year;
    if (today.month < birthDate.month ||
        (today.month == birthDate.month && today.day < birthDate.day)) {
      age--;
    }
    return age >= 18;
  }

  // --- TARİH SEÇ VE KAYIT OL ---
  Future<void> _selectDateAndRegister() async {
    if (!_validateInputs()) return;

    // Klavyeyi kapat
    FocusScope.of(context).unfocus();

    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: "DOĞUM TARİHİNİZİ SEÇİN",
      cancelText: "İPTAL",
      confirmText: "DEVAM ET",
    );

    if (picked != null) {
      if (_isAdult(picked)) {
        _register(picked);
      } else {
        _showSnackBar(
            "Üzgünüz, uygulamayı kullanmak için 18 yaşından büyük olmalısınız.");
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
    final validCharacters = RegExp(r'^[a-zA-Z0-9_.]+$');
    if (!validCharacters.hasMatch(nickname)) {
      _showSnackBar("Kullanıcı adı geçersiz karakterler içeriyor.");
      return false;
    }
    return true;
  }

  // --- API KAYIT BAŞLATMA ---
  Future<void> _register(DateTime birthDate) async {
    setState(() => _isLoading = true);

    // ADIM 0: TEMİZLİK (Eski hatayı önlemek için)
    await _clearGhostSession();

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final nickname = _nicknameController.text.trim();
    final String birthDateStr =
        "${birthDate.year}-${birthDate.month.toString().padLeft(2, '0')}-${birthDate.day.toString().padLeft(2, '0')}";

    try {
      // 1. ADIM: Flask'a "Kaydı Başlat" diyoruz
      await _apiProvider.registerInit(
          email: email,
          password: password,
          nickname: nickname,
          birthDate: birthDateStr);

      _showSnackBar("Doğrulama kodu gönderildi.", isError: false);

      // 2. ADIM: Doğrulama Ekranına Git
      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => VerifyScreen(
              email: email,
              nickname: nickname,
              birthDate: birthDateStr,
              onVerificationSuccess: widget.onRegisterSuccess,
            ),
          ),
        );
      }
    } catch (e) {
      // Hata mesajını temizle
      String errorMsg = e.toString().replaceAll('Exception: ', '');

      // Eğer hala refresh token hatası geliyorsa kullanıcıya gösterme, logla.
      if (errorMsg.contains("Refresh token")) {
        debugPrint("Arka plan token hatası yutuldu: $errorMsg");
      } else {
        _showSnackBar(errorMsg);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          TextField(
            controller: _nicknameController,
            inputFormatters: [
              FilteringTextInputFormatter.deny(RegExp(r'\s')),
              FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_.]')),
            ],
            maxLength: 30,
            decoration: const InputDecoration(
              labelText: "Kullanıcı Adı",
              prefixIcon: Icon(Icons.badge),
              border: OutlineInputBorder(),
              counterText: "",
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: "Email",
              prefixIcon: Icon(Icons.email),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _passwordController,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: "Şifre",
              prefixIcon: Icon(Icons.lock),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: () => _selectDateAndRegister(),
              child: const Text("Kayıt Ol", style: TextStyle(fontSize: 16)),
            ),
          ),
        ],
      ),
    );
  }
}
