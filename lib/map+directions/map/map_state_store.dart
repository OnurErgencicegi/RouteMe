// 📁 lib/map+directions/map/map_state_store.dart
//
// Sayfa geçişlerinde (navigate back) haritanın anında marker göstermesi için
// global singleton store. MapScreen dispose olsa bile veriler burada kalır.
//
// ── STRATEJİ ─────────────────────────────────────────────────────────────
//
// _masterLocations : Şehir için hiç filtrelenmemiş, tüm type_id'leri içeren
//                    tam coord listesi. Kategori seçimi client-side filtreler.
//
// Bu sayede:
//   • Kategori çıkarma → network yok, sadece filtre
//   • Kategori ekleme  → sadece eksik type_id'ler fetch edilir, merge edilir
//   • Sayfa geçişi     → anında render, arka planda self-heal

class MapStateStore {
  // ── Singleton ──────────────────────────────────────────────────────────────
  static final MapStateStore _instance = MapStateStore._();
  factory MapStateStore() => _instance;
  MapStateStore._();

  // ── State ──────────────────────────────────────────────────────────────────
  int? loadedCityId;

  /// Şehir için tüm type_id'leri kapsayan master liste.
  /// Kategori filtresi burada DEĞİL, map.dart'ta uygulanır.
  final List<Map<String, dynamic>> _masterLocations = [];

  Set<int> visitedIds = {};
  Set<int> wishlistIds = {};

  /// Master store'da hangi type_id'ler var (O(1) lookup için)
  final Set<int> _loadedTypeIds = {};

  /// Son kullanıcı seçimi (diff hesabı için)
  Set<int> lastSelectedCategoryIds = {};

  bool get isReady => _masterLocations.isNotEmpty && loadedCityId != null;

  // ── Read ───────────────────────────────────────────────────────────────────

  List<Map<String, dynamic>> get masterLocations =>
      List.unmodifiable(_masterLocations);

  /// Seçili kategorilere göre filtreli liste döner.
  /// [selectedTypeIds] boşsa tüm master döner.
  List<Map<String, dynamic>> filteredLocations(Set<int> selectedTypeIds) {
    if (selectedTypeIds.isEmpty) return List.from(_masterLocations);
    return _masterLocations
        .where((l) => selectedTypeIds.contains(l['type_id'] as int? ?? 0))
        .toList();
  }

  /// Master store'da bulunmayan type_id'leri döner → bunlar fetch edilmeli.
  Set<int> missingTypeIds(Set<int> requested) =>
      requested.difference(_loadedTypeIds);

  bool hasTypeId(int typeId) => _loadedTypeIds.contains(typeId);

  // ── Write ──────────────────────────────────────────────────────────────────

  /// Yeni konumları master store'a ekler (duplicate ID kontrolü yapılır).
  void addLocations(List<Map<String, dynamic>> locations) {
    final existingIds = {for (final l in _masterLocations) _locId(l)};
    for (final loc in locations) {
      final id = _locId(loc);
      if (id != 0 && !existingIds.contains(id)) {
        _masterLocations.add(loc);
        existingIds.add(id);
      }
      final typeId = loc['type_id'];
      if (typeId is int && typeId != 0) _loadedTypeIds.add(typeId);
    }
  }

  /// Belirli type_id'lere ait konumları master'dan çıkarır (nadiren gerekir).
  void removeByTypeIds(Set<int> typeIds) {
    _masterLocations.removeWhere(
      (l) => typeIds.contains(l['type_id'] as int? ?? 0),
    );
    // Not: _loadedTypeIds'den çıkarmıyoruz — kullanıcı tekrar eklerse
    // server'dan fetch etmek istemeyiz. Ekleme kontrolü `missingTypeIds`
    // üzerinden yapılır ve master'da yoksa tekrar fetch edilir.
  }

  /// Şehir değişince tümünü temizle.
  void clearForCity(int newCityId) {
    loadedCityId = newCityId;
    _masterLocations.clear();
    _loadedTypeIds.clear();
    visitedIds = {};
    wishlistIds = {};
    lastSelectedCategoryIds = {};
  }

  /// Uygulama genelinde tümünü temizle (logout vb.).
  void clearAll() {
    loadedCityId = null;
    _masterLocations.clear();
    _loadedTypeIds.clear();
    visitedIds = {};
    wishlistIds = {};
    lastSelectedCategoryIds = {};
  }

  // ── Helper ─────────────────────────────────────────────────────────────────
  int _locId(Map<String, dynamic> l) {
    final v = l['id'];
    if (v is int) return v;
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }
}
