// 📁 lib/map+directions/map/fetch_coords.dart
//
// DEĞİŞİKLİK: visitedFuture Future.wait'ten çıkarıldı.
//   Coord'lar önce yüklenir, visitedIds ayrı await ile çekilir.
//   Timeout olsa bile marker'lar her zaman gösterilir.
//
// fetchCoordsByTypeIds() eklendi.
//   Belirli type_id'leri olan coord'ları fetch eder.
//   map.dart _onCategorySelectionChanged tarafından incremental
//   category ekleme için kullanılır — tam refetch yapmaz.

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
// HIVE CACHE
// ─────────────────────────────────────────────

const _boxName = 'coords_cache';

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

Future<void> _saveToHive(int cityId, List<Map<String, dynamic>> coords) async {
  try {
    final toSave =
        coords.where((c) => (c['type_id'] as int? ?? 0) != 71).toList();
    final box = await Hive.openBox(_boxName);
    await box.put('city_$cityId', toSave);
    debugPrint('💾 Hive yazıldı: city=$cityId, ${toSave.length} coord');
  } catch (e) {
    debugPrint('❌ Hive yazma: $e');
  }
}

Future<void> clearCoordsCache(int cityId) async {
  final box = await Hive.openBox(_boxName);
  await box.delete('city_$cityId');
  debugPrint('🗑️ Hive temizlendi: city=$cityId');
}

Future<void> clearAllCoordsCache() async {
  final box = await Hive.openBox(_boxName);
  await box.clear();
  debugPrint('🗑️ Tüm Hive cache temizlendi');
}

// ─────────────────────────────────────────────
// SUNUCUDAN GÜNCEL COORD SAYISINI ÇEK
// ─────────────────────────────────────────────

Future<int> _fetchServerCount({
  required int cityId,
  required String categoryParam,
  required Future<String> Function() getToken,
}) async {
  try {
    final token = await getToken();
    final uri = Uri.parse(
      '$baseUrl/fetch_coords/count?city_id=$cityId&category_ids=$categoryParam',
    );
    final resp = await http.get(uri, headers: {
      'Authorization': 'Bearer $token'
    }).timeout(const Duration(seconds: 10));

    if (resp.statusCode == 200) {
      final total = (jsonDecode(resp.body)['total'] as num?)?.toInt() ?? 0;
      return total;
    }
  } catch (e) {
    debugPrint('⚠️ _fetchServerCount hatası: $e');
  }
  return 0;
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
// VISITED ID'LERİ ÇEK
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
      final visited = List<int>.from(data['visited'] ?? []);
      return visited.toSet();
    }
    return {};
  } catch (e) {
    debugPrint('❌ fetchVisitedIds: $e');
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
// PARSE (compute isolate'te çalışır)
// ─────────────────────────────────────────────

List<Map<String, dynamic>> _parseCoords(String body) {
  final data = jsonDecode(body);
  if (!data.containsKey('coordinates')) return [];
  return List<Map<String, dynamic>>.from(data['coordinates']);
}

// ─────────────────────────────────────────────
// NETWORK'TEN COORD ÇEK — PARALELLEŞTİRİLMİŞ
// ─────────────────────────────────────────────

Future<List<Map<String, dynamic>>> _fetchCoordsFromNetwork({
  required int cityId,
  required String categoryParam,
  required Future<String> Function() getToken,
  int limit = 1000,
}) async {
  final String token = await getToken();

  int total = 0;
  try {
    final countUri = Uri.parse(
      '$baseUrl/fetch_coords/count?city_id=$cityId&category_ids=$categoryParam',
    );
    final countResp = await http.get(countUri, headers: {
      'Authorization': 'Bearer $token'
    }).timeout(const Duration(seconds: 15));

    if (countResp.statusCode == 200) {
      total = (jsonDecode(countResp.body)['total'] as num?)?.toInt() ?? 0;
    }
  } catch (e) {
    debugPrint('⚠️ count endpoint hatası, sıralı fallback: $e');
  }

  if (total == 0) {
    return _fetchCoordsSequential(
      cityId: cityId,
      categoryParam: categoryParam,
      token: token,
      limit: limit,
    );
  }

  final pageCount = (total / limit).ceil();
  final futures = List.generate(pageCount, (i) {
    final offset = i * limit;
    final uri = Uri.parse(
      '$baseUrl/fetch_coords?city_id=$cityId&offset=$offset&limit=$limit&category_ids=$categoryParam',
    );
    return http.get(uri, headers: {'Authorization': 'Bearer $token'}).timeout(
        const Duration(seconds: 60));
  });

  final responses = await Future.wait(futures, eagerError: false);
  final List<Map<String, dynamic>> all = [];
  for (final resp in responses) {
    if (resp.statusCode == 200) {
      final parsed = await compute(_parseCoords, resp.body);
      all.addAll(parsed);
    }
  }

  debugPrint('✅ Paralel fetch: ${all.length} coord');
  return all;
}

// ─────────────────────────────────────────────
// SIRALIK FALLBACK
// ─────────────────────────────────────────────

Future<List<Map<String, dynamic>>> _fetchCoordsSequential({
  required int cityId,
  required String categoryParam,
  required String token,
  int limit = 1000,
}) async {
  int offset = 0;
  bool hasMore = true;
  final List<Map<String, dynamic>> all = [];

  while (hasMore) {
    try {
      final uri = Uri.parse(
        '$baseUrl/fetch_coords?city_id=$cityId&offset=$offset&limit=$limit&category_ids=$categoryParam',
      );
      final response = await http.get(uri, headers: {
        'Authorization': 'Bearer $token'
      }).timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        final locations = await compute(_parseCoords, response.body);
        if (locations.isEmpty) {
          hasMore = false;
          break;
        }
        all.addAll(locations);
        offset += limit;
      } else if (response.statusCode == 404) {
        hasMore = false;
      } else {
        hasMore = false;
      }
    } catch (e) {
      debugPrint('❌ Ağ hatası: $e');
      hasMore = false;
    }
  }

  return all;
}

// ─────────────────────────────────────────────
// INCREMENTAl FETCH: Sadece belirtilen type_id'leri çek
// ─────────────────────────────────────────────

Future<List<Map<String, dynamic>>> fetchCoordsByTypeIds({
  required int cityId,
  required Set<int> typeIds,
  required Future<String> Function() getToken,
}) async {
  if (typeIds.isEmpty) return [];

  final categoryParam = typeIds.join(',');
  debugPrint('📡 fetchCoordsByTypeIds: city=$cityId, types=$categoryParam');

  try {
    final results = await _fetchCoordsFromNetwork(
      cityId: cityId,
      categoryParam: categoryParam,
      getToken: getToken,
    );
    debugPrint('✅ fetchCoordsByTypeIds: ${results.length} coord');
    return results;
  } catch (e) {
    debugPrint('❌ fetchCoordsByTypeIds: $e');
    return [];
  }
}

// ─────────────────────────────────────────────
// VISITED'I GÜVENLİ ÇEK — ASLA THROW ETMEZ
// ─────────────────────────────────────────────

Future<Set<int>> _safeVisitedIds({
  required int cityId,
  required Future<String> Function() getToken,
}) async {
  try {
    return await fetchVisitedIds(cityId: cityId, getToken: getToken);
  } catch (e) {
    debugPrint('⚠️ visitedIds alınamadı, boş devam ediliyor: $e');
    return {};
  }
}

// ─────────────────────────────────────────────
// ANA FETCH FONKSİYONU (Places modu)
//
// FIX: visitedFuture artık Future.wait içinde değil.
//   Coord'lar önce yüklenir → marker'lar anında gösterilir.
//   visitedIds ayrı await ile çekilir — timeout olsa bile
//   marker kaybolmaz, sadece visited işaretleri gelmez.
// ─────────────────────────────────────────────

Future<void> fetchCoords({
  required dynamic mapController,
  required bool isPinsLoaded,
  required Map<int, List<Map<String, dynamic>>> cityCoordsCache,
  required Future<String> Function() getToken,
  required CreateMarkersCallback createMarkers,
  required OnMarkersFetchedCallback onMarkersFetched,
  required void Function() markPinsLoaded,
  int limit = 1000,
}) async {
  final int cityId = globalCityId ?? 34;
  debugPrint('🟢 fetchCoords (cityId: $cityId)');

  if (isPinsLoaded) return;

  try {
    // ── 1. In-memory cache ──────────────────────────────────────────────────
    if (cachedCityIds.contains(cityId) &&
        cityCoordsCache.containsKey(cityId) &&
        cityCoordsCache[cityId]!.isNotEmpty) {
      debugPrint('📦 In-memory cache\'den yükleniyor.');

      // Coord'lar hazır → visited'ı ayrı çek, hata olsa da devam et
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

    // ── 2. Hive cache + self-healing ────────────────────────────────────────
    final hiveCoords = await _loadFromHive(cityId);
    if (hiveCoords != null && hiveCoords.isNotEmpty) {
      final selectedCategoryIds = await getSelectedCategoryIds();
      final categoryParam = selectedCategoryIds.join(',');

      final serverCount = await _fetchServerCount(
        cityId: cityId,
        categoryParam: categoryParam,
        getToken: getToken,
      );

      if (serverCount > 0 && hiveCoords.length < serverCount) {
        debugPrint(
          '⚠️ Hive eksik: hive=${hiveCoords.length}, sunucu=$serverCount → yeniden çekiliyor',
        );
        await clearCoordsCache(cityId);
        // Aşağıdaki network bloğuna düşecek
      } else {
        debugPrint('⚡ Hive: ${hiveCoords.length} coord — güncel, kullanılıyor');

        // Coord'lar hazır → user coord + visited ayrı ayrı, bağımsız
        final userCoords =
            await _fetchUserCoords(cityId: cityId, getToken: getToken);
        final visitedIds =
            await _safeVisitedIds(cityId: cityId, getToken: getToken);

        final merged = [...hiveCoords, ...userCoords];
        onMarkersFetched(createMarkers(merged, visitedIds), merged, visitedIds);
        cityCoordsCache[cityId] = merged;
        cachedCityIds.add(cityId);

        _refreshInBackground(
          cityId: cityId,
          cityCoordsCache: cityCoordsCache,
          getToken: getToken,
          limit: limit,
        );
        return;
      }
    }

    // ── 3. Network (paralel) ────────────────────────────────────────────────
    final selectedCategoryIds = await getSelectedCategoryIds();
    if (selectedCategoryIds.isEmpty) {
      debugPrint('🚫 Kategori yok.');
      return;
    }

    // Coord'ları ve user coord'ları paralel çek — visited AYRI
    final coordResults = await Future.wait([
      _fetchCoordsFromNetwork(
        cityId: cityId,
        categoryParam: selectedCategoryIds.join(','),
        getToken: getToken,
        limit: limit,
      ),
      _fetchUserCoords(cityId: cityId, getToken: getToken),
    ]);

    final officialLocations = coordResults[0] as List<Map<String, dynamic>>;
    final userCoords = coordResults[1] as List<Map<String, dynamic>>;
    final locations = [...officialLocations, ...userCoords];

    if (locations.isNotEmpty) {
      // Visited'ı ayrı çek — timeout/hata olsa bile marker'lar gösterilir
      final visitedIds =
          await _safeVisitedIds(cityId: cityId, getToken: getToken);

      onMarkersFetched(
        createMarkers(locations, visitedIds),
        locations,
        visitedIds,
      );
      cityCoordsCache[cityId] = locations;
      cachedCityIds.add(cityId);
      await _saveToHive(cityId, officialLocations);
    } else {
      debugPrint('⚠️ Hiç veri gelmedi.');
    }
  } catch (e, stack) {
    debugPrint('❌ fetchCoords kritik hata: $e\n$stack');
  } finally {
    markPinsLoaded();
  }
}

// ─────────────────────────────────────────────
// USER COORD'LARI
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
// ARKA PLAN REFRESH
// ─────────────────────────────────────────────

Future<void> _refreshInBackground({
  required int cityId,
  required Map<int, List<Map<String, dynamic>>> cityCoordsCache,
  required Future<String> Function() getToken,
  int limit = 1000,
}) async {
  try {
    final selected = await getSelectedCategoryIds();
    if (selected.isEmpty) return;
    final locations = await _fetchCoordsFromNetwork(
      cityId: cityId,
      categoryParam: selected.join(','),
      getToken: getToken,
      limit: limit,
    );
    if (locations.isNotEmpty) {
      cityCoordsCache[cityId] = locations;
      await _saveToHive(cityId, locations);
      debugPrint('✅ Arka plan refresh: ${locations.length}');
    }
  } catch (e) {
    debugPrint('⚠️ Arka plan refresh: $e');
  }
}

// ─────────────────────────────────────────────
// PEOPLE (AKTİVİTE) MODU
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
    // Coord'ları önce çek, visited ayrı
    final token = await getToken();
    final uri = Uri.parse('$baseUrl/fetch_coords/people?city_id=$cityId');
    final response = await http.get(uri, headers: {
      'Authorization': 'Bearer $token',
    }).timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      final locations = await compute(_parseCoords, response.body);

      // Visited ayrı — hata olsa da marker'lar gösterilir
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
