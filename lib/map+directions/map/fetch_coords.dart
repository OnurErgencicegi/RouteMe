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
// 📦 HIVE CACHE HELPERS
// ─────────────────────────────────────────────

const _boxName = 'coords_cache';
const _cacheDuration = Duration(days: 7);

/// Hive'dan koordinatları yükle
Future<List<Map<String, dynamic>>?> _loadFromHive(int cityId) async {
  try {
    final box = await Hive.openBox(_boxName);

    final savedAt = box.get('city_${cityId}_saved_at') as int?;
    final rawList = box.get('city_$cityId');

    if (rawList == null || savedAt == null) return null;

    // Süre kontrolü
    final age = DateTime.now().millisecondsSinceEpoch - savedAt;
    if (age > _cacheDuration.inMilliseconds) {
      debugPrint("⏰ Hive cache süresi dolmuş, yeniden çekilecek.");
      await box.delete('city_$cityId');
      await box.delete('city_${cityId}_saved_at');
      return null;
    }

    // Hive Map<dynamic,dynamic> döndürür → Map<String,dynamic>'e çevir
    final List<Map<String, dynamic>> result = (rawList as List)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();

    debugPrint(
        "⚡ Hive cache bulundu: ${result.length} kayıt (cityId: $cityId)");
    return result;
  } catch (e) {
    debugPrint("❌ Hive okuma hatası: $e");
    return null;
  }
}

/// Koordinatları Hive'a kaydet (compute ile arka thread'de)
Future<void> _saveToHive(int cityId, List<Map<String, dynamic>> coords) async {
  try {
    final box = await Hive.openBox(_boxName);
    await box.put('city_$cityId', coords);
    await box.put(
        'city_${cityId}_saved_at', DateTime.now().millisecondsSinceEpoch);
    debugPrint(
        "💾 ${coords.length} koordinat Hive'a kaydedildi (cityId: $cityId)");
  } catch (e) {
    debugPrint("❌ Hive yazma hatası: $e");
  }
}

/// Belirli şehrin cache'ini temizle
Future<void> clearCoordsCache(int cityId) async {
  final box = await Hive.openBox(_boxName);
  await box.delete('city_$cityId');
  await box.delete('city_${cityId}_saved_at');
  debugPrint("🗑️ cityId $cityId Hive cache temizlendi.");
}

/// Tüm cache'i temizle
Future<void> clearAllCoordsCache() async {
  final box = await Hive.openBox(_boxName);
  await box.clear();
  debugPrint("🗑️ Tüm Hive cache temizlendi.");
}

// ─────────────────────────────────────────────
// 📋 KATEGORİ HELPERı
// ─────────────────────────────────────────────

Future<List<int>> getSelectedCategoryIds() async {
  final FlutterSecureStorage storage = const FlutterSecureStorage();
  List<int> selectedIds = [];
  for (final category in categories) {
    final value = await storage.read(key: 'category_${category.id}');
    final isSelected = value == null ? true : value == 'true';
    if (isSelected) selectedIds.add(category.id);
  }
  return selectedIds;
}

// ─────────────────────────────────────────────
// 🌐 NETWORK'TEN VERİ ÇEK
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
  List<Map<String, dynamic>> allLocations = [];

  while (hasMore) {
    try {
      final uri = Uri.parse(
        '$baseUrl/fetch_coords?city_id=$cityId&offset=$offset&limit=$limit&category_ids=$categoryParam',
      );

      var response = await http.get(uri, headers: {
        'Authorization': 'Bearer $token',
      }).timeout(const Duration(seconds: 60));

      debugPrint("🔍 Sayfa $offset - HTTP status: ${response.statusCode}");

      // 401 → token yenile
      if (response.statusCode == 401) {
        debugPrint("🔄 401 alındı, token yenileniyor...");
        token = await getToken();
        response = await http.get(uri, headers: {
          'Authorization': 'Bearer $token',
        }).timeout(const Duration(seconds: 60));
        debugPrint(
            "🔍 Sayfa $offset (retry) - HTTP status: ${response.statusCode}");
      }

      if (response.statusCode == 200) {
        // JSON parse → compute() ile arka thread'de
        final locations = await compute(_parseCoords, response.body);
        if (locations.isEmpty) {
          hasMore = false;
          break;
        }
        allLocations.addAll(locations);
        offset += limit;
      } else if (response.statusCode == 404) {
        hasMore = false;
      } else {
        debugPrint("❌ HTTP hata: ${response.statusCode} - Tekrar denenecek.");
      }
    } catch (e) {
      debugPrint("❌ Ağ hatası: $e");
    }

    await Future.delayed(const Duration(milliseconds: 200));
  }

  return allLocations;
}

/// compute() için top-level parse fonksiyonu
List<Map<String, dynamic>> _parseCoords(String responseBody) {
  final data = jsonDecode(responseBody);
  if (!data.containsKey('coordinates')) return [];
  return List<Map<String, dynamic>>.from(data['coordinates']);
}

// ─────────────────────────────────────────────
// 🚀 ANA FETCH FONKSIYONU
// ─────────────────────────────────────────────

Future<void> fetchCoords({
  required GoogleMapController? mapController,
  required bool isPinsLoaded,
  required Map<int, List<Map<String, dynamic>>> cityCoordsCache,
  required Future<String> Function() getToken,
  required Set<Marker> Function(List<Map<String, dynamic>>) createMarkers,
  required void Function(Set<Marker>, List<Map<String, dynamic>>)
      onMarkersFetched,
  required void Function() markPinsLoaded,
  int limit = 100,
}) async {
  final int cityId = globalCityId ?? 1;
  debugPrint("🟢 fetchCoords başladı (cityId: $cityId)");

  // ── Kamera animasyonu ──
  final String cityName = cityNameToId.entries
      .firstWhere((e) => e.value == cityId, orElse: () => MapEntry('', 0))
      .key;

  if (cityName.isNotEmpty) {
    final LatLng? cityCoords = cityNameToCoords[cityName];
    debugPrint("🏙️ cityName: $cityName | 📍 cityCoords: $cityCoords");

    if (cityCoords != null && mapController != null) {
      try {
        await mapController.animateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(target: cityCoords, zoom: 11.5),
          ),
        );
        debugPrint("📍 Kamera $cityName konumuna ayarlandı.");
        await Future.delayed(const Duration(milliseconds: 300));
      } catch (e) {
        debugPrint("⚠️ Kamera animasyonu başarısız: $e");
      }
    } else {
      debugPrint("⚠️ Controller henüz hazır değil, animasyon atlandı.");
    }
  }

  if (isPinsLoaded) return;

  // ── 1. In-memory cache ──
  if (cachedCityIds.contains(cityId) &&
      cityCoordsCache.containsKey(cityId) &&
      cityCoordsCache[cityId]!.isNotEmpty) {
    debugPrint("📦 In-memory cache'den yükleniyor.");
    final locations = cityCoordsCache[cityId]!;
    onMarkersFetched(createMarkers(locations).toSet(), locations);
    markPinsLoaded();
    return;
  }

  // ── 2. Hive cache ──
  final hiveCoords = await _loadFromHive(cityId);
  if (hiveCoords != null && hiveCoords.isNotEmpty) {
    debugPrint("⚡ Hive'dan anında yükleniyor: ${hiveCoords.length} kayıt");
    onMarkersFetched(createMarkers(hiveCoords).toSet(), hiveCoords);
    cityCoordsCache[cityId] = hiveCoords;
    cachedCityIds.add(cityId);
    markPinsLoaded();

    // Arka planda sessizce güncelle
    _refreshInBackground(
      cityId: cityId,
      cityCoordsCache: cityCoordsCache,
      getToken: getToken,
      limit: limit,
    );
    return;
  }

  // ── 3. Network'ten çek ──
  debugPrint("🌐 Network'ten çekiliyor...");
  final selectedCategoryIds = await getSelectedCategoryIds();
  if (selectedCategoryIds.isEmpty) {
    debugPrint("🚫 Hiçbir kategori seçilmemiş.");
    return;
  }

  final categoryParam = selectedCategoryIds.join(',');
  final locations = await _fetchCoordsFromNetwork(
    cityId: cityId,
    categoryParam: categoryParam,
    getToken: getToken,
    limit: limit,
  );

  if (locations.isNotEmpty) {
    onMarkersFetched(createMarkers(locations).toSet(), locations);
    cityCoordsCache[cityId] = locations;
    cachedCityIds.add(cityId);
    markPinsLoaded();
    await _saveToHive(cityId, locations);
    debugPrint("✅ Tüm koordinatlar yüklendi. Toplam: ${locations.length}");
  } else {
    debugPrint("⚠️ Hiç veri gelmedi.");
  }
}

// ─────────────────────────────────────────────
// 🔄 ARKA PLAN REFRESH
// ─────────────────────────────────────────────

Future<void> _refreshInBackground({
  required int cityId,
  required Map<int, List<Map<String, dynamic>>> cityCoordsCache,
  required Future<String> Function() getToken,
  int limit = 100,
}) async {
  try {
    final selectedCategoryIds = await getSelectedCategoryIds();
    if (selectedCategoryIds.isEmpty) return;

    final categoryParam = selectedCategoryIds.join(',');
    final locations = await _fetchCoordsFromNetwork(
      cityId: cityId,
      categoryParam: categoryParam,
      getToken: getToken,
      limit: limit,
    );

    if (locations.isNotEmpty) {
      cityCoordsCache[cityId] = locations;
      await _saveToHive(cityId, locations);
      debugPrint("✅ Arka plan refresh tamamlandı: ${locations.length} kayıt.");
    }
  } catch (e) {
    debugPrint("⚠️ Arka plan refresh hatası: $e");
  }
}
