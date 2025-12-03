import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'login.dart';

Future<void> globalLogout(BuildContext context) async {
  try {
    // Supabase oturumunu kapat
    await Supabase.instance.client.auth.signOut();

    // Local tokenları temizle

    // Giriş ekranına yönlendir
    if (context.mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const LoginScreen()),
        (route) => false,
      );
    }
  } catch (e) {
    debugPrint("Çıkış hatası: $e");
    // Gerekirse kullanıcıya hata mesajı göster
  }
}
