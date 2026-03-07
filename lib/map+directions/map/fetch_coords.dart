// 📁 lib/map+directions/map/fetch_coords.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:hive_flutter/hive_flutter.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';
import 'package:routeappyeni/map+directions/map/category/types.dart';

final apiProvider = ApiProvider();
final baseUrl = apiProvider.baseUrl;

// ─────────────────────────────────────────────
// Callback tipi — artık async ve visitedIds alıyor
// ─────────────────────────────────────────────

typedef CreateMarkersCallback = Future<Set<Marker>> Function(
  List<Map<String, dynamic>> locations,
  Set<int> visitedIds,
);

// ─────────────────────────────────────────────
// HIVE CACHE (coords — 7 gün, değişmedi)
// ─────────────────────────────────────────────

const _boxName = 'coords_cache';
const _cacheDuration = Duration(days: 7);

Future<List<Map<String, dynamic>>?> _loadFromHive(int cityId) async {
  try {
    final box = await Hive.openBox(_boxName);
    final savedAt = box.get('city_${cityId}_saved_at') as int?;
    final rawList = box.get('city_$cityId');
    if (rawList == null || savedAt == null) return null;

    final age = DateTime.now().millisecondsSinceEpoch - savedAt;
    if (age > _cacheDuration.inMilliseconds) {
      await box.delete('city_$cityId');
      await box.delete('city_${cityId}_saved_at');
      return null;
    }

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
    final box = await Hive.openBox(_boxName);
    await box.put('city_$cityId', coords);
    await box.put(
        'city_${cityId}_saved_at', DateTime.now().millisecondsSinceEpoch);
  } catch (e) {
    debugPrint('❌ Hive yazma: $e');
  }
}

Future<void> clearCoordsCache(int cityId) async {
  final box = await Hive.openBox(_boxName);
  await box.delete('city_$cityId');
  await box.delete('city_${cityId}_saved_at');
}

Future<void> clearAllCoordsCache() async {
  final box = await Hive.openBox(_boxName);
  await box.clear();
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
//
// Statüler kullanıcıya özel ve sık değişir →
// Hive'a ASLA koyma, her açılışta fresh çek.
// ─────────────────────────────────────────────

Future<Set<int>> fetchVisitedIds({
  required int cityId,
  required Future<String> Function() getToken,
}) async {
  try {
    final token = await getToken();
    final uri = Uri.parse('$baseUrl/get_coord_statuses?city_id=$cityId');
    final response = await http.get(uri, headers: {
      'Authorization': 'Bearer $token'
    }).timeout(const Duration(seconds: 15));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final visited = List<int>.from(data['visited'] ?? []);
      debugPrint('✅ visitedIds: ${visited.length} kayıt');
      return visited.toSet();
    }

    debugPrint('⚠️ get_coord_statuses HTTP ${response.statusCode}');
    return {};
  } catch (e) {
    debugPrint('❌ fetchVisitedIds: $e');
    return {};
  }
}

// ─────────────────────────────────────────────
// NETWORK'TEN COORD ÇEK
// ─────────────────────────────────────────────

Future<List<Map<String, dynamic>>> _fetchCoordsFromNetwork({
  required int cityId,
  required String categoryParam,
  required Future<String> Function() getToken,
  int limit = 100,
}) async {
  String token = await getToken();
  int offset = 0;
  bool hasMore = true;
  final List<Map<String, dynamic>> all = [];

  while (hasMore) {
    try {
      final uri = Uri.parse(
        '$baseUrl/fetch_coords?city_id=$cityId&offset=$offset&limit=$limit&category_ids=$categoryParam',
      );

      var response = await http.get(uri, headers: {
        'Authorization': 'Bearer $token'
      }).timeout(const Duration(seconds: 60));

      if (response.statusCode == 401) {
        token = await getToken();
        response = await http.get(uri, headers: {
          'Authorization': 'Bearer $token'
        }).timeout(const Duration(seconds: 60));
      }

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
        debugPrint('❌ HTTP ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('❌ Ağ hatası: $e');
    }
    await Future.delayed(const Duration(milliseconds: 200));
  }

  return all;
}

List<Map<String, dynamic>> _parseCoords(String body) {
  final data = jsonDecode(body);
  if (!data.containsKey('coordinates')) return [];
  return List<Map<String, dynamic>>.from(data['coordinates']);
}

// ─────────────────────────────────────────────
// ANA FETCH FONKSİYONU
// ─────────────────────────────────────────────

Future<void> fetchCoords({
  required GoogleMapController? mapController,
  required bool isPinsLoaded,
  required Map<int, List<Map<String, dynamic>>> cityCoordsCache,
  required Future<String> Function() getToken,
  required CreateMarkersCallback createMarkers,
  required void Function(Set<Marker>, List<Map<String, dynamic>>)
      onMarkersFetched,
  required void Function() markPinsLoaded,
  int limit = 100,
}) async {
  final int cityId = globalCityId ?? 1;
  debugPrint('🟢 fetchCoords (cityId: $cityId)');

  // Kamera animasyonu
  final String cityName = cityNameToId.entries
      .firstWhere((e) => e.value == cityId, orElse: () => MapEntry('', 0))
      .key;
  if (cityName.isNotEmpty) {
    final LatLng? pos = cityNameToCoords[cityName];
    if (pos != null && mapController != null) {
      try {
        await mapController.animateCamera(
          CameraUpdate.newCameraPosition(
              CameraPosition(target: pos, zoom: 11.5)),
        );
        await Future.delayed(const Duration(milliseconds: 300));
      } catch (_) {}
    }
  }

  if (isPinsLoaded) return;

  // Her durumda visited ID'leri fresh çek
  final Set<int> visitedIds = await fetchVisitedIds(
    cityId: cityId,
    getToken: getToken,
  );

  // 1. In-memory cache
  if (cachedCityIds.contains(cityId) &&
      cityCoordsCache.containsKey(cityId) &&
      cityCoordsCache[cityId]!.isNotEmpty) {
    debugPrint('📦 In-memory cache\'den yükleniyor.');
    final locations = cityCoordsCache[cityId]!;
    onMarkersFetched(await createMarkers(locations, visitedIds), locations);
    markPinsLoaded();
    return;
  }

  // 2. Hive cache
  final hiveCoords = await _loadFromHive(cityId);
  if (hiveCoords != null && hiveCoords.isNotEmpty) {
    debugPrint('⚡ Hive: ${hiveCoords.length} kayıt');
    onMarkersFetched(await createMarkers(hiveCoords, visitedIds), hiveCoords);
    cityCoordsCache[cityId] = hiveCoords;
    cachedCityIds.add(cityId);
    markPinsLoaded();
    _refreshInBackground(
      cityId: cityId,
      cityCoordsCache: cityCoordsCache,
      getToken: getToken,
      limit: limit,
    );
    return;
  }

  // 3. Network
  final selectedCategoryIds = await getSelectedCategoryIds();
  if (selectedCategoryIds.isEmpty) {
    debugPrint('🚫 Kategori yok.');
    return;
  }

  final locations = await _fetchCoordsFromNetwork(
    cityId: cityId,
    categoryParam: selectedCategoryIds.join(','),
    getToken: getToken,
    limit: limit,
  );

  if (locations.isNotEmpty) {
    onMarkersFetched(await createMarkers(locations, visitedIds), locations);
    cityCoordsCache[cityId] = locations;
    cachedCityIds.add(cityId);
    markPinsLoaded();
    await _saveToHive(cityId, locations);
    debugPrint('✅ ${locations.length} koordinat yüklendi.');
  } else {
    debugPrint('⚠️ Hiç veri gelmedi.');
  }
}

// ─────────────────────────────────────────────
// ARKA PLAN COORD REFRESH
// ─────────────────────────────────────────────

Future<void> _refreshInBackground({
  required int cityId,
  required Map<int, List<Map<String, dynamic>>> cityCoordsCache,
  required Future<String> Function() getToken,
  int limit = 100,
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
