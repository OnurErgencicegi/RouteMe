// 📁 lib/map+directions/tomtom_city_resolver.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';

class TomTomCityResolver {
  TomTomCityResolver._();

  /// GPS konumunu alır → TomTom reverse geocode → şehir adı → globalCityId
  /// Başarılı olursa [globalCityId] güncellenir ve true döner.
  static Future<bool> resolveAndSetCityId() async {
    final cityId = await getCityIdFromGps();
    if (cityId == null) return false;
    globalCityId = cityId;
    debugPrint('✅ TomTomCityResolver: globalCityId = $cityId');
    return true;
  }

  /// GPS konumundan şehir ID'sini döndürür — globalCityId'yi DEĞİŞTİRMEZ.
  /// Şehir bulunamazsa null döner.
  static Future<int?> getCityIdFromGps() async {
    // 1. Konum al
    Position? pos;
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        debugPrint('⚠️ TomTomCityResolver: konum izni yok');
        return null;
      }
      pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
      ).timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('❌ TomTomCityResolver: konum alınamadı → $e');
      return null;
    }

    // 2. TomTom Reverse Geocode
    final apiKey = dotenv.env['TOMTOM_API_KEY'];
    if (apiKey == null || apiKey.isEmpty) {
      debugPrint("❌ TomTomCityResolver: .env'de TOMTOM_API_KEY yok");
      return null;
    }

    final Uri uri = Uri.parse(
      'https://api.tomtom.com/search/2/reverseGeocode'
      '/${pos.latitude},${pos.longitude}.json'
      '?key=$apiKey'
      '&language=tr-TR',
    );

    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        debugPrint('❌ TomTomCityResolver: HTTP ${response.statusCode}');
        return null;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final addresses = data['addresses'] as List?;
      if (addresses == null || addresses.isEmpty) return null;

      final address = addresses[0]['address'] as Map<String, dynamic>? ?? {};
      final String rawCity = (address['municipality'] as String? ??
              address['localName'] as String? ??
              '')
          .trim();

      debugPrint('📍 TomTomCityResolver: ham şehir = "$rawCity"');
      if (rawCity.isEmpty) return null;

      return _matchCityId(rawCity);
    } catch (e) {
      debugPrint('❌ TomTomCityResolver: reverse geocode hatası → $e');
      return null;
    }
  }

  static int? _matchCityId(String rawCity) {
    final String normalized = _normalize(rawCity);
    for (final entry in cityNameToId.entries) {
      if (_normalize(entry.key) == normalized) return entry.value;
    }
    for (final entry in cityNameToId.entries) {
      final String nKey = _normalize(entry.key);
      if (normalized.contains(nKey) || nKey.contains(normalized)) {
        return entry.value;
      }
    }
    return null;
  }

  static String _normalize(String s) {
    return s
        .toLowerCase()
        .replaceAll('ı', 'i')
        .replaceAll('ğ', 'g')
        .replaceAll('ü', 'u')
        .replaceAll('ş', 's')
        .replaceAll('ö', 'o')
        .replaceAll('ç', 'c')
        .replaceAll('İ', 'i')
        .trim();
  }
}
