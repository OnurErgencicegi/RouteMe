import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';

final apiProvider = ApiProvider();
final baseUrl = apiProvider.baseUrl;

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

  debugPrint("🟢 fetchCoords başladı, şehir koordinatına zoom yapılıyor");

  // cityId'den cityName bul
  String? cityName = cityNameToId.entries
      .firstWhere((entry) => entry.value == cityId,
          orElse: () => MapEntry('', 0))
      .key;

  if (cityName.isEmpty) {
    debugPrint("⚠️ cityId $cityId için şehir bulunamadı.");
  } else {
    final LatLng? cityCoords = cityNameToCoords[cityName];
    debugPrint("🏙️ cityName: $cityName");
    debugPrint("📍 cityCoords: $cityCoords");

    if (cityCoords != null && mapController != null) {
      await mapController.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: cityCoords,
            zoom: 11.5,
          ),
        ),
      );
      debugPrint("📍 Kamera $cityName konumuna ayarlandı.");
      await Future.delayed(const Duration(milliseconds: 300));
    } else {
      debugPrint(
          "⚠️ $cityName için koordinat bulunamadı veya controller null.");
    }
  }

  debugPrint("✅ isPinsLoaded durumu: $isPinsLoaded");
  if (isPinsLoaded) return;

  // 📦 Cache kontrolü - cache var ve boş değilse kullan
  if (cachedCityIds.contains(cityId) &&
      cityCoordsCache.containsKey(cityId) &&
      cityCoordsCache[cityId]!.isNotEmpty) {
    debugPrint("📦 cityId $cityId için önbellekten veri kullanılıyor.");
    final cachedLocations = cityCoordsCache[cityId]!;
    final markersFromCache = createMarkers(cachedLocations);
    onMarkersFetched(markersFromCache.toSet(), cachedLocations);
    markPinsLoaded();
    return;
  } else {
    debugPrint("⚠️ Cache boş veya yok, yeni veri çekilecek.");
  }

  // 🌐 Yeni veri çek
  int offset = 0;
  bool hasMore = true;
  final token = await getToken();

  List<Marker> tempMarkers = [];
  List<Map<String, dynamic>> fetchedLocations = [];

  while (hasMore) {
    try {
      final uri = Uri.parse(
        '$baseUrl/fetch_coords?city_id=$cityId&offset=$offset&limit=$limit',
      );

      final response = await http.get(uri, headers: {
        'Authorization': 'Bearer $token'
      }).timeout(const Duration(seconds: 60));

      debugPrint("🔍 Sayfa $offset - HTTP status: ${response.statusCode}");

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        if (data.containsKey('coordinates')) {
          List<Map<String, dynamic>> locations =
              List<Map<String, dynamic>>.from(data['coordinates']);

          if (locations.isEmpty) {
            debugPrint("📭 Koordinat listesi boş. Veri kalmadı.");
            hasMore = false;
            break;
          }

          final newMarkers = createMarkers(locations);
          tempMarkers.addAll(newMarkers);
          fetchedLocations.addAll(locations);
          offset += limit;
        } else {
          debugPrint("⚠️ 'coordinates' key'i yok.");
          hasMore = false;
        }
      } else if (response.statusCode == 404) {
        debugPrint("🚫 404 - Koordinat verisi bulunamadı.");
        hasMore = false;
      } else {
        // 404 dışındaki hatalarda tekrar dene
        debugPrint("❌ HTTP hata: ${response.statusCode} - Tekrar denenecek.");
        // hasMore true bırak ve devam ettir retry gibi
      }
    } catch (e, stackTrace) {
      debugPrint("❌ Ağ/Genel hata: $e - Tekrar denenecek.");
      debugPrint("📌 Stack trace: $stackTrace");
      // hasMore true bırak retry için, dilersen count ile limit koyabilirsin
    }

    // Kısa bekleme, sonra tekrar deneme/istek
    await Future.delayed(const Duration(milliseconds: 300));
  }

  if (tempMarkers.isNotEmpty) {
    onMarkersFetched(tempMarkers.toSet(), fetchedLocations);

    // Sadece verisi olan şehirler cache'e eklensin
    cityCoordsCache[cityId] = fetchedLocations;
    cachedCityIds.add(cityId);
    markPinsLoaded();

    debugPrint(
        "✅ Tüm koordinatlar başarıyla yüklendi. Toplam: ${tempMarkers.length}");
  } else {
    debugPrint("⚠️ Veri bulunamadığı için cache'e eklenmedi.");
  }
}
