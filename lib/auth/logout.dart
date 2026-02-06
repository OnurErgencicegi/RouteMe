import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:routeappyeni/auth/user_session.dart';

Future<void> globalLogout(BuildContext context) async {
  try {
    // 1️⃣ Supabase oturumunu kapat
    // Bu işlem:
    // - Secure Storage'ı temizler
    // - authStateChange(signedOut) tetikler
    await Supabase.instance.client.auth.signOut();

    // 2️⃣ Bizim global kutuyu temizle
    // (Profil, nick, pfp vs.)
    UserSession().clearSession();

    // ❌ 3️⃣ MANUEL NAVIGATION KALDIRILDI
    // ------------------------------------------------
    // main.dart içindeki auth listener:
    // signedOut → LoginScreen
    //
    // Navigator.pushAndRemoveUntil(...) ARTIK YOK
    // ------------------------------------------------
  } catch (e) {
    debugPrint("Çıkış hatası: $e");

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Çıkış yapılırken hata oluştu: $e"),
        ),
      );
    }
  }
}
