import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:routeappyeni/auth/user_session.dart';
import 'login.dart';

Future<void> globalLogout(BuildContext context) async {
  try {
    UserSession().clearSession();
    await Supabase.instance.client.auth.signOut();

    if (context.mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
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
