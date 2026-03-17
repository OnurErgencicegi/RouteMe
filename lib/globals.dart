import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';

int? globalCityId;
Set<int> cachedCityIds = {};

/// Mevcut GPS konumundan şehir ID'sini döner.
/// İzin yoksa veya konum alınamazsa null döner — varsayılan 1 atamaz.
/// Çağıran taraf null durumunu yönetir.
Future<int?> detectCityIdFromLocation() async {
  try {
    final position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    ).timeout(const Duration(seconds: 10));

    final placemarks = await placemarkFromCoordinates(
      position.latitude,
      position.longitude,
    );

    if (placemarks.isNotEmpty) {
      final p = placemarks.first;
      final raw = (p.locality?.isNotEmpty == true)
          ? p.locality!
          : (p.administrativeArea?.isNotEmpty == true)
              ? p.administrativeArea!
              : '';

      final cityName = normalizeCityName(raw);

      final matchedEntry = cityNameToId.entries.firstWhere(
        (entry) => cityName.contains(entry.key),
        orElse: () => const MapEntry('', -1),
      );

      if (matchedEntry.value != -1) {
        debugPrint(
            "🌍 Şehir tespit edildi: $cityName → id: ${matchedEntry.value}");
        return matchedEntry.value;
      }
    }
    return null;
  } catch (e) {
    debugPrint("❌ detectCityIdFromLocation: $e");
    return null;
  }
}

/// Türkçe karakterleri ASCII'ye çeker, küçük harfe dönüştürür.
/// main.dart, tomtom_city_resolver.dart ve custom_app_bar.dart için tek kaynak.
String normalizeCityName(String s) {
  return s
      .toLowerCase()
      .replaceAll('İ', 'i')
      .replaceAll('I', 'i')
      .replaceAll('ı', 'i')
      .replaceAll('ş', 's')
      .replaceAll('ğ', 'g')
      .replaceAll('ü', 'u')
      .replaceAll('ö', 'o')
      .replaceAll('ç', 'c')
      .trim();
}
