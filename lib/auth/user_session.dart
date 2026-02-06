class UserSession {
  // --- 1. Singleton Yapısı (Tekil Örnek) ---
  static final UserSession _instance = UserSession._internal();

  factory UserSession() => _instance;

  UserSession._internal();

  // --- 2. Saklanacak Veriler ---
  String? nickName; // Kullanıcının Görünen Adı
  String? pfpUrl;   // Profil Fotoğrafı Linki
  String? userId;   // (Opsiyonel) User ID

  // --- 3. Veriyi Kaydetme ---
  void saveSession({String? id, String? nick, String? pfp}) {
    if (id != null) userId = id;
    if (nick != null) nickName = nick;
    if (pfp != null) pfpUrl = pfp;
  }

  // --- 4. Session var mı? ---
  bool get isLoggedIn {
    return nickName != null || userId != null;
  }

  // --- 5. Veriyi Temizleme ---
  void clearSession() {
    nickName = null;
    pfpUrl = null;
    userId = null;
  }
}
