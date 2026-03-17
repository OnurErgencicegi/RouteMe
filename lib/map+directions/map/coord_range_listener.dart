// 📁 lib/map+directions/map/coord_range_listener.dart
//
// google_maps_flutter TAMAMEN KALDIRILDI
//   Set<Marker> markers       → List<Map<String, dynamic>> locations
//   marker.position.lat/lng   → loc['latitude'] / loc['longitude']
//   marker.markerId.value     → loc['id']

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';

class CoordRangeListener {
  /// google_maps Marker yerine doğrudan koordinat listesi kullanılıyor.
  /// Her eleman en az {'id': int, 'latitude': num, 'longitude': num} içermeli.
  final List<Map<String, dynamic>> locations;

  final BuildContext context;
  final double triggerDistance;
  final Future<void> Function(int coordId, BuildContext context)?
      onUserNearCoordinate;

  /// type_id = 71 olan user_coord id'leri.
  final Set<int> userCoordIds;

  final Set<int> activeMarkers = {};
  StreamSubscription<Position>? _positionSubscription;

  final Duration throttleDuration;
  DateTime _lastTriggerTime = DateTime.fromMillisecondsSinceEpoch(0);

  CoordRangeListener({
    // Eski API uyumu: map.dart'ta `markers:` key'i kullanılıyordu.
    // Şimdi `locations:` olarak yeniden adlandırıldı.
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
        distanceFilter: 50,
      ),
    );

    _positionSubscription = positionStream.listen((position) async {
      final now = DateTime.now();
      if (now.difference(_lastTriggerTime) < throttleDuration) return;
      _lastTriggerTime = now;

      final stillInside = <int>{};

      for (final loc in locations) {
        final lat = (loc['latitude'] as num?)?.toDouble();
        final lng = (loc['longitude'] as num?)?.toDouble();
        final dynamic rawId = loc['id'];
        if (lat == null || lng == null || rawId == null) continue;

        final int? coordId =
            rawId is int ? rawId : int.tryParse(rawId.toString());
        if (coordId == null) continue;

        final distance = Geolocator.distanceBetween(
          position.latitude,
          position.longitude,
          lat,
          lng,
        );

        if (distance > 1000) continue;

        // type_id=71 user_coord'ları için otomatik tetikleme yok
        if (userCoordIds.contains(coordId)) continue;

        if (distance < triggerDistance) {
          stillInside.add(coordId);

          if (!activeMarkers.contains(coordId)) {
            activeMarkers.add(coordId);
            debugPrint(
                "✅ Marker'a ulaşıldı: $coordId | mesafe: ${distance.toStringAsFixed(1)} m");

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
    });
  }

  /// Verilen lat/lng'nin triggerDistance içinde olup olmadığını kontrol eder.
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

      debugPrint(
          '📏 isNear: mesafe=${dist.toStringAsFixed(1)}m, limit=$maxDistance');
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
