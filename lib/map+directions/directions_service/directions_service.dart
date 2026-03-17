// 📁 lib/map+directions/directions_service.dart
//
// Google Directions → TomTom Routing API
// google_maps_flutter TAMAMEN KALDIRILDI
// LatLng: latlong2  |  Polyline + MapController: flutter_map

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' as fmap;
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'route_bounders.dart';
import 'route_polylines.dart';

class DirectionsService {
  fmap.MapController? _mapController;
  final List<fmap.Polyline> _polylines = [];

  List<fmap.Polyline> get polylines => _polylines;

  Future<void> loadRoute(List<LatLng> locations, String mode) async {
    if (locations.length < 2) {
      throw Exception('Rota oluşturmak için en az 2 konum gerekli.');
    }

    final apiKey = dotenv.env['TOMTOM_API_KEY'];
    if (apiKey == null || apiKey.isEmpty) {
      throw Exception(".env içinde 'TOMTOM_API_KEY' bulunamadı!");
    }

    final String tomtomMode = mode == 'walking' ? 'pedestrian' : 'car';
    final String locationStr =
        locations.map((l) => '${l.latitude},${l.longitude}').join(':');

    final Uri uri = Uri.parse(
      'https://api.tomtom.com/routing/1/calculateRoute'
      '/$locationStr/json'
      '?key=$apiKey'
      '&travelMode=$tomtomMode'
      '&routeRepresentation=polyline',
    );

    debugPrint('🌐 DirectionsService → TomTom isteği: $tomtomMode');

    final response = await http.get(uri).timeout(const Duration(seconds: 20));

    if (response.statusCode != 200) {
      throw Exception('TomTom HTTP hatası: ${response.statusCode}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final routes = data['routes'] as List?;

    if (routes == null || routes.isEmpty) {
      throw Exception('TomTom: rota bulunamadı.');
    }

    final List<LatLng> routeCoordinates = [];
    final legs = routes[0]['legs'] as List;
    for (final leg in legs) {
      for (final pt in leg['points'] as List) {
        routeCoordinates.add(LatLng(
          (pt['latitude'] as num).toDouble(),
          (pt['longitude'] as num).toDouble(),
        ));
      }
    }

    _polylines.clear();
    _polylines
        .addAll(await RoutePolylines.createPolylines(routeCoordinates, mode));

    if (_mapController != null && routeCoordinates.isNotEmpty) {
      final bounds = RouteBounders.getRouteBounds(routeCoordinates);
      _mapController!.fitCamera(
        fmap.CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(50),
        ),
      );
    }
  }

  void onMapCreated(fmap.MapController controller) {
    _mapController = controller;
  }
}
