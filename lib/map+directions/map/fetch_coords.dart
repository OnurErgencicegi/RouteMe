// 📁 lib/map+directions/map/fetch_coords.dart
//
// AKIŞ:
//   1. Asset/Hive → anında render (plain isimler)
//   2. Paralel: user coords (type_71) + visited IDs → 2. render
//   3. display_names → claimed coord'lar için viewer'a özel isimler → 3. render
//   4. Arka plan: count check → mismatch ise Hive güncelle

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_map/flutter_map.dart' show Marker;
import 'package:http/http.dart' as http;
import 'package:hive_flutter/hive_flutter.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/map/category/types.dart';
import 'package:routeappyeni/map+directions/map/embedded_coords.dart';

final apiProvider = ApiProvider();
final baseUrl = apiProvider.baseUrl;

// ─────────────────────────────────────────────
// Hive'dan okunan Map'lerde int alanları num
// olarak gelebilir — güvenli cast yardımcısı
// ─────────────────────────────────────────────

int? _toInt(dynamic v) => v == null ? null : (v as num).toInt();
int _toIntOr0(dynamic v) => _toInt(v) ?? 0;

// ─────────────────────────────────────────────
// Callback tipleri
// ─────────────────────────────────────────────

typedef CreateMarkersCallback = List<Marker> Function(
  List<Map<String, dynamic>> locations,
  Set<int> visitedIds,
);

typedef OnMarkersFetchedCallback = void Function(
  List<Marker> markers,
  List<Map<String, dynamic>> locations,
  Set<int> visitedIds,
);

// ─────────────────────────────────────────────
// HIVE CACHE
// ─────────────────────────────────────────────

const _boxName = 'coords_cache';

String _buildCategoryKey(List<int> categoryIds) {
  final sorted = List<int>.from(categoryIds)..sort();
  return sorted.join(',');
}

Future<List<Map<String, dynamic>>?> _loadFromHive(int cityId) async {
  try {
    final box = await Hive.openBox(_boxName);
    final rawList = box.get('city_$cityId');
    if (rawList == null) return null;
    return (rawList as List)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  } catch (e) {
    debugPrint('❌ Hive okuma: $e');
    return null;
  }
}

Future<void> _saveToHive(
  int cityId,
  List<Map<String, dynamic>> coords,
  String categoryKey,
) async {
  try {
    // ✅ Hive'a yazmadan önce type_id güvenli cast
    final toSave = coords.where((c) => _toIntOr0(c['type_id']) != 71).toList();
    final box = await Hive.openBox(_boxName);
    await box.put('city_$cityId', toSave);
    await box.put('city_${cityId}_catkey', categoryKey);
  } catch (e) {
    debugPrint('❌ Hive yazma: $e');
  }
}

Future<void> clearCoordsCache(int cityId) async {
  try {
    final box = await Hive.openBox(_boxName);
    await box.delete('city_$cityId');
    await box.delete('city_${cityId}_catkey');
  } catch (e) {
    debugPrint('❌ clearCoordsCache: $e');
  }
}

Future<void> clearAllCoordsCache() async {
  try {
    final box = await Hive.openBox(_boxName);
    await box.clear();
  } catch (e) {
    debugPrint('❌ clearAllCoordsCache: $e');
  }
}

// ─────────────────────────────────────────────
// KATEGORİ HELPERı
// ─────────────────────────────────────────────

Future<List<int>> getSelectedCategoryIds() async {
  const storage = FlutterSecureStorage();
  final List<int> selectedIds = [];
  for (final category in categories) {
    final value = await storage.read(key: 'category_${category.id}');
    final isSelected = value == null ? true : value == 'true';
    if (isSelected) selectedIds.add(category.id);
  }
  return selectedIds;
}

// ─────────────────────────────────────────────
// VISITED IDs
// ─────────────────────────────────────────────

Future<Set<int>> fetchVisitedIds({
  required int cityId,
  required Future<String> Function() getToken,
}) async {
  try {
    final token = await getToken();
    final uri = Uri.parse('$baseUrl/fetch_coords/statuses?city_id=$cityId');
    final response = await http.get(uri, headers: {
      'Authorization': 'Bearer $token'
    }).timeout(const Duration(seconds: 15));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return List<int>.from(data['visited'] ?? []).toSet();
    }
    return {};
  } catch (e) {
    debugPrint('❌ fetchVisitedIds: $e');
    return {};
  }
}

Future<Set<int>> _safeVisitedIds({
  required int cityId,
  required Future<String> Function() getToken,
}) async {
  try {
    return await fetchVisitedIds(cityId: cityId, getToken: getToken);
  } catch (e) {
    debugPrint('⚠️ visitedIds alınamadı: $e');
    return {};
  }
}

// ─────────────────────────────────────────────
// imageUrl LAZY FETCH
// ─────────────────────────────────────────────

Future<Map<String, dynamic>?> fetchCoordImageUrl({
  required int coordId,
  required Future<String> Function() getToken,
}) async {
  try {
    final token = await getToken();
    final uri = Uri.parse('$baseUrl/fetch_coords/image?coord_id=$coordId');
    final response = await http.get(uri, headers: {
      'Authorization': 'Bearer $token'
    }).timeout(const Duration(seconds: 10));

    if (response.statusCode == 200) {
      return Map<String, dynamic>.from(jsonDecode(response.body));
    }
    return null;
  } catch (e) {
    debugPrint('❌ fetchCoordImageUrl: $e');
    return null;
  }
}

// ─────────────────────────────────────────────
// JSON PARSE (isolate)
// ─────────────────────────────────────────────

List<Map<String, dynamic>> _parseCoords(String body) {
  final data = jsonDecode(body);
  if (!data.containsKey('coordinates')) return [];
  return List<Map<String, dynamic>>.from(data['coordinates']);
}

// ─────────────────────────────────────────────
// USER COORD'LARI (type_id=71)
// ─────────────────────────────────────────────

Future<List<Map<String, dynamic>>> _fetchUserCoords({
  required int cityId,
  required Future<String> Function() getToken,
}) async {
  try {
    final token = await getToken();
    final uri = Uri.parse(
      '$baseUrl/fetch_coords?city_id=$cityId&category_ids=71&limit=2000',
    );
    final response = await http.get(uri, headers: {
      'Authorization': 'Bearer $token'
    }).timeout(const Duration(seconds: 20));

    if (response.statusCode == 200) {
      return await compute(_parseCoords, response.body);
    }
    return [];
  } catch (e) {
    debugPrint('❌ _fetchUserCoords: $e');
    return [];
  }
}

// ─────────────────────────────────────────────
// DISPLAY NAMES — claimed coord'lar için viewer'a özel isim haritası
// ─────────────────────────────────────────────

/// Backend'den viewer'a özel coord isim haritasını çeker.
/// Dönüş: coord_id → display_name
///   null   → bu coord'u listeden kaldır
///   "📍"   → görünür ama isimsiz
///   string → caption override
///   (listede yok) → gerçek coord adını kullan
Future<Map<int, String?>> fetchDisplayNames({
  required int cityId,
  required Future<String> Function() getToken,
}) async {
  try {
    final token = await getToken();
    final uri = Uri.parse(
      '$baseUrl/fetch_coords/display_names?city_id=$cityId',
    );
    final response = await http.get(uri, headers: {
      'Authorization': 'Bearer $token'
    }).timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) return {};

    final raw =
        jsonDecode(response.body)['display_names'] as Map<String, dynamic>? ??
            {};
    return raw.map((k, v) => MapEntry(int.parse(k), v as String?));
  } catch (e) {
    debugPrint('⚠️ fetchDisplayNames: $e');
    return {};
  }
}

/// display_names haritasını coord listesine uygular.
/// null olan coord'lar listeden çıkar, string olanların name'i override edilir.
List<Map<String, dynamic>> applyDisplayNames(
  List<Map<String, dynamic>> coords,
  Map<int, String?> displayNames,
) {
  if (displayNames.isEmpty) return coords;

  final result = <Map<String, dynamic>>[];
  for (final coord in coords) {
    // ✅ Hive'dan gelen coord'larda id, num olarak okunabilir
    final coordId = _toInt(coord['id']);

    if (coordId == null || !displayNames.containsKey(coordId)) {
      result.add(coord);
      continue;
    }

    final override = displayNames[coordId];
    if (override == null) continue; // haritadan kaldır

    result.add({...coord, 'name': override}); // isim override
  }
  return result;
}

// ─────────────────────────────────────────────
// NETWORK FETCH (sayfa sayfa — fallback + güncelleme)
// ─────────────────────────────────────────────

Future<List<Map<String, dynamic>>> _fetchAllPages({
  required String token,
  required int cityId,
  required String categoryParam,
  int limit = 2000,
}) async {
  final all = <Map<String, dynamic>>[];
  int offset = 0;

  while (true) {
    try {
      final uri = Uri.parse(
        '$baseUrl/fetch_coords?city_id=$cityId'
        '&offset=$offset&limit=$limit&category_ids=$categoryParam',
      );
      final resp = await http.get(uri, headers: {
        'Authorization': 'Bearer $token'
      }).timeout(const Duration(seconds: 60));

      if (resp.statusCode != 200) break;
      final batch = await compute(_parseCoords, resp.body);
      if (batch.isEmpty) break;

      all.addAll(batch);
      if (batch.length < limit) break;
      offset += limit;
    } catch (e) {
      debugPrint('⚠️ _fetchAllPages offset=$offset: $e');
      break;
    }
  }
  return all;
}

// ─────────────────────────────────────────────
// ARKA PLAN COUNT CHECK
// ─────────────────────────────────────────────

Future<bool> _backgroundVersionCheck({
  required int cityId,
  required Future<String> Function() getToken,
}) async {
  try {
    final token = await getToken();

    final uri = Uri.parse('$baseUrl/fetch_coords/version?city_id=$cityId');
    final resp = await http.get(uri, headers: {
      'Authorization': 'Bearer $token'
    }).timeout(const Duration(seconds: 10));

    if (resp.statusCode != 200) return false;
    final serverCount = (jsonDecode(resp.body)['count'] as num?)?.toInt() ?? 0;
    if (serverCount <= 0) return false;

    final hiveCoords = await _loadFromHive(cityId);
    final localCount = (hiveCoords != null && hiveCoords.isNotEmpty)
        ? hiveCoords.length
        : (await EmbeddedCoords.load(cityId)).length;

    if (serverCount == localCount) {
      debugPrint('✅ Count eşleşiyor: city=$cityId ($serverCount)');
      return false;
    }

    debugPrint('🔄 Count mismatch: city=$cityId '
        'local=$localCount, server=$serverCount → güncelleniyor');

    // Seçili kategoriler değil, hepsi indirilir: süzme çizim sırasında yapılır
    // ve ana sayfa da aynı kaydı okur.
    final selected = categories.map((c) => c.id).toList();

    final allCoords = await _fetchAllPages(
      token: token,
      cityId: cityId,
      categoryParam: selected.join(','),
    );

    if (allCoords.isNotEmpty) {
      await _saveToHive(cityId, allCoords, _buildCategoryKey(selected));
      EmbeddedCoords.evict(cityId);
      debugPrint('✅ Hive güncellendi: city=$cityId, ${allCoords.length} coord');
      return true;
    }
  } catch (e) {
    debugPrint('⚠️ backgroundVersionCheck: $e');
  }
  return false;
}

// ─────────────────────────────────────────────
// ORTAK KAYNAK — harita dışındaki ekranlar için
// ─────────────────────────────────────────────

/// Şehrin resmî mekânları: sunucudan indirilmiş güncel kopya varsa o, yoksa
/// uygulamayla gelen dosya. Ağ gerektirmez.
Future<List<Map<String, dynamic>>> loadCityCoords(int cityId) async {
  final hive = await _loadFromHive(cityId);
  if (hive != null && hive.isNotEmpty) return hive;
  return EmbeddedCoords.load(cityId);
}

final Map<int, DateTime> _lastSync = {};

/// Sunucudaki mekân sayısı yereldekinden farklıysa şehrin verisini indirir.
/// Veri değiştiyse true döner. Aynı şehir 10 dakikada bir kez denetlenir.
Future<bool> syncCityCoords(int cityId) async {
  final last = _lastSync[cityId];
  if (last != null &&
      DateTime.now().difference(last) < const Duration(minutes: 10)) {
    return false;
  }
  _lastSync[cityId] = DateTime.now();
  return _backgroundVersionCheck(
      cityId: cityId, getToken: apiProvider.getToken);
}

// ─────────────────────────────────────────────
// ANA FETCH — EMBEDDED-FIRST
// ─────────────────────────────────────────────

Future<void> fetchCoords({
  required dynamic mapController,
  required bool isPinsLoaded,
  required Map<int, List<Map<String, dynamic>>> cityCoordsCache,
  required Future<String> Function() getToken,
  required CreateMarkersCallback createMarkers,
  required OnMarkersFetchedCallback onMarkersFetched,
  required void Function() markPinsLoaded,
  int limit = 2000,
}) async {
  final int cityId = globalCityId ?? 34;
  debugPrint('🟢 fetchCoords (cityId: $cityId)');

  if (isPinsLoaded) return;

  try {
    // ── 1. In-memory cache (aynı oturumda tekrar açılış) ────────────────────
    if (cachedCityIds.contains(cityId) &&
        cityCoordsCache.containsKey(cityId) &&
        cityCoordsCache[cityId]!.isNotEmpty) {
      debugPrint('📦 In-memory cache\'den yükleniyor');

      // type_id=71'leri cached'den temizle → taze fetch + display_names ile yenile
      final officialOnly = cityCoordsCache[cityId]!
          .where((c) => _toIntOr0(c['type_id']) != 71)
          .toList();

      final results = await Future.wait([
        _fetchUserCoords(cityId: cityId, getToken: getToken),
        _safeVisitedIds(cityId: cityId, getToken: getToken),
        fetchDisplayNames(cityId: cityId, getToken: getToken),
      ]);

      final userCoords = results[0] as List<Map<String, dynamic>>;
      final visitedIds = results[1] as Set<int>;
      final displayNames = results[2] as Map<int, String?>;

      final merged = [...officialOnly, ...userCoords];
      final mergedWithNames = applyDisplayNames(merged, displayNames);
      cityCoordsCache[cityId] = mergedWithNames;

      onMarkersFetched(createMarkers(mergedWithNames, visitedIds),
          mergedWithNames, visitedIds);
      return;
    }

    // ── 2. EMBEDDED ASSET + HIVE ─────────────────────────────────────────────
    List<Map<String, dynamic>> officialCoords = [];
    String source = '';

    final hiveCoords = await _loadFromHive(cityId);
    if (hiveCoords != null && hiveCoords.isNotEmpty) {
      officialCoords = hiveCoords;
      source = 'Hive';
    } else {
      officialCoords = await EmbeddedCoords.load(cityId);
      source = 'Asset';
    }

    if (officialCoords.isNotEmpty) {
      debugPrint('⚡ $source: ${officialCoords.length} coord → anında render');

      // ✅ Kategori filtresi — Hive'dan gelen type_id num olabilir
      final selectedCategoryIds = await getSelectedCategoryIds();
      final selectedSet = selectedCategoryIds.toSet();
      final filtered = selectedCategoryIds.isEmpty
          ? officialCoords
          : officialCoords
              .where((c) => selectedSet.contains(_toIntOr0(c['type_id'])))
              .toList();

      // ─── 1. RENDER: pin'ler anında çıkar (~50-80ms) ──────────────────────
      onMarkersFetched(
        createMarkers(filtered, const {}),
        filtered,
        const {},
      );

      // ─── Paralel: user coords + visited IDs + display names ──────────────
      final results = await Future.wait([
        _fetchUserCoords(cityId: cityId, getToken: getToken),
        _safeVisitedIds(cityId: cityId, getToken: getToken),
        fetchDisplayNames(cityId: cityId, getToken: getToken),
      ]);

      final userCoords = results[0] as List<Map<String, dynamic>>;
      final visitedIds = results[1] as Set<int>;
      final displayNames = results[2] as Map<int, String?>;

      // ─── 2. RENDER: display names + visited + user coords ────────────────
      final merged = [...filtered, ...userCoords];
      final mergedWithNames = applyDisplayNames(merged, displayNames);

      cityCoordsCache[cityId] = mergedWithNames;
      cachedCityIds.add(cityId);

      onMarkersFetched(
        createMarkers(mergedWithNames, visitedIds),
        mergedWithNames,
        visitedIds,
      );

      // ─── Arka plan: count check ──────────────────────────────────────────
      _backgroundVersionCheck(cityId: cityId, getToken: getToken);

      return;
    }

    // ── 3. FALLBACK: asset yok → sunucudan çek ───────────────────────────────
    debugPrint('⚠️ Embedded veri yok: city=$cityId → network fetch');
    await _fallbackNetworkFetch(
      cityId: cityId,
      cityCoordsCache: cityCoordsCache,
      getToken: getToken,
      createMarkers: createMarkers,
      onMarkersFetched: onMarkersFetched,
      limit: limit,
    );
  } catch (e, stack) {
    debugPrint('❌ fetchCoords kritik hata: $e\n$stack');
    onMarkersFetched(const [], const [], const {});
  } finally {
    markPinsLoaded();
  }
}

// ─────────────────────────────────────────────
// FALLBACK NETWORK (asset yoksa)
// ─────────────────────────────────────────────

Future<void> _fallbackNetworkFetch({
  required int cityId,
  required Map<int, List<Map<String, dynamic>>> cityCoordsCache,
  required Future<String> Function() getToken,
  required CreateMarkersCallback createMarkers,
  required OnMarkersFetchedCallback onMarkersFetched,
  int limit = 2000,
}) async {
  final selectedCategoryIds = await getSelectedCategoryIds();
  if (selectedCategoryIds.isEmpty) return;

  final categoryParam = selectedCategoryIds.join(',');
  final token = await getToken();

  final results = await Future.wait([
    _safeVisitedIds(cityId: cityId, getToken: getToken),
    _fetchUserCoords(cityId: cityId, getToken: getToken),
    fetchDisplayNames(cityId: cityId, getToken: getToken),
    _fetchAllPages(
      token: token,
      cityId: cityId,
      categoryParam: categoryParam,
      limit: limit,
    ),
  ]);

  final visitedIds = results[0] as Set<int>;
  final userCoords = results[1] as List<Map<String, dynamic>>;
  final displayNames = results[2] as Map<int, String?>;
  final officialCoords = results[3] as List<Map<String, dynamic>>;

  final locations = [...officialCoords, ...userCoords];

  if (locations.isNotEmpty) {
    final locationsWithNames = applyDisplayNames(locations, displayNames);
    cityCoordsCache[cityId] = locationsWithNames;
    cachedCityIds.add(cityId);
    await _saveToHive(
        cityId, officialCoords, _buildCategoryKey(selectedCategoryIds));
    onMarkersFetched(
      createMarkers(locationsWithNames, visitedIds),
      locationsWithNames,
      visitedIds,
    );
  } else {
    onMarkersFetched(const [], const [], const {});
  }
}

// ─────────────────────────────────────────────
// INCREMENTAL FETCH — kategori değişimi
// ─────────────────────────────────────────────

Future<List<Map<String, dynamic>>> fetchCoordsByTypeIds({
  required int cityId,
  required Set<int> typeIds,
  required Future<String> Function() getToken,
}) async {
  if (typeIds.isEmpty) return [];

  final hiveCoords = await _loadFromHive(cityId);
  final allLocal = (hiveCoords != null && hiveCoords.isNotEmpty)
      ? hiveCoords
      : await EmbeddedCoords.load(cityId);

  if (allLocal.isNotEmpty) {
    // ✅ Hive'dan gelen type_id num olabilir
    final filtered = allLocal
        .where((c) => typeIds.contains(_toIntOr0(c['type_id'])))
        .toList();

    if (filtered.isNotEmpty) {
      debugPrint('📦 Local category filter: ${filtered.length} coord');
      return filtered;
    }
  }

  debugPrint('📡 Network category fetch: types=$typeIds');
  final token = await getToken();
  return _fetchAllPages(
    token: token,
    cityId: cityId,
    categoryParam: typeIds.join(','),
  );
}

// ─────────────────────────────────────────────
// PEOPLE MODU
// ─────────────────────────────────────────────

Future<void> fetchPeopleCoords({
  required dynamic mapController,
  required Map<int, List<Map<String, dynamic>>> cityCoordsCache,
  required Future<String> Function() getToken,
  required CreateMarkersCallback createMarkers,
  required OnMarkersFetchedCallback onMarkersFetched,
  required void Function() markPinsLoaded,
}) async {
  final int cityId = globalCityId ?? 34;
  debugPrint('👥 fetchPeopleCoords (cityId: $cityId)');

  try {
    final token = await getToken();
    final uri = Uri.parse('$baseUrl/fetch_coords/people?city_id=$cityId');
    final response = await http.get(uri, headers: {
      'Authorization': 'Bearer $token'
    }).timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      final locations = await compute(_parseCoords, response.body);
      final visitedIds =
          await _safeVisitedIds(cityId: cityId, getToken: getToken);

      if (locations.isNotEmpty) {
        onMarkersFetched(
          createMarkers(locations, visitedIds),
          locations,
          visitedIds,
        );
      } else {
        onMarkersFetched(const [], const [], const {});
      }
    } else {
      onMarkersFetched(const [], const [], const {});
    }
  } catch (e, stack) {
    debugPrint('❌ fetchPeopleCoords: $e\n$stack');
    onMarkersFetched(const [], const [], const {});
  } finally {
    markPinsLoaded();
  }
}
