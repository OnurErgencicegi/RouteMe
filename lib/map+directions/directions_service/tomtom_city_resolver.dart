// 📁 lib/map+directions/directions_service/tomtom_city_resolver.dart

import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';

class TomTomCityResolver {
  TomTomCityResolver._();

  static Future<bool> resolveAndSetCityId() async {
    final cityId = await getCityIdFromGps();
    if (cityId == null) return false;
    globalCityId = cityId;
    debugPrint('✅ TomTomCityResolver: globalCityId = $cityId');
    return true;
  }

  static Future<int?> getCityIdFromGps() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        debugPrint('⚠️ TomTomCityResolver: konum izni yok');
        return null;
      }
    } catch (e) {
      debugPrint('❌ TomTomCityResolver: izin kontrolü hatası → $e');
      return null;
    }
    Position? pos = await _getPositionWithFallback();
    if (pos == null) return null;
    return await resolveFromCoords(pos.latitude, pos.longitude);
  }

  static Future<int?> resolveFromCoords(double lat, double lng) async {
    debugPrint('🌐 TomTomCityResolver: resolveFromCoords → ($lat, $lng)');
    return await _reverseGeocode(lat, lng);
  }

  /// IP fallback için dışarıdan çağrılabilir eşleştirme
  static int? matchCity(String rawCity) => _matchCityId(rawCity);

  static Future<Position?> _getPositionWithFallback() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.low,
      ).timeout(const Duration(seconds: 5));
      debugPrint(
          '📍 TomTomCityResolver: low accuracy → (${pos.latitude}, ${pos.longitude})');
      return pos;
    } catch (_) {
      debugPrint(
          '⚠️ TomTomCityResolver: low accuracy başarısız, medium deneniyor...');
    }

    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
      ).timeout(const Duration(seconds: 15));
      debugPrint(
          '📍 TomTomCityResolver: medium accuracy → (${pos.latitude}, ${pos.longitude})');
      return pos;
    } catch (e) {
      debugPrint('❌ TomTomCityResolver: konum alınamadı → $e');
      return null;
    }
  }

  static Future<int?> _reverseGeocode(double lat, double lng) async {
    final apiKey = dotenv.env['TOMTOM_API_KEY'];

    debugPrint(
        '🔑 TomTom API key var mı: ${apiKey != null && apiKey!.isNotEmpty}');

    if (apiKey == null || apiKey.isEmpty) {
      debugPrint("❌ TomTomCityResolver: .env'de TOMTOM_API_KEY yok");
      return null;
    }

    final Uri uri = Uri.parse(
      'https://api.tomtom.com/search/2/reverseGeocode'
      '/$lat,$lng.json'
      '?key=$apiKey'
      '&language=tr-TR',
    );

    // Adresi anahtarsız yaz: debugPrint yayın sürümünde de logcat'e düşer.
    debugPrint('🌐 TomTom istek: ${uri.path} (anahtar gizli)');

    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 12));

      debugPrint('📦 TomTom HTTP status: ${response.statusCode}');
      debugPrint('📦 TomTom response (ilk 500): '
          '${response.body.substring(0, min(500, response.body.length))}');

      if (response.statusCode != 200) {
        debugPrint('❌ TomTomCityResolver: HTTP ${response.statusCode}');
        return null;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final addresses = data['addresses'] as List?;

      if (addresses == null || addresses.isEmpty) {
        debugPrint('⚠️ TomTomCityResolver: addresses listesi boş');
        return null;
      }

      final address = addresses[0]['address'] as Map<String, dynamic>? ?? {};

      debugPrint('🗺️ TomTom RAW address: $address');
      debugPrint('🌍 country: ${address['country']} '
          '| countryCode: ${address['countryCode']}');
      debugPrint('🏙️ municipality: ${address['municipality']} '
          '| localName: ${address['localName']} '
          '| municipalitySubdivision: ${address['municipalitySubdivision']} '
          '| countrySecondarySubdivision: ${address['countrySecondarySubdivision']}');

      final candidates = [
        address['countrySecondarySubdivision'], // → "Gaziantep" ✅ il — ÖNCE
        address['countrySubdivision'], // → "Gaziantep" ✅ alternatif
        address['municipality'],
        address['localName'],
        address['municipalitySubdivision'],
      ]
          .whereType<String>()
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();

      debugPrint('📍 TomTomCityResolver: adres adayları = $candidates');

      for (final candidate in candidates) {
        final id = _matchCityId(candidate);
        if (id != null) {
          debugPrint('✅ TomTomCityResolver: eşleşti "$candidate" → cityId=$id');
          return id;
        }
        debugPrint('❌ "$candidate" → eşleşme yok');
      }

      debugPrint('⚠️ TomTomCityResolver: hiçbir aday eşleşmedi: $candidates');
      debugPrint('💡 cityNameToId ilk 10 anahtar: '
          '${cityNameToId.keys.take(10).toList()}');
      return null;
    } catch (e) {
      debugPrint('❌ TomTomCityResolver: reverse geocode hatası → $e');
      return null;
    }
  }

  static int? _matchCityId(String rawCity) {
    final String normalized = _normalize(rawCity);
    debugPrint('🔍 _matchCityId: "$rawCity" → normalized: "$normalized"');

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
        .replaceAll('Ğ', 'g')
        .replaceAll('Ü', 'u')
        .replaceAll('Ş', 's')
        .replaceAll('Ö', 'o')
        .replaceAll('Ç', 'c')
        .trim();
  }
}
