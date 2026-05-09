import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:routeappyeni/auth/user_session.dart';

Future<void> globalLogout(BuildContext context) async {
  try {
    // 1️⃣ Önce local state'i temizle
    // signOut'tan ÖNCE — auth listener tetiklenmeden
    UserSession().clearSession();

    // 2️⃣ Sonra Supabase oturumunu kapat
    // Bu satırdan sonra auth listener devralır, navigation onun işi
    await Supabase.instance.client.auth.signOut();
  } catch (e) {
    debugPrint("Çıkış hatası: $e");

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Çıkış yapılırken hata oluştu: $e")),
      );
    }
  }
}
