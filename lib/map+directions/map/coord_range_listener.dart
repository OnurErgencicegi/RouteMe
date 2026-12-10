// 📁 lib/map+directions/map/coord_range_listener.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';

class CoordRangeListener {
  final List<Map<String, dynamic>> locations;
  final BuildContext context;
  final double triggerDistance;
  final Future<void> Function(int coordId, BuildContext context)?
      onUserNearCoordinate;
  final Set<int> userCoordIds;

  final Set<int> activeMarkers = {};
  StreamSubscription<Position>? _positionSubscription;

  final Duration throttleDuration;
  DateTime _lastTriggerTime = DateTime.fromMillisecondsSinceEpoch(0);

  CoordRangeListener({
    required this.locations,
    required this.context,
    this.triggerDistance = 50.0,
    this.throttleDuration = const Duration(seconds: 3),
    this.onUserNearCoordinate,
    this.userCoordIds = const {},
  });

  void start() {
    if (_positionSubscription != null) {
      debugPrint("⚠️ CoordRangeListener already running.");
      return;
    }
    debugPrint(
        "📍 CoordRangeListener başlatılıyor... (${locations.length} konum)");

    final positionStream = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        // distanceFilter, triggerDistance ile aynı olmamalı.
        // Örnek: triggerDistance=50m ise distanceFilter=50m olursa
        // kullanıcı konuma girip çıkarken GPS hiç update göndermeyebilir.
        // 10m ile her anlamlı harekette update alınır, batarya makul kalır.
        distanceFilter: 10,
      ),
    );

    _positionSubscription = positionStream.listen(_onPosition);
  }

  /// Konumu bir kez taze okuyup hemen denetler. Akış ancak 10 m hareket
  /// edince yeni konum verir; mekâna telefon cebindeyken varıp uygulamayı
  /// orada açan kişi bu yüzden kaçırılmasın diye uygulama öne gelince çağrılır.
  Future<void> checkNow() async {
    if (_positionSubscription == null) return;
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(const Duration(seconds: 10));
      if (_positionSubscription == null) return;
      await _onPosition(pos, force: true);
    } catch (e) {
      debugPrint("⚠️ checkNow konum alınamadı: $e");
    }
  }

  Future<void> _onPosition(Position position, {bool force = false}) async {
    {
      // Sahte konum uygulamasından gelen konumla "buradaydım" yazılmaz.
      // Android bunu kendisi bildirir (iOS'ta hep false). Kararlı birini
      // durdurmaz; evinden ziyaret işaretlemeyi kolay olmaktan çıkarır.
      if (position.isMocked) {
        debugPrint("🚫 Sahte konum: ziyaret denetimi atlandı");
        activeMarkers.clear();
        return;
      }
      final now = DateTime.now();
      if (!force && now.difference(_lastTriggerTime) < throttleDuration) {
        return;
      }
      _lastTriggerTime = now;

      final stillInside = <int>{};

      for (final loc in locations) {
        final lat = (loc['latitude'] as num?)?.toDouble();
        final lng = (loc['longitude'] as num?)?.toDouble();
        final rawId = loc['id'];
        if (lat == null || lng == null || rawId == null) continue;

        final int? coordId =
            rawId is int ? rawId : int.tryParse(rawId.toString());
        if (coordId == null) continue;

        // Kaba mesafe filtresi: 1 km'den uzak lokasyonlar için
        // Geolocator.distanceBetween çağrısı yapılmaz → CPU tasarrufu
        final latDiff = (position.latitude - lat).abs();
        final lngDiff = (position.longitude - lng).abs();
        if (latDiff > 0.01 || lngDiff > 0.01) continue; // ~1.1 km

        // type_id=71 user_coord → otomatik tetikleme yok
        if (userCoordIds.contains(coordId)) continue;

        final distance = Geolocator.distanceBetween(
          position.latitude,
          position.longitude,
          lat,
          lng,
        );

        if (distance < triggerDistance) {
          stillInside.add(coordId);

          if (!activeMarkers.contains(coordId)) {
            activeMarkers.add(coordId);
            debugPrint(
                "✅ Marker'a ulaşıldı: $coordId | ${distance.toStringAsFixed(1)} m");

            try {
              if (onUserNearCoordinate != null) {
                await onUserNearCoordinate!(coordId, context);
              } else {
                await ApiProvider().markVisited(coordId: coordId);
              }
            } catch (e) {
              debugPrint("❌ markVisited hata: $e");
            }
          }
        }
      }

      final exited = activeMarkers.difference(stillInside);
      for (final exitedId in exited) {
        debugPrint("🚶 Marker'dan çıkıldı: $exitedId");
      }

      activeMarkers
        ..clear()
        ..addAll(stillInside);
    }
  }

  static Future<bool> isNear({
    required double targetLat,
    required double targetLng,
    double maxDistance = 50.0,
  }) async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(const Duration(seconds: 5));

      final dist = Geolocator.distanceBetween(
        pos.latitude,
        pos.longitude,
        targetLat,
        targetLng,
      );

      debugPrint('📏 isNear: ${dist.toStringAsFixed(1)}m / limit=$maxDistance');
      return dist <= maxDistance;
    } catch (e) {
      debugPrint('❌ isNear konum hatası: $e');
      return false;
    }
  }

  void stop() {
    _positionSubscription?.cancel();
    _positionSubscription = null;
    debugPrint("⛔️ CoordRangeListener durduruldu.");
  }
}
