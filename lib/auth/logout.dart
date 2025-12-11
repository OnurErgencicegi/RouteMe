import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'login.dart';
import 'package:routeappyeni/auth/user_session.dart'; // UserSession dosya yolunu buraya ekle

Future<void> globalLogout(BuildContext context) async {
  try {
    // 1. Supabase oturumunu kapat (Server tarafı ve Secure Storage temizlenir)
    await Supabase.instance.client.auth.signOut();

    // 2. BİZİM GLOBAL KUTUYU TEMİZLE (Bunu ekledik)
    // Böylece yeni giren kişi eski verileri görmez.
    UserSession().clearSession();

    // 3. Giriş ekranına yönlendir ve geri gelmeyi engelle
    if (context.mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const LoginScreen()),
        (route) => false,
      );
    }
  } catch (e) {
    debugPrint("Çıkış hatası: $e");
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Çıkış yapılırken hata oluştu: $e")),
      );
    }
  }
}
