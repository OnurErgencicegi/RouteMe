import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';

class CoordRangeListener {
  final Set<Marker> markers;
  final BuildContext context;
  final double triggerDistance;
  final Future<void> Function(int coordId, BuildContext context)? onUserNearCoordinate;

  final Set<int> activeMarkers = {};
  StreamSubscription<Position>? _positionSubscription;

  /// ⏱️ Debounce süresi ayarı
  final Duration throttleDuration;
  DateTime _lastTriggerTime = DateTime.fromMillisecondsSinceEpoch(0);

  CoordRangeListener({
    required this.markers,
    required this.context,
    this.triggerDistance = 50.0,
    this.throttleDuration = const Duration(seconds: 3),
    this.onUserNearCoordinate,
  });

  void start() {
    if (_positionSubscription != null) {
      debugPrint("⚠️ Listener already running.");
      return;
    }
    debugPrint("location listener starting...🔴🔴🔴");

    final positionStream = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 50, // Daha sık konum al
      ),
    );

    _positionSubscription = positionStream.listen((position) async {
      final now = DateTime.now();
      if (now.difference(_lastTriggerTime) < throttleDuration) return;
      _lastTriggerTime = now;

      final newlyEntered = <int>{};
      final stillInside = <int>{};

      for (var marker in markers) {
        final distance = Geolocator.distanceBetween(
          position.latitude,
          position.longitude,
          marker.position.latitude,
          marker.position.longitude,
        );

        // Yalnızca 1000 metre (1 km) içindeki marker’ları değerlendir
        if (distance > 1000) continue;

        final parts = marker.markerId.value.split('_');
        final idStr = parts.length > 1 ? parts[1] : '';
        int? coordId = int.tryParse(idStr);

        if (coordId == null) continue;

        if (distance < triggerDistance) {
          stillInside.add(coordId);
          if (!activeMarkers.contains(coordId)) {
            activeMarkers.add(coordId);
            newlyEntered.add(coordId);
            debugPrint("✅ You arrived marker: $coordId | distance: ${distance.toStringAsFixed(1)} m");

            try {
              if (onUserNearCoordinate != null) {
                await onUserNearCoordinate!(coordId, context);
              } else {
                await ApiProvider().markVisited(coordId: coordId);
              }
            } catch (e) {
              debugPrint("❌ markVisited failed: $e");
            }
          }
        }
      }

      final exited = activeMarkers.difference(stillInside);
      for (var exitedId in exited) {
        debugPrint("🚶 You're out of marker: $exitedId");
      }

      activeMarkers
        ..clear()
        ..addAll(stillInside);
    });
  }

  void stop() {
    _positionSubscription?.cancel();
    _positionSubscription = null;
    debugPrint("⛔️ Location listener has stopped.");
  }
}
