// 📁 lib/map+directions/directions_service/city_detection_service.dart
//
// Üç katmanlı hız hiyerarşisi:
//   1. Hive cache   → anında (<1ms),  TTL: 6 saat
//   2. lastKnown    → hızlı (~0ms),   GPS fix beklenmez
//   3. currentPos   → yavaş (5-15s),  low → medium fallback

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/directions_service/tomtom_city_resolver.dart';

class CityDetectionService {
  CityDetectionService._();

  static const _boxName = 'city_cache';
  static const _keyId = 'city_id';
  static const _keyTs = 'city_ts';
  static const _cacheTTL = Duration(hours: 6);

  // Kutuyu bir kez aç, sonra tekrar kullan
  static Box? _box;
  static Future<Box> _openBox() async {
    if (_box != null && _box!.isOpen) return _box!;
    _box = await Hive.openBox(_boxName);
    return _box!;
  }

  /// Hive'daki son başarılı cityId'yi döner. TTL dolmuşsa null.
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

  static Future<void> _writeCityId(int id) async {
    try {
      final box = await _openBox();
      await box.put(_keyId, id);
      await box.put(_keyTs, DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('⚠️ CityDetectionService: cache yazılamadı → $e');
    }
  }

  /// Tek giriş noktası. globalCityId'yi set eder ve döner.
  /// Hiçbir adımda fırlatmaz — her hata yakalanır.
  static Future<int?> detect() async {
    // ── İzin kontrolü ───────────────────────────────────────────────────────
    final hasPermission = await _hasLocationPermission();
    if (!hasPermission) {
      debugPrint('⚠️ CityDetectionService: konum izni yok');
      // İzin yoksa bile Hive cache'i dene
      final cached = await _cachedCityId();
      if (cached != null) {
        globalCityId = cached;
        return cached;
      }
      return null;
    }

    // ── Katman 1: Hive cache ─────────────────────────────────────────────────
    final cached = await _cachedCityId();
    if (cached != null) {
      globalCityId = cached;
      // Arka planda tazele (await yok — UI'ı bloklamaz)
      _refreshInBackground();
      return cached;
    }

    // ── Katman 2: Son bilinen konum (GPS fix beklenmez) ──────────────────────
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        final age = DateTime.now().difference(last.timestamp);
        if (age < const Duration(hours: 2)) {
          debugPrint(
              '📍 CityDetectionService: lastKnown (${age.inMinutes}dk önce) → '
              '(${last.latitude}, ${last.longitude})');
          final id = await TomTomCityResolver.resolveFromCoords(
              last.latitude, last.longitude);
          if (id != null) {
            globalCityId = id;
            await _writeCityId(id);
            return id;
          }
        }
      }
    } catch (e) {
      debugPrint('⚠️ CityDetectionService: lastKnown hatası → $e');
    }

    // ── Katman 3: Taze GPS (low → medium fallback) ───────────────────────────
    final pos = await _getFreshPosition();
    if (pos == null) return null;

    final id =
        await TomTomCityResolver.resolveFromCoords(pos.latitude, pos.longitude);
    if (id != null) {
      globalCityId = id;
      await _writeCityId(id);
    }
    return id;
  }

  /// Cache'i bloklamadan arka planda günceller.
  static void _refreshInBackground() {
    Future(() async {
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
    // Deneme 1: low accuracy — 5s
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.low,
      ).timeout(const Duration(seconds: 5));
      debugPrint('📍 CityDetectionService: low accuracy → OK');
      return pos;
    } catch (_) {
      debugPrint(
          '⚠️ CityDetectionService: low accuracy başarısız, medium deneniyor...');
    }

    // Deneme 2: medium accuracy — 15s
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
      ).timeout(const Duration(seconds: 15));
      debugPrint('📍 CityDetectionService: medium accuracy → OK');
      return pos;
    } catch (e) {
      debugPrint('❌ CityDetectionService: konum alınamadı → $e');
      return null;
    }
  }

  /// Cache'i elle temizle (şehir değiştirildiğinde çağır).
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
