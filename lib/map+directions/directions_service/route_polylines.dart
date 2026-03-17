// 📁 lib/map+directions/directions_service/route_polylines.dart
//
// Değişiklik: createPolylines'a skipTomTom parametresi eklendi.
// Cache'ten gelen noktalara TomTom isteği atılmaması için kullanılır.

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' as fmap;
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

class RoutePolylines {
  static String _toTomTomMode(String mode) =>
      mode == 'walking' ? 'pedestrian' : 'car';

  static Future<List<LatLng>> _getDetailedRoute(
    String mode,
    List<Map<String, dynamic>> orderedCoords,
  ) async {
    orderedCoords.sort((a, b) {
      if (a['order'] == null || b['order'] == null) return 1;
      return (a['order'] as int).compareTo(b['order'] as int);
    });

    final List<LatLng> fallback = orderedCoords
        .map((c) => LatLng(
              (c['latitude'] as num).toDouble(),
              (c['longitude'] as num).toDouble(),
            ))
        .toList();

    if (fallback.length < 2) return fallback;

    final apiKey = dotenv.env['TOMTOM_API_KEY'];
    if (apiKey == null || apiKey.isEmpty) {
      debugPrint("❌ TOMTOM_API_KEY bulunamadı");
      return fallback;
    }

    final String locs =
        fallback.map((p) => '${p.latitude},${p.longitude}').join(':');
    final Uri uri = Uri.parse(
      'https://api.tomtom.com/routing/1/calculateRoute/$locs/json'
      '?key=$apiKey&travelMode=${_toTomTomMode(mode)}&routeRepresentation=polyline',
    );

    try {
      final res = await http.get(uri).timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return fallback;
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      final routes = json['routes'] as List?;
      if (routes == null || routes.isEmpty) return fallback;
      final pts = <LatLng>[];
      for (final leg in routes[0]['legs'] as List) {
        for (final pt in leg['points'] as List) {
          pts.add(LatLng(
            (pt['latitude'] as num).toDouble(),
            (pt['longitude'] as num).toDouble(),
          ));
        }
      }
      debugPrint('✅ TomTom: ${pts.length} nokta');
      return pts.isEmpty ? fallback : pts;
    } catch (e) {
      debugPrint('❌ TomTom Routing: $e');
      return fallback;
    }
  }

  /// [skipTomTom] = true → verilen noktaları direkt polyline'a çevirir,
  /// TomTom isteği ATMAZ. DB cache'ten gelen noktalarda kullanılır.
  static Future<List<fmap.Polyline>> createPolylines(
    List<LatLng> routeCoordinates,
    String mode, {
    bool skipTomTom = false,
  }) async {
    List<LatLng> finalCoords = routeCoordinates;

    if (!skipTomTom && (mode == 'walking' || mode == 'driving')) {
      try {
        final ordered = [
          for (int i = 0; i < routeCoordinates.length; i++)
            {
              'order': i,
              'latitude': routeCoordinates[i].latitude,
              'longitude': routeCoordinates[i].longitude,
            }
        ];
        finalCoords = await _getDetailedRoute(mode, ordered);
      } catch (e) {
        debugPrint('Polyline hatası: $e');
      }
    }

    return [
      fmap.Polyline(
        points: finalCoords,
        color: mode == 'walking'
            ? const Color(0xFF2BAE9A)
            : const Color(0xFF4A9CC8),
        strokeWidth: 5,
        strokeJoin: StrokeJoin.round,
        strokeCap: StrokeCap.round,
      ),
    ];
  }
}
