// 📁 lib/map+directions/map/load_route.dart
//
// Polyline stratejisi:
//   Farklı şehir → DB cache direkt kullanılır (0 TomTom isteği)
//   Aynı şehir + cache var → sadece user→coord[0] segmenti TomTom'dan (2 istek),
//                             cache ile birleştirilir
//   Aynı şehir + cache yok → tüm rota (user dahil) TomTom'dan (2 istek)

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart' show Polyline, Marker;
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;

import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/map+directions/directions_service/route_polylines.dart';
import 'package:routeappyeni/map+directions/directions_service/tomtom_city_resolver.dart';
import 'package:routeappyeni/map+directions/map/marker_helper.dart';

Future<void> loadRoute({
  required int routeId,
  required ApiProvider apiProvider,
  required dynamic googleMapController,
  required Function(
    List<LatLng> routeCoords,
    List<Map<String, dynamic>> orderedCoords,
    List<Polyline> walkPolylines,
    List<Polyline> carPolylines,
    List<Marker> markers,
  ) onRouteLoaded,
  required VoidCallback onError,
  required Function(Map<String, dynamic>) onMarkerClick,
}) async {
  try {
    // ── 1. GPS + şehir ID'sini paralel al ────────────────────────────────
    Position? position;
    int? gpsCityId;

    try {
      final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (serviceEnabled) {
        LocationPermission permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission != LocationPermission.denied &&
            permission != LocationPermission.deniedForever) {
          final results = await Future.wait([
            Geolocator.getCurrentPosition(
              desiredAccuracy: LocationAccuracy.high,
            ).timeout(const Duration(seconds: 6)),
            TomTomCityResolver.getCityIdFromGps(),
          ]);
          position = results[0] as Position?;
          gpsCityId = results[1] as int?;
        }
      }
    } catch (_) {
      debugPrint('⚠️ loadRoute: GPS alınamadı');
    }

    // ── 2. play_route API isteği ──────────────────────────────────────────
    final String token = await apiProvider.getToken();
    final Uri uri = apiProvider.getPlayRouteUri(routeId: routeId);
    final response =
        await http.get(uri, headers: {'Authorization': 'Bearer $token'});

    if (response.statusCode != 200) {
      debugPrint('❌ loadRoute HTTP ${response.statusCode}');
      return onError();
    }

    final data = json.decode(response.body);

    // ── 3. Cache ve şehir bilgisi ─────────────────────────────────────────
    final List<dynamic>? cachedWalk = data['polylines_walk'] as List?;
    final List<dynamic>? cachedCar = data['polylines_car'] as List?;
    final bool hasCachedWalk = cachedWalk != null && cachedWalk.isNotEmpty;
    final bool hasCachedCar = cachedCar != null && cachedCar.isNotEmpty;

    final int? routeCityId = data['route_city_id'] as int?;
    final bool cityMatch = position != null &&
        gpsCityId != null &&
        routeCityId != null &&
        gpsCityId == routeCityId;

    debugPrint('📦 Cache: walk=$hasCachedWalk car=$hasCachedCar | '
        'cityMatch=$cityMatch (gps=$gpsCityId route=$routeCityId)');

    // ── 4. Koordinat listesi ──────────────────────────────────────────────
    List<Map<String, dynamic>> orderedCoords =
        List<Map<String, dynamic>>.from(data['ordered_coords']);
    orderedCoords.sort((a, b) => a['order'].compareTo(b['order']));

    final List<Map<String, dynamic>> normalizedCoords = orderedCoords
        .map((c) => {...c, 'id': c['id'] ?? c['coord_id']})
        .toList();

    // ── 5. Aynı şehirdeyse user konumunu LOCAL olarak başa ekle ──────────
    if (cityMatch && position != null) {
      normalizedCoords.insert(0, {
        'is_current_location': true,
        'coord_id': -1,
        'id': -1,
        'latitude': position.latitude,
        'longitude': position.longitude,
        'name': 'Mevcut Konum',
        'imageUrl': '',
        'type_id': -1,
        'order': -1,
      });
    }

    if (normalizedCoords.isEmpty) {
      debugPrint('❌ loadRoute: koordinat listesi boş');
      return onError();
    }

    // ── 6. LatLng listesi ─────────────────────────────────────────────────
    final List<LatLng> routeCoordinates = normalizedCoords
        .map((c) => LatLng(
              (c['latitude'] as num).toDouble(),
              (c['longitude'] as num).toDouble(),
            ))
        .toList();

    // ── 7. Polyline stratejisi ────────────────────────────────────────────
    //
    // Farklı şehir:
    //   Cache varsa → direkt decode, 0 TomTom isteği
    //   Cache yoksa → tüm rota TomTom'dan (fallback, eski rotalar için)
    //
    // Aynı şehir + cache var:
    //   DB cache coord[0]→coord[n] için geçerli (user segmenti yok)
    //   Sadece user→coord[0] TomTom'dan alınır (2 istek, kısa segment)
    //   ardından cache ile birleştirilir
    //
    // Aynı şehir + cache yok:
    //   Tüm rota user dahil TomTom'dan (2 istek)
    late List<Polyline> walkPolylines;
    late List<Polyline> carPolylines;

    if (!cityMatch) {
      // ── Farklı şehir ─────────────────────────────────────────────────────
      final decoded = await Future.wait([
        hasCachedWalk
            ? _decodePolylines(cachedWalk!, 'walking')
            : RoutePolylines.createPolylines(routeCoordinates, 'walking'),
        hasCachedCar
            ? _decodePolylines(cachedCar!, 'driving')
            : RoutePolylines.createPolylines(routeCoordinates, 'driving'),
      ]);
      walkPolylines = decoded[0];
      carPolylines = decoded[1];
    } else if (hasCachedWalk && hasCachedCar) {
      // ── Aynı şehir + cache var ────────────────────────────────────────────
      // routeCoordinates[0] = user, [1] = rotanın gerçek ilk noktası
      final userToFirst = [routeCoordinates[0], routeCoordinates[1]];

      final results = await Future.wait([
        RoutePolylines.createPolylines(userToFirst, 'walking'), // user segmenti
        RoutePolylines.createPolylines(userToFirst, 'driving'),
        _decodePolylines(cachedWalk!, 'walking'), // DB cache
        _decodePolylines(cachedCar!, 'driving'),
      ]);

      walkPolylines = _mergePolylines(results[0], results[2], 'walking');
      carPolylines = _mergePolylines(results[1], results[3], 'driving');
    } else {
      // ── Aynı şehir + cache yok (eski rota) ───────────────────────────────
      final computed = await Future.wait([
        RoutePolylines.createPolylines(routeCoordinates, 'walking'),
        RoutePolylines.createPolylines(routeCoordinates, 'driving'),
      ]);
      walkPolylines = computed[0];
      carPolylines = computed[1];
    }

    // ── 8. Marker'lar ─────────────────────────────────────────────────────
    // forceVisible: true → zoom filtresini devre dışı bırakır.
    // Rota üzerindeki micro marker'lar bile score bazlı doğal tier'larında
    // görünür. Kullanıcı rotaya eklemiş, göz önünde olsun.
    final List<Marker> markers = MarkerHelper.createMarkers(
      normalizedCoords,
      const [],
      onMarkerClick,
      (fn) => fn(),
      const {},
      forceVisible: true,
    );

    onRouteLoaded(
      routeCoordinates,
      normalizedCoords,
      walkPolylines,
      carPolylines,
      markers,
    );
  } catch (e) {
    debugPrint('❌ loadRoute error: $e');
    onError();
  }
}

// ── Helpers ───────────────────────────────────────────────────────────────────

/// DB'den gelen [{lat, lng}] listesini doğrudan Polyline'a çevirir.
/// TomTom isteği ATMAZ (skipTomTom: true).
Future<List<Polyline>> _decodePolylines(List<dynamic> raw, String mode) async {
  final pts = raw
      .map((p) => LatLng(
            (p['lat'] as num).toDouble(),
            (p['lng'] as num).toDouble(),
          ))
      .toList();
  return RoutePolylines.createPolylines(pts, mode, skipTomTom: true);
}

/// User segmenti (TomTom'dan) + DB cache (coord[0]→coord[n]) birleştirir.
/// İki listedeki noktaları tek Polyline olarak döndürür.
List<Polyline> _mergePolylines(
  List<Polyline> userSegment,
  List<Polyline> mainSegment,
  String mode,
) {
  final userPts = userSegment.isEmpty ? <LatLng>[] : userSegment.first.points;
  final mainPts = mainSegment.isEmpty ? <LatLng>[] : mainSegment.first.points;

  // Birleşim noktasında (coord[0]) tekrar eden nokta oluşmaması için
  // mainPts'in ilk noktasını atla (userPts'in son noktasıyla aynı)
  final merged = [...userPts, ...mainPts.skip(1)];

  return [
    Polyline(
      points: merged,
      color:
          mode == 'walking' ? const Color(0xFF2BAE9A) : const Color(0xFF4A9CC8),
      strokeWidth: 5,
      strokeJoin: StrokeJoin.round,
      strokeCap: StrokeCap.round,
    ),
  ];
}
