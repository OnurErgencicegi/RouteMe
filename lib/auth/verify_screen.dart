import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/auth/user_session.dart';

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
  Timer? _timer;
  int _start = 60;
  bool _canResend = false;
  int _retryCount = 0;

  @override
  void initState() {
    super.initState();
    startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  void startTimer({int duration = 60}) {
    if (!mounted) return;
    setState(() {
      _canResend = false;
      _start = duration;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_start == 0) {
        setState(() {
          t.cancel();
          _canResend = true;
        });
      } else {
        setState(() => _start--);
      }
    });
  }

  void _showSnackBar(String message, {Color color = const Color(0xFFE05C5C)}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }

  Future<void> _resendCode() async {
    setState(() => _isLoading = true);
    try {
      await _apiProvider.resendCode(widget.email);
      _retryCount++;
      final int newDuration = 60 * (_retryCount + 1);
      if (mounted) {
        _showSnackBar(
          "Kod gönderildi. Sonraki bekleme: $newDuration sn",
          color: _teal,
        );
        startTimer(duration: newDuration);
      }
    } catch (e) {
      if (mounted) {
        _showSnackBar(e.toString().replaceAll('Exception: ', ''),
            color: Colors.orange);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _verify() async {
    final code = _codeController.text.trim();
    if (code.length < 6) return;

    setState(() => _isLoading = true);

    try {
      debugPrint("🟡 Backend'e verification request gönderiliyor...");
      final data = await _apiProvider.verifyEmailCode(
        email: widget.email,
        code: code,
        nickname: widget.nickname,
        birthDate: widget.birthDate,
      );

      final profile = data['profile'];
      final sessionData = data['session'];
      debugPrint("✅ Backend yanıt verdi: ${data['message']}");

      if (sessionData == null || sessionData['refresh_token'] == null) {
        throw Exception("Backend session döndürmedi.");
      }

      try {
        final refreshToken = sessionData['refresh_token'];
        debugPrint("🟡 Supabase session kuruluyor...");
        await Supabase.instance.client.auth.setSession(refreshToken);
        debugPrint("✅ Supabase session başarıyla kuruldu.");

        // UserSession'ı hemen güncelle ki auth listener
        // _initializeUserSession'a gerek duymadan devam etsin.
        if (profile != null) {
          UserSession().saveSession(
            id: profile['user_id'],
            nick: profile['nick_name'] ?? widget.nickname,
            pfp: profile['pfp_image_url'] ?? "",
          );
          debugPrint("✅ UserSession kaydedildi: ${UserSession().nickName}");
        }

        // ── Navigasyonu main.dart'taki onAuthStateChange dinleyicisine bırak ──
        // setSession çağrısı yukarıda AuthChangeEvent.signedIn'i tetikler.
        // _MyAppState._setupAuthListener() bunu yakalar ve _isLoggedIn = true
        // yaparak HomeScreen'i render eder.
        //
        // Burada Navigator.pop veya başka bir navigasyon YAPMA;
        // aksi hâlde widget ağacı yeniden inşa edilirken çakışma olur
        // ve ekran siyah kalır.

        if (mounted) {
          _showSnackBar("Doğrulama başarılı! Giriş yapılıyor...", color: _teal);
          // Kısa bir gecikme: snackbar görünsün, sonra auth stream devralır.
          await Future.delayed(const Duration(milliseconds: 600));
        }

        // onVerificationSuccess callback'i hâlâ çağırıyoruz çünkü
        // bazı durumlarda (test, mock) dışarıdan bağımlılık olabilir;
        // ama asıl navigasyonu auth stream halleder.
        if (mounted) widget.onVerificationSuccess();
      } catch (supabaseError) {
        debugPrint("🛑 Supabase session hatası: $supabaseError");

        final currentSession = Supabase.instance.client.auth.currentSession;

        if (currentSession != null) {
          debugPrint("✅ Session zaten mevcut, devam ediliyor.");
          if (profile != null) {
            UserSession().saveSession(
              id: profile['user_id'],
              nick: profile['nick_name'] ?? widget.nickname,
              pfp: profile['pfp_image_url'] ?? "",
            );
          }
          if (mounted) {
            _showSnackBar("Doğrulama başarılı! Giriş yapılıyor...",
                color: _teal);
            await Future.delayed(const Duration(milliseconds: 600));
            widget.onVerificationSuccess();
          }
        } else {
          if (mounted) {
            _showSnackBar(
              "Doğrulama başarılı ancak oturum açılamadı. Lütfen giriş yapın.",
              color: Colors.orange,
            );
            Navigator.pop(context);
          }
        }
      }
    } catch (e) {
      debugPrint("❌ Verification hatası: $e");
      if (mounted) {
        _showSnackBar("Hata: ${e.toString().replaceAll('Exception: ', '')}");
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: _bgColor,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: _textPrimary, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          "Hesabı Doğrula",
          style: TextStyle(
              color: _textPrimary, fontWeight: FontWeight.w700, fontSize: 16),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 16, 28, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 24),

            // Icon ring
            Center(
              child: Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: _tealPale,
                  shape: BoxShape.circle,
                  border: Border.all(color: _tealMid, width: 2),
                ),
                child: const Icon(
                  Icons.mark_email_read_outlined,
                  size: 40,
                  color: _teal,
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Title
            const Text(
              "Doğrulama Kodu Gönderildi",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: _textPrimary,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),

            // Subtitle
            Text(
              "${widget.email}\nadresine gelen 6 haneli kodu girin.",
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontSize: 13, color: _textMuted, height: 1.5),
            ),
            const SizedBox(height: 36),

            // Code input
            Container(
              decoration: BoxDecoration(
                color: _cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _tealMid, width: 1.5),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x08000000),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: TextField(
                controller: _codeController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 32,
                  letterSpacing: 12,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  counterText: "",
                  hintText: "------",
                  hintStyle: TextStyle(
                    fontSize: 28,
                    letterSpacing: 10,
                    color: _tealMid,
                    fontWeight: FontWeight.w700,
                  ),
                  contentPadding: EdgeInsets.symmetric(vertical: 20),
                ),
                onChanged: (v) {
                  if (v.length == 6) _verify();
                },
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              "6 hane dolunca otomatik doğrulanır",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: _textMuted),
            ),
            const SizedBox(height: 28),

            // Verify button
            GestureDetector(
              onTap: _isLoading ? null : _verify,
              child: Container(
                height: 52,
                decoration: BoxDecoration(
                  color: _isLoading ? _teal.withOpacity(0.6) : _teal,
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
                  child: _isLoading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2.5),
                        )
                      : const Text(
                          "Onayla",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Resend
            Center(
              child: GestureDetector(
                onTap: (_canResend && !_isLoading) ? _resendCode : null,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: _canResend ? _tealPale : _bgColor,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _canResend ? _tealMid : _border,
                    ),
                  ),
                  child: Text(
                    _canResend
                        ? "Kodu Tekrar Gönder"
                        : "Tekrar göndermek için $_start sn bekleyin",
                    style: TextStyle(
                      color: _canResend ? _teal : _textMuted,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Back
            Center(
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: const Text(
                  "E-postayı yanlış mı girdiniz? Geri Dön",
                  style: TextStyle(
                    color: _textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
