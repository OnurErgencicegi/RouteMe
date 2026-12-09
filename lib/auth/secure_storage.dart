import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SecureLocalStorage extends LocalStorage {
  final _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  static const String _sessionKey = supabasePersistSessionKey;

  // ── "Oturumu açık tut" tercihi için ayrı key ──────────────────────────────
  // Session key'inden bağımsız tutuyoruz — logout'ta session silinse bile
  // bu tercih bir sonraki girişe kadar korunur, login'de üzerine yazılır.
  static const String _keepKey = 'keep_logged_in';

  SecureLocalStorage();

  // ── Keep logged in tercihi ─────────────────────────────────────────────────

  Future<void> setKeepLoggedIn(bool value) async {
    await _storage.write(key: _keepKey, value: value.toString());
    debugPrint('🔒 keep_logged_in → $value');
  }

  /// Varsayılan AÇIK: oturum, kullanıcı giriş ekranında "Oturumu açık tut"u
  /// bilerek kapatmadıysa kalıcıdır. Aksi halde kayıt olan, Google ile giren
  /// ve misafir kullanıcılar her açılışta oturumunu kaybederdi.
  Future<bool> getKeepLoggedIn() async {
    try {
      final val = await _storage.read(key: _keepKey);
      return val != 'false';
    } catch (_) {
      return true;
    }
  }

  // ── LocalStorage override'ları ─────────────────────────────────────────────

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async {
    try {
      return await _storage.containsKey(key: _sessionKey);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> accessToken() async {
    try {
      return await _storage.read(key: _sessionKey);
    } catch (_) {
      return null;
    }
  }

  /// Supabase her token refresh'te bu metodu çağırır.
  /// keepLoggedIn = false ise yazmıyoruz — uygulama kapanıp açılınca
  /// storage boş olacağı için Supabase session'ı restore edemez → login ekranı.
  @override
  Future<void> persistSession(String persistSessionString) async {
    final keep = await getKeepLoggedIn();
    if (!keep) {
      debugPrint('🔒 persistSession: keep_logged_in=false — yazılmadı');
      return;
    }
    debugPrint('🔐 persistSession: session secure storage\'a yazıldı');
    await _storage.write(key: _sessionKey, value: persistSessionString);
  }

  @override
  Future<void> removePersistedSession() async {
    debugPrint('🧹 removePersistedSession: session silindi');
    await _storage.delete(key: _sessionKey);
    // _keepKey'i burada SİLMİYORUZ —  bir sonraki login'de üzerine yazılır.
    // Silseydik her logout sonrası kullanıcı checkbox'ı tekrar göremezdi.
  }

  Future<void> clearAll() async {
    debugPrint('🔥 clearAll: tüm secure storage temizlendi');
    await _storage.deleteAll();
  }
}
