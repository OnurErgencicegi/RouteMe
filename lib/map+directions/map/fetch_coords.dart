// 📁 lib/map+directions/map/fetch_coords.dart
//
// REFACTOR: Embedded-first + dynamic-only fetch
//
// ESKİ AKIŞ:
//   Hive cache → yoksa 14K coord API'den çek (6-87s) → render
//
// YENİ AKIŞ:
//   1. Asset'ten şehir coord'larını oku (~50ms, isolate) → ANINDA render
//   2. Paralel: user coords (type_71) + visited IDs fetch → merge & re-render
//   3. Arka plan: count check → mismatch ise Hive'a güncelle
//
// Sunucu yükü: ~%95 azalır (14K coord transferi yok)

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
// HIVE CACHE (güncelleme geldiğinde yazılır)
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
    final toSave =
        coords.where((c) => (c['type_id'] as int? ?? 0) != 71).toList();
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
// USER COORD'LARI (type_id=71 — sunucudan)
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
// Backend: GET /fetch_coords/version?city_id=X
// Dönüş:  {"city_id": 34, "count": 14312}
//
// Lokal count (Hive veya Asset) != sunucu count
//   → arka planda full fetch → Hive'a yaz
//   → bir sonraki açılışta Hive'dan yüklenir
// ─────────────────────────────────────────────

Future<void> _backgroundVersionCheck({
  required int cityId,
  required Future<String> Function() getToken,
}) async {
  try {
    final token = await getToken();

    final uri = Uri.parse('$baseUrl/fetch_coords/version?city_id=$cityId');
    final resp = await http.get(uri, headers: {
      'Authorization': 'Bearer $token'
    }).timeout(const Duration(seconds: 10));

    if (resp.statusCode != 200) return;
    final serverCount = (jsonDecode(resp.body)['count'] as num?)?.toInt() ?? 0;

    if (serverCount <= 0) return;

    // Lokal count: önce Hive, sonra Asset
    final hiveCoords = await _loadFromHive(cityId);
    final localCount = (hiveCoords != null && hiveCoords.isNotEmpty)
        ? hiveCoords.length
        : (await EmbeddedCoords.load(cityId)).length;

    if (serverCount == localCount) {
      debugPrint('✅ Count eşleşiyor: city=$cityId ($serverCount)');
      return;
    }

    debugPrint('🔄 Count mismatch: city=$cityId '
        'local=$localCount, server=$serverCount → güncelleniyor');

    final selected = await getSelectedCategoryIds();
    if (selected.isEmpty) return;

    final allCoords = await _fetchAllPages(
      token: token,
      cityId: cityId,
      categoryParam: selected.join(','),
    );

    if (allCoords.isNotEmpty) {
      await _saveToHive(cityId, allCoords, _buildCategoryKey(selected));
      EmbeddedCoords.evict(cityId);
      debugPrint('✅ Hive güncellendi: city=$cityId, ${allCoords.length} coord');
    }
  } catch (e) {
    debugPrint('⚠️ backgroundVersionCheck: $e');
  }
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
    // ── 1. In-memory cache (aynı oturumda tekrar açılış) ────
    if (cachedCityIds.contains(cityId) &&
        cityCoordsCache.containsKey(cityId) &&
        cityCoordsCache[cityId]!.isNotEmpty) {
      debugPrint('📦 In-memory cache\'den yükleniyor');
      final userCoords =
          await _fetchUserCoords(cityId: cityId, getToken: getToken);
      final visitedIds =
          await _safeVisitedIds(cityId: cityId, getToken: getToken);
      final cached = cityCoordsCache[cityId]!;
      final merged = [...cached, ...userCoords];
      cityCoordsCache[cityId] = merged;
      onMarkersFetched(createMarkers(merged, visitedIds), merged, visitedIds);
      return;
    }

    // ── 2. EMBEDDED ASSET + HIVE ────────────────────────────
    List<Map<String, dynamic>> officialCoords = [];
    String source = '';

    // Önce Hive'a bak (arka plan güncelleme yazmış olabilir)
    final hiveCoords = await _loadFromHive(cityId);
    if (hiveCoords != null && hiveCoords.isNotEmpty) {
      officialCoords = hiveCoords;
      source = 'Hive';
    }
    // Sonra asset'e bak
    else {
      officialCoords = await EmbeddedCoords.load(cityId);
      source = 'Asset';
    }

    if (officialCoords.isNotEmpty) {
      debugPrint('⚡ $source: ${officialCoords.length} coord → anında render');

      // Kategori filtresi
      final selectedCategoryIds = await getSelectedCategoryIds();
      final selectedSet = selectedCategoryIds.toSet();
      final filtered = selectedCategoryIds.isEmpty
          ? officialCoords
          : officialCoords
              .where((c) => selectedSet.contains(c['type_id'] as int? ?? 0))
              .toList();

      // ─── İLK RENDER — pin'ler anında çıkar (~50-80ms) ────
      onMarkersFetched(
        createMarkers(filtered, const {}),
        filtered,
        const {},
      );

      // ─── Paralel: user coords + visited IDs ──────────────
      final results = await Future.wait([
        _fetchUserCoords(cityId: cityId, getToken: getToken),
        _safeVisitedIds(cityId: cityId, getToken: getToken),
      ]);

      final userCoords = results[0] as List<Map<String, dynamic>>;
      final visitedIds = results[1] as Set<int>;

      // ─── İKİNCİ RENDER — visited + user coords eklenir ───
      final merged = [...filtered, ...userCoords];
      cityCoordsCache[cityId] = merged;
      cachedCityIds.add(cityId);

      onMarkersFetched(
        createMarkers(merged, visitedIds),
        merged,
        visitedIds,
      );

      // ─── Arka plan: count check ──────────────────────────
      _backgroundVersionCheck(cityId: cityId, getToken: getToken);

      return;
    }

    // ── 3. FALLBACK: asset yok → sunucudan çek ─────────────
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

  final visitedIds = await _safeVisitedIds(cityId: cityId, getToken: getToken);
  final userCoords = await _fetchUserCoords(cityId: cityId, getToken: getToken);

  final officialCoords = await _fetchAllPages(
    token: token,
    cityId: cityId,
    categoryParam: categoryParam,
    limit: limit,
  );

  final locations = [...officialCoords, ...userCoords];

  if (locations.isNotEmpty) {
    cityCoordsCache[cityId] = locations;
    cachedCityIds.add(cityId);
    await _saveToHive(
        cityId, officialCoords, _buildCategoryKey(selectedCategoryIds));
    onMarkersFetched(
      createMarkers(locations, visitedIds),
      locations,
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

  // Önce Hive/Asset'ten bak
  final hiveCoords = await _loadFromHive(cityId);
  final allLocal = (hiveCoords != null && hiveCoords.isNotEmpty)
      ? hiveCoords
      : await EmbeddedCoords.load(cityId);

  if (allLocal.isNotEmpty) {
    final filtered = allLocal
        .where((c) => typeIds.contains(c['type_id'] as int? ?? 0))
        .toList();

    if (filtered.isNotEmpty) {
      debugPrint('📦 Local category filter: ${filtered.length} coord');
      return filtered;
    }
  }

  // Lokalde yoksa sunucudan çek
  debugPrint('📡 Network category fetch: types=$typeIds');
  final token = await getToken();
  return _fetchAllPages(
    token: token,
    cityId: cityId,
    categoryParam: typeIds.join(','),
  );
}

// ─────────────────────────────────────────────
// PEOPLE MODU (sunucudan — değişmedi)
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
