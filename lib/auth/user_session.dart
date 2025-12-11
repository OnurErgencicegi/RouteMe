class UserSession {
  // --- 1. Singleton Yapısı (Tekil Örnek) ---
  // Bu kod bloğu, uygulamanın neresinden çağırırsan çağır
  // hep aynı "UserSession" kutusuna ulaşmanı sağlar.
  static final UserSession _instance = UserSession._internal();

  factory UserSession() {
    return _instance;
  }

  UserSession._internal();

  // --- 2. Saklanacak Veriler ---
  String? userId;    // Kullanıcının ID'si
  String? nickName;  // Kullanıcının Görünen Adı
  String? pfpUrl;    // Profil Fotoğrafı Linki

  // --- 3. Veriyi Kaydetme Fonksiyonu ---
  // Giriş yapıldığında veya profil güncellendiğinde bunu çağırıyoruz.
  void saveSession({String? id, String? nick, String? pfp}) {
    if (id != null) userId = id;
    if (nick != null) nickName = nick;
    if (pfp != null) pfpUrl = pfp;
  }

  // --- 4. Veriyi Temizleme Fonksiyonu ---
  // Çıkış (Logout) yapıldığında bunu çağırmalıyız ki
  // sonraki giren kişi eski kullanıcının ismini görmesin.
  void clearSession() {
    userId = null;
    nickName = null;
    pfpUrl = null;
  }
}