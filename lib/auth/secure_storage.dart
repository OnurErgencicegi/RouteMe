import 'package:flutter/foundation.dart'; // debugPrint için
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SecureLocalStorage extends LocalStorage {
  // 🔐 Secure Storage'ı platformlara özel güvenlik ayarlarıyla oluşturuyoruz
  // Android:
  // - encryptedSharedPreferences → root/backup riskini azaltır
  // iOS:
  // - first_unlock → cihaz kilidi açılmadan token okunamaz
  final _storage = const FlutterSecureStorage(
    // ❌ androidOptions: AndroidOptions(...)  // v9 ve öncesi
    // ✅ v10 FIX:
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
    ),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock,
    ),
  );

  // 🔑 Supabase'in session'ı sakladığı varsayılan key
  // Eğer Supabase versiyonunda hata alırsan:
  // static const String _key = 'SUPABASE_SESSION';
  static const String _key = supabasePersistSessionKey;

  SecureLocalStorage();

  @override
  Future<void> initialize() async {
    // 📌 Şu an için ekstra bir init işlemine gerek yok
    // (Supabase bunu otomatik kullanıyor)
  }

  @override
  Future<bool> hasAccessToken() async {
    // 🔍 Secure storage'da session var mı diye kontrol eder
    // containsKey async döndüğü için await şart
    return await _storage.containsKey(key: _key);
  }

  @override
  Future<String?> accessToken() async {
    // 🔓 Supabase session string'ini secure storage'dan okur
    return await _storage.read(key: _key);
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    // 💾 Supabase session'ı güvenli alana yazar
    debugPrint("🔐 Supabase session secure storage'a kaydedildi");
    await _storage.write(key: _key, value: persistSessionString);
  }

  @override
  Future<void> removePersistedSession() async {
    // 🧹 Logout sırasında Supabase session'ı siler
    debugPrint("🧹 Supabase session secure storage'dan silindi");
    await _storage.delete(key: _key);
  }

  // 🧨 OPSİYONEL AMA ÇOK FAYDALI
  // Debug, test veya "tam temizlik" gereken durumlarda kullanılır
  // (Normal logout'ta çağırman şart değil)
  Future<void> clearAll() async {
    debugPrint("🔥 Tüm secure storage temizlendi");
    await _storage.deleteAll();
  }
}
