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

    Position position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );

    String token = await apiProvider.getToken();
    Uri uri = apiProvider.getPlayRouteUri(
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

      List<LatLng> routeCoordinates = orderedCoords
          .map((coord) => LatLng(coord['latitude'], coord['longitude']))
          .toList();

      final newPolylines = await RoutePolylines.createPolylines(
        routeCoordinates,
        isWalking ? "walking" : "driving",
      );

      // 🔥 MARKER OLUŞTURMA - DÜZELTİLDİ
      final newMarkers = MarkerHelper.createMarkers(
        orderedCoords,
        [],
        onMarkerClick,

        // 🚨 ESKİSİ: (fn) {}, -> Fonksiyonu yutuyordu!
        // ✅ YENİSİ: (fn) { fn(); } -> Gelen fonksiyonu çalıştırır!
        (fn) {
          fn();
        },

        // 🔥 Çakışma önleyici
        consumeTapEvents: true,
      );

      onRouteLoaded(routeCoordinates, orderedCoords, newPolylines, newMarkers);

      if (googleMapController != null) {
        LatLngBounds bounds = RouteBounders.getRouteBounds(routeCoordinates);
        googleMapController.animateCamera(
          CameraUpdate.newLatLngBounds(bounds, 50),
        );
      }
    } else {
      debugPrint("Failed to get route data: ${response.statusCode}");
      onError();
    }
  } catch (e) {
    debugPrint("loadRoute error: $e");
    onError();
  }
}
