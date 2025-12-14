import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SecureLocalStorage extends LocalStorage {
  // Storage nesnesini bir kere oluşturuyoruz
  final _storage = const FlutterSecureStorage();

  // Supabase'in varsayılan key'ini kullanıyoruz veya kendimiz belirliyoruz
  // Eğer 'supabasePersistSessionKey' hata verirse yerine 'SUPABASE_SESSION' yazabilirsin.
  static const String _key = supabasePersistSessionKey;

  SecureLocalStorage();

  @override
  Future<void> initialize() async {
    // Başlangıçta yapılması gereken özel bir işlem yok
  }

  @override
  Future<bool> hasAccessToken() async {
    // containsKey asenkron (Future) döner, await şarttır
    return await _storage.containsKey(key: _key);
  }

  @override
  Future<String?> accessToken() async {
    // read asenkron döner
    return await _storage.read(key: _key);
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    // write asenkron döner
    await _storage.write(key: _key, value: persistSessionString);
  }

  @override
  Future<void> removePersistedSession() async {
    // delete asenkron döner
    await _storage.delete(key: _key);
  }
}
