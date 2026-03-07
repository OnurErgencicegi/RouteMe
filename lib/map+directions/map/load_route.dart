// 📁 lib/map+directions/map/load_route.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/map+directions/directions_service/route_polylines.dart';
import 'package:routeappyeni/map+directions/directions_service/route_bounders.dart';
import 'package:routeappyeni/map+directions/map/marker_helper.dart';

Future<void> loadRoute({
  required int routeId,
  required bool isWalking,
  required GoogleMapController? googleMapController,
  required ApiProvider apiProvider,
  required Function(
    List<LatLng>,
    List<Map<String, dynamic>>,
    Set<Polyline>,
    Set<Marker>,
  ) onRouteLoaded,
  required VoidCallback onError,
  required Function(Map<String, dynamic>) onMarkerClick,
}) async {
  try {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return onError();

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return onError();
    }
    if (permission == LocationPermission.deniedForever) return onError();

    final Position position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );

    final String token = await apiProvider.getToken();
    final Uri uri = apiProvider.getPlayRouteUri(
      routeId: routeId,
      currentLat: position.latitude,
      currentLng: position.longitude,
    );

    final response =
        await http.get(uri, headers: {'Authorization': 'Bearer $token'});

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      List<Map<String, dynamic>> orderedCoords =
          List<Map<String, dynamic>>.from(data['ordered_coords']);
      orderedCoords.sort((a, b) => a['order'].compareTo(b['order']));

      final List<LatLng> routeCoordinates = orderedCoords
          .map((c) => LatLng(c['latitude'], c['longitude']))
          .toList();

      final Set<Polyline> newPolylines = await RoutePolylines.createPolylines(
        routeCoordinates,
        isWalking ? "walking" : "driving",
      );

      // ✅ Artık async — await gerekiyor.
      // Rota marker'larında visited kontrolü yok → visitedIds = const {}
      final Set<Marker> newMarkers = await MarkerHelper.createMarkers(
        orderedCoords,
        const [], // cachedLocations yok
        onMarkerClick,
        (fn) {
          fn();
        }, // setState yerine direkt çalıştır
        const {}, // visitedIds — rota marker'ları renksiz (unvisited default)
        consumeTapEvents: true,
      );

      onRouteLoaded(routeCoordinates, orderedCoords, newPolylines, newMarkers);

      if (googleMapController != null) {
        final LatLngBounds bounds =
            RouteBounders.getRouteBounds(routeCoordinates);
        googleMapController.animateCamera(
          CameraUpdate.newLatLngBounds(bounds, 50),
        );
      }
    } else {
      debugPrint("❌ loadRoute HTTP ${response.statusCode}");
      onError();
    }
  } catch (e) {
    debugPrint("❌ loadRoute error: $e");
    onError();
  }
}
