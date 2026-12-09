// 📁 lib/auth/guest.dart
//
// Misafir modu: uygulama kayıt istemeden açılır. Arka planda Supabase anonim
// oturumu kullanılır; misafir her şeyi görebilir ve rota oluşturabilir.
// Paylaşım, beğeni, takip, yorum gibi iz bırakan işlemler hesap ister.
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:routeappyeni/auth/login.dart';
import 'package:routeappyeni/main.dart' show navigatorKey;

const _teal = Color(0xFF2BAE9A);

/// Şu anki oturum misafir (anonim) mi?
bool get isGuest =>
    Supabase.instance.client.auth.currentUser?.isAnonymous ?? false;

/// Oturum yoksa misafir oturumu açmayı dener. Başarılıysa true döner
/// (ardından auth dinleyicisine signedIn olayı gelir). Supabase'de anonim
/// giriş kapalıysa ya da ağ yoksa false döner; çağıran giriş ekranını gösterir.
Future<bool> signInAsGuest() async {
  try {
    final res = await Supabase.instance.client.auth.signInAnonymously();
    return res.session != null;
  } catch (e) {
    debugPrint('👤 Misafir oturumu açılamadı: $e');
    return false;
  }
}

/// Hesap isteyen bir işlemden önce çağrılır. Üye ise true döner; misafirse
/// "hesap oluştur" penceresini açar ve false döner.
bool requireAccount(BuildContext context, {String? reason}) {
  if (!isGuest) return true;
  showAccountSheet(context: context, reason: reason);
  return false;
}

bool _sheetOpen = false;

/// "Hesap oluştur" penceresi. [context] verilmezse kök navigator kullanılır
/// (ör. sunucu GUEST_NOT_ALLOWED döndüğünde).
Future<void> showAccountSheet({BuildContext? context, String? reason}) async {
  final ctx = context ?? navigatorKey.currentContext;
  if (ctx == null || _sheetOpen) return;
  _sheetOpen = true;
  try {
    final goLogin = await showModalBottomSheet<bool>(
      context: ctx,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _AccountSheet(reason: reason),
    );
    if (goLogin == true) openLogin();
  } finally {
    _sheetOpen = false;
  }
}

/// Giriş / kayıt ekranını açar. Giriş başarılı olunca main.dart'taki auth
/// dinleyicisi yığını temizleyip ana ekrana döner.
void openLogin() {
  navigatorKey.currentState?.push(
    MaterialPageRoute(builder: (_) => const LoginScreen()),
  );
}

class _AccountSheet extends StatelessWidget {
  final String? reason;
  const _AccountSheet({this.reason});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.black12,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 22),
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: Color(0xFFEAF7F5),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.person_add_alt_1_rounded,
                  color: _teal, size: 30),
            ),
            const SizedBox(height: 16),
            const Text(
              'Bunun için hesap gerekiyor',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: Color(0xFF1C1C1C),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              reason ??
                  'Paylaşım yapmak, beğenmek, takip etmek ve gezdiğin yerleri '
                      'profilinde toplamak için ücretsiz hesap oluştur.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                height: 1.45,
                color: Color(0xFF7A7A7A),
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _teal,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text(
                  'Giriş yap / Hesap oluştur',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(
                'Şimdi değil',
                style: TextStyle(color: Color(0xFF9B9B9B), fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Misafirin Profil sekmesinde gördüğü davet ekranı.
class GuestProfileScreen extends StatelessWidget {
  const GuestProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F5F2),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: const BoxDecoration(
                    color: Color(0xFFEAF7F5),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.person_rounded,
                      color: _teal, size: 48),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Gezdiklerin burada toplanır',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: Color(0xFF1C1C1C),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Hesap oluştur; rotaların, ziyaret ettiğin yerler ve '
                  'paylaşımların profilinde kalsın.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.5,
                    color: Color(0xFF7A7A7A),
                  ),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _teal,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: openLogin,
                    child: const Text(
                      'Giriş yap / Hesap oluştur',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
