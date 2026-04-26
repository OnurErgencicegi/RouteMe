// 📁 lib/map+directions/directions_service/city_detection_service.dart
//
// Dört katmanlı hız hiyerarşisi:
//   1. Hive cache   → anında (<1ms),  TTL: 6 saat
//   2. lastKnown    → hızlı (~0ms),   GPS fix beklenmez
//   3. currentPos   → yavaş (4-8s),   low → medium fallback
//   4. IP fallback  → orta (~2s),     GPS yoksa IP'den şehir tahmini
import 'dart:async'; // TimeoutException için
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;

import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/directions_service/tomtom_city_resolver.dart';

class CityDetectionService {
  CityDetectionService._();

  static const _boxName = 'city_cache';
  static const _keyId = 'city_id';
  static const _keyTs = 'city_ts';
  static const _cacheTTL = Duration(hours: 6);

  static Box? _box;
  static Future<Box> _openBox() async {
    if (_box != null && _box!.isOpen) return _box!;
    _box = await Hive.openBox(_boxName);
    return _box!;
  }

  static Future<int?> _cachedCityId() async {
    try {
      final box = await _openBox();
      final id = box.get(_keyId) as int?;
      final ts = box.get(_keyTs) as int?;
      if (id == null || ts == null) return null;
      final age =
          DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ts));
      if (age > _cacheTTL) return null;
      debugPrint(
          '⚡ CityDetectionService: Hive cache → cityId=$id (${age.inMinutes}dk önce)');
      return id;
    } catch (e) {
      debugPrint('⚠️ CityDetectionService: cache okunamadı → $e');
      return null;
    }
  }

  static Future<int?> getCachedOnly() => _cachedCityId();

  static Future<void> _writeCityId(int id) async {
    try {
      final box = await _openBox();
      await box.put(_keyId, id);
      await box.put(_keyTs, DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('⚠️ CityDetectionService: cache yazılamadı → $e');
    }
  }

  static Future<int?> detect() async {
    // ── Tanı logu ────────────────────────────────────────────────────────────
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    final permission = await Geolocator.checkPermission();
    debugPrint('🔍 GPS servisi: $serviceEnabled | İzin: $permission');

    final hasPermission = permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;

    // ── İzin yoksa veya GPS kapalıysa: cache → IP fallback ──────────────────
    if (!hasPermission || !serviceEnabled) {
      debugPrint(
          '⚠️ CityDetectionService: GPS kullanılamıyor → cache veya IP deneniyor');
      final cached = await _cachedCityId();
      if (cached != null) {
        globalCityId = cached;
        return cached;
      }
      return await _runIpFallback();
    }

    // ── Katman 1: Hive cache ──────────────────────────────────────────────────
    final cached = await _cachedCityId();
    if (cached != null) {
      globalCityId = cached;
      _refreshInBackground();
      return cached;
    }

    // ── Katman 2: Son bilinen konum ───────────────────────────────────────────
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        final age = DateTime.now().difference(last.timestamp);
        debugPrint(
            '📍 CityDetectionService: lastKnown (${age.inMinutes}dk önce) → '
            '(${last.latitude}, ${last.longitude})');
        if (age < const Duration(hours: 2)) {
          final id = await TomTomCityResolver.resolveFromCoords(
              last.latitude, last.longitude);
          if (id != null) {
            globalCityId = id;
            await _writeCityId(id);
            return id;
          }
        }
      } else {
        debugPrint(
            '⚠️ CityDetectionService: lastKnown null — hiç GPS fix olmamış');
      }
    } catch (e) {
      debugPrint('⚠️ CityDetectionService: lastKnown hatası → $e');
    }

    // ── Katman 3: Taze GPS ────────────────────────────────────────────────────
    final pos = await _getFreshPosition();
    if (pos != null) {
      final id = await TomTomCityResolver.resolveFromCoords(
          pos.latitude, pos.longitude);
      if (id != null) {
        globalCityId = id;
        await _writeCityId(id);
        return id;
      }
    }

    // ── Katman 4: IP tabanlı fallback ─────────────────────────────────────────
    debugPrint('📡 CityDetectionService: GPS yok, IP fallback deneniyor...');
    return await _runIpFallback();
  }

  // ── IP Fallback ─────────────────────────────────────────────────────────────
  static Future<int?> _runIpFallback() async {
    try {
      final response = await http
          .get(Uri.parse(
              'http://ip-api.com/json/?fields=city,regionName&lang=tr'))
          .timeout(const Duration(seconds: 6));

      if (response.statusCode != 200) {
        debugPrint('❌ IP fallback: HTTP ${response.statusCode}');
        return null;
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final city = data['city'] as String? ?? '';
      final region = data['regionName'] as String? ?? '';

      debugPrint('📡 IP fallback → city: $city | region: $region');

      for (final candidate in [city, region]) {
        if (candidate.isEmpty) continue;
        final id = TomTomCityResolver.matchCity(candidate);
        if (id != null) {
          debugPrint('✅ IP fallback eşleşti: "$candidate" → cityId=$id');
          globalCityId = id;
          await _writeCityId(id);
          return id;
        }
        debugPrint('❌ IP fallback: "$candidate" eşleşmedi');
      }

      debugPrint('⚠️ IP fallback: hiçbir aday eşleşmedi');
      return null;
    } catch (e) {
      debugPrint('❌ IP fallback hatası → $e');
      return null;
    }
  }

  static void _refreshInBackground() {
    Future(() async {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;
      final hasPermission = await _hasLocationPermission();
      if (!hasPermission) return;
      final pos = await _getFreshPosition();
      if (pos == null) return;
      final id = await TomTomCityResolver.resolveFromCoords(
          pos.latitude, pos.longitude);
      if (id != null) {
        globalCityId = id;
        await _writeCityId(id);
        debugPrint(
            '🔄 CityDetectionService: arka plan güncellendi → cityId=$id');
      }
    });
  }

  static Future<bool> _hasLocationPermission() async {
    try {
      final p = await Geolocator.checkPermission();
      return p == LocationPermission.always ||
          p == LocationPermission.whileInUse;
    } catch (_) {
      return false;
    }
  }

  static Future<Position?> _getFreshPosition() async {
    // Deneme 1: low accuracy — 4s
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.low,
        timeLimit: const Duration(seconds: 4),
      );
      debugPrint(
          '📍 CityDetectionService: low accuracy → OK (${pos.latitude}, ${pos.longitude})');
      return pos;
    } on TimeoutException {
      debugPrint('⚠️ CityDetectionService: low accuracy timeout');
    } on LocationServiceDisabledException {
      debugPrint('❌ CityDetectionService: GPS servisi kapalı');
      return null;
    } catch (e) {
      debugPrint('⚠️ CityDetectionService: low accuracy hatası → $e');
    }

    // Deneme 2: medium accuracy — 8s
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
        timeLimit: const Duration(seconds: 8),
      );
      debugPrint(
          '📍 CityDetectionService: medium accuracy → OK (${pos.latitude}, ${pos.longitude})');
      return pos;
    } on TimeoutException {
      debugPrint('❌ CityDetectionService: medium accuracy timeout');
    } on LocationServiceDisabledException {
      debugPrint('❌ CityDetectionService: GPS servisi kapalı');
    } catch (e) {
      debugPrint('❌ CityDetectionService: konum alınamadı → $e');
    }

    return null;
  }

  static Future<void> clearCache() async {
    try {
      final box = await _openBox();
      await box.delete(_keyId);
      await box.delete(_keyTs);
      debugPrint('🗑️ CityDetectionService: cache temizlendi');
    } catch (e) {
      debugPrint('⚠️ CityDetectionService: cache silinemedi → $e');
    }
  }
}
