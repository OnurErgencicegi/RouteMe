import 'dart:async'; // Timer için gerekli
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'user_session.dart';

class VerifyScreen extends StatefulWidget {
  final String email;
  final String nickname;
  final String birthDate;
  final VoidCallback onVerificationSuccess;

  const VerifyScreen({
    super.key,
    required this.email,
    required this.nickname,
    required this.birthDate,
    required this.onVerificationSuccess,
  });

  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  final _codeController = TextEditingController();
  final _apiProvider = ApiProvider();

  bool _isLoading = false;

  // --- SAYAÇ VE RETRY İÇİN DEĞİŞKENLER ---
  Timer? _timer;
  int _start = 60; // Başlangıç süresi
  bool _canResend = false;
  int _retryCount = 0; // Kaç kere tekrar denediğini sayıyoruz

  @override
  void initState() {
    super.initState();
    startTimer(); // İlk açılışta standart 60sn başlat
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  // --- DİNAMİK SAYAÇ BAŞLATMA ---
  void startTimer({int duration = 60}) {
    if (!mounted) return;

    setState(() {
      _canResend = false;
      _start = duration;
    });

    const oneSec = Duration(seconds: 1);
    _timer?.cancel(); // Varsa eski sayacı öldür

    _timer = Timer.periodic(oneSec, (Timer timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (_start == 0) {
        setState(() {
          timer.cancel();
          _canResend = true;
        });
      } else {
        setState(() {
          _start--;
        });
      }
    });
  }

  // --- AKILLI TEKRAR GÖNDERME (EXPONENTIAL BACKOFF) ---
  Future<void> _resendCode() async {
    setState(() => _isLoading = true);
    try {
      await _apiProvider.resendCode(widget.email);

      // Başarılı olduysa sayacı artır
      _retryCount++;

      // Yeni bekleme süresini hesapla (Her seferinde 60 saniye ekle)
      int newDuration = 60 * (_retryCount + 1);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                "Kod gönderildi! Güvenliğiniz için bir sonraki kod süresi $newDuration saniye olarak ayarlandı."),
            backgroundColor: Colors.blue));

        // Yeni süreyle sayacı başlat
        startTimer(duration: newDuration);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: Colors.orange));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // --- GÜNCELLENMİŞ VE GÜVENLİ VERIFY FONKSİYONU ---
  Future<void> _verify() async {
    final code = _codeController.text.trim();
    if (code.length < 6) return;

    setState(() => _isLoading = true);

    try {
      // 1. BACKEND İLE DOĞRULA
      final data = await _apiProvider.verifyEmailCode(
          email: widget.email,
          code: code,
          nickname: widget.nickname,
          birthDate: widget.birthDate);

      final profile = data['profile'];
      final sessionData = data['session']; // Session verisini al

      // 2. SDK OTURUMUNU KURMA (GÜVENLİ YÖNTEM)
      try {
        if (sessionData != null && sessionData['refresh_token'] != null) {
          final refreshToken = sessionData['refresh_token'];

          // Secure Storage devreye giriyor:
          await Supabase.instance.client.auth.setSession(refreshToken);
          debugPrint("✅ SDK Session Secure Storage'a kuruldu.");
        } else {
          // Token yoksa hata fırlat ki catch bloğuna düşsün
          throw Exception("Backend geçerli token döndürmedi.");
        }
      } catch (e) {
        // HATA YUTMUYORUZ! Kullanıcıyı uyarıyoruz.
        debugPrint("🛑 SDK Session Hatası: $e");
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  "Doğrulama yapıldı ancak oturum açılamadı. Lütfen giriş yapın."),
              backgroundColor: Colors.orange));

          // İşlemi burada kesip kullanıcıyı Login ekranına yönlendirebilirsin
          // veya sadece pop yapabilirsin.
          Navigator.pop(context);
          return;
        }
      }

      // 3. LOCAL SESSION (Kozmetik veriler)
      if (profile != null) {
        UserSession().saveSession(
          id: profile['user_id'] ?? profile['id'],
          nick: profile['nick_name'] ?? widget.nickname,
          pfp: profile['profile_image_url'] ?? "",
        );
      }

      // 4. BAŞARI
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("Doğrulama ve Giriş Başarılı!"),
            backgroundColor: Colors.green));

        Navigator.pop(context);
        widget.onVerificationSuccess();
      }
    } catch (e) {
      // Backend hataları (Örn: Yanlış kod)
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content:
                Text("Hata: ${e.toString().replaceAll('Exception: ', '')}"),
            backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Hesabı Doğrula"), centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          children: [
            const SizedBox(height: 20),
            const Icon(Icons.mark_email_read_outlined,
                size: 80, color: Colors.blueAccent),
            const SizedBox(height: 20),

            Text(
              "Doğrulama Kodu Gönderildi",
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Text(
              "${widget.email}\nadresine gelen kodu giriniz.",
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),

            const SizedBox(height: 30),

            TextField(
              controller: _codeController,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 32, letterSpacing: 8, fontWeight: FontWeight.bold),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.grey.shade100,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                  counterText: "",
                  hintText: "------"),
            ),

            const SizedBox(height: 30),

            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                  onPressed: _isLoading ? null : _verify,
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text("ONAYLA")),
            ),

            const SizedBox(height: 24),

            // --- SAYAÇLI TEKRAR GÖNDER BUTONU ---
            TextButton(
              onPressed: (_canResend && !_isLoading) ? _resendCode : null,
              child: Text(
                _canResend
                    ? "Kodu Tekrar Gönder"
                    : "Tekrar göndermek için $_start sn bekleyin",
                style: TextStyle(
                    color: _canResend ? Colors.blue : Colors.grey,
                    fontWeight: FontWeight.bold),
              ),
            ),

            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("E-postayı yanlış mı girdiniz? Geri Dön",
                  style: TextStyle(color: Colors.grey)),
            )
          ],
        ),
      ),
    );
  }
}
