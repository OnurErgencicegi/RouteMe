// 📁 lib/map+directions/map/load_route.dart
//
// DEĞİŞİKLİKLER:
//   • TomTomCityResolver.getCityIdFromGps() kaldırıldı → globalCityId kullanılıyor.
//   • GPS isteği sadece mevcut konum marker'ı için yapılıyor (tek çağrı).
//   • GPS + API isteği artık paralel çalışıyor (Future.wait).

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart' show Polyline, Marker;
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;

import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/directions_service/route_polylines.dart';
import 'package:routeappyeni/map+directions/map/marker_helper.dart';
import 'package:routeappyeni/map+directions/map/current_location_layer.dart';

Future<void> loadRoute({
  required int routeId,
  required ApiProvider apiProvider,
  required dynamic googleMapController,
  Set<int> wishlistIds = const {},
  required Function(
    List<LatLng> routeCoords,
    List<Map<String, dynamic>> orderedCoords,
    List<Polyline> walkPolylines,
    List<Polyline> carPolylines,
    List<Marker> markers,
    String routeName,
    String? creatorPfpUrl,
    String? creatorNickname,
  ) onRouteLoaded,
  required VoidCallback onError,
  required Function(Map<String, dynamic>) onMarkerClick,
}) async {
  try {
    // ── 1. GPS izni kontrolü ─────────────────────────────────────────────────
    bool locationAllowed = false;
    try {
      final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (serviceEnabled) {
        LocationPermission permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        locationAllowed = permission != LocationPermission.denied &&
            permission != LocationPermission.deniedForever;
      }
    } catch (e) {
      debugPrint('⚠️ loadRoute: GPS izin kontrolü hatası → $e');
    }

    // ── 2. GPS pozisyonu + API isteği PARALEL ────────────────────────────────
    // globalCityId uygulama açılışında zaten set edilmiş durumda.
    // TomTomCityResolver tekrar çağrılmıyor — gereksiz HTTP + GPS yükü ortadan kalktı.
    final int? gpsCityId = globalCityId;

    final Future<Position?> positionFuture =
        locationAllowed ? _quickPosition() : Future<Position?>.value(null);

    // Ortak istemci: bağlantı yeniden kullanılır, zaman aşımı ve token
    // yenileme var (eskiden zaman aşımı olmayan tek seferlik http.get idi).
    final Future<http.Response> apiFuture = apiProvider
        .authorizedGet(apiProvider.getPlayRouteUri(routeId: routeId));

    // GPS ve API aynı anda çalışır, ikisi de bitince devam edilir
    final results = await Future.wait([positionFuture, apiFuture]);
    final Position? position = results[0] as Position?;
    final http.Response response = results[1] as http.Response;

    debugPrint('📍 loadRoute: gpsCityId=$gpsCityId, position=$position');

    // ── 3. API yanıtı kontrolü ───────────────────────────────────────────────
    if (response.statusCode != 200) {
      debugPrint('❌ loadRoute HTTP ${response.statusCode}');
      return onError();
    }

    final data = json.decode(response.body);

    // ── 4. Cache + şehir + rota adı + creator ───────────────────────────────
    final List<dynamic>? cachedWalk = data['polylines_walk'] as List?;
    final List<dynamic>? cachedCar = data['polylines_car'] as List?;
    final bool hasCachedWalk = cachedWalk != null && cachedWalk.isNotEmpty;
    final bool hasCachedCar = cachedCar != null && cachedCar.isNotEmpty;
    final int? routeCityId = data['route_city_id'] as int?;

    final String routeName =
        (data['route_name'] as String? ?? '').trim().isNotEmpty
            ? data['route_name'] as String
            : 'Rota';

    final String? creatorPfpUrl =
        (data['creator_pfp_url'] as String?)?.trim().isNotEmpty == true
            ? data['creator_pfp_url'] as String
            : null;
    final String? creatorNickname =
        (data['creator_nickname'] as String?)?.trim().isNotEmpty == true
            ? data['creator_nickname'] as String
            : null;

    debugPrint(
        '👤 loadRoute: creator=$creatorNickname pfp=${creatorPfpUrl != null}');

    final bool cityMatch = position != null &&
        gpsCityId != null &&
        routeCityId != null &&
        gpsCityId == routeCityId;

    debugPrint('📦 Cache: walk=$hasCachedWalk car=$hasCachedCar | '
        'cityMatch=$cityMatch (gps=$gpsCityId route=$routeCityId)');

    // ── 5. Koordinat listesi ─────────────────────────────────────────────────
    List<Map<String, dynamic>> orderedCoords =
        List<Map<String, dynamic>>.from(data['ordered_coords']);
    orderedCoords.sort((a, b) => a['order'].compareTo(b['order']));

    final List<Map<String, dynamic>> normalizedCoords = orderedCoords
        .map((c) => {...c, 'id': c['id'] ?? c['coord_id']})
        .toList();

    // ── 6. Mevcut konum entry ────────────────────────────────────────────────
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

    // ── 7. LatLng listesi ────────────────────────────────────────────────────
    final List<LatLng> routeCoordinates = normalizedCoords
        .map((c) => LatLng(
              (c['latitude'] as num).toDouble(),
              (c['longitude'] as num).toDouble(),
            ))
        .toList();

    // ── 8. Polyline stratejisi ───────────────────────────────────────────────
    late List<Polyline> walkPolylines;
    late List<Polyline> carPolylines;

    if (!cityMatch) {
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
      final userToFirst = [routeCoordinates[0], routeCoordinates[1]];
      final polyResults = await Future.wait([
        _quickPolylines(userToFirst, 'walking'),
        _quickPolylines(userToFirst, 'driving'),
        _decodePolylines(cachedWalk!, 'walking'),
        _decodePolylines(cachedCar!, 'driving'),
      ]);
      walkPolylines =
          _mergePolylines(polyResults[0], polyResults[2], 'walking');
      carPolylines = _mergePolylines(polyResults[1], polyResults[3], 'driving');
    } else {
      final computed = await Future.wait([
        RoutePolylines.createPolylines(routeCoordinates, 'walking'),
        RoutePolylines.createPolylines(routeCoordinates, 'driving'),
      ]);
      walkPolylines = computed[0];
      carPolylines = computed[1];
    }

    // ── 9. Marker'lar ────────────────────────────────────────────────────────
    final regularCoords = normalizedCoords
        .where((c) => c['is_current_location'] != true)
        .toList();

    final List<Marker> regularMarkers = MarkerHelper.createMarkers(
      regularCoords,
      const [],
      onMarkerClick,
      (fn) => fn(),
      const {},
      wishlistIds: wishlistIds,
      forceVisible: true,
    );

    // Mevcut konum artık haritanın canlı konum katmanında (CurrentLocationLayer)
    // gösteriliyor; burada ikinci, sabit bir nokta çizilmiyor.
    // Her işaretin köşesine durak numarası eklenir; numara, işaretin
    // noktasıyla eşleşen durağın sırasından gelir.
    final allMarkers = regularMarkers.map((m) {
      final n = regularCoords.indexWhere((c) =>
              (c['latitude'] as num).toDouble() == m.point.latitude &&
              (c['longitude'] as num).toDouble() == m.point.longitude) +
          1;
      if (n == 0) return m;
      return Marker(
        point: m.point,
        width: m.width,
        height: m.height,
        alignment: m.alignment,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(child: m.child),
            Positioned(
              top: -4,
              right: -4,
              child: IgnorePointer(
                child: Container(
                  constraints:
                      const BoxConstraints(minWidth: 20, minHeight: 20),
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C1C1C),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: Text(
                    '$n',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }).toList();

    onRouteLoaded(
      routeCoordinates,
      normalizedCoords,
      walkPolylines,
      carPolylines,
      allMarkers,
      routeName,
      creatorPfpUrl,
      creatorNickname,
    );
  } catch (e) {
    debugPrint('❌ loadRoute error: $e');
    onError();
  }
}

// ── Helpers ──────────────────────────────────────────────────────────────────

Future<List<Polyline>> _decodePolylines(List<dynamic> raw, String mode) async {
  final pts = raw
      .map((p) => LatLng(
            (p['lat'] as num).toDouble(),
            (p['lng'] as num).toDouble(),
          ))
      .toList();
  return RoutePolylines.createPolylines(pts, mode, skipTomTom: true);
}

List<Polyline> _mergePolylines(
  List<Polyline> userSegment,
  List<Polyline> mainSegment,
  String mode,
) {
  final userPts = userSegment.isEmpty ? <LatLng>[] : userSegment.first.points;
  final mainPts = mainSegment.isEmpty ? <LatLng>[] : mainSegment.first.points;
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

/// Konum: önce son bilinen (anında), yoksa en fazla 4 sn bekleyen taze konum.
/// Eski kod catchError'da yanlış tür döndürüyordu; GPS zaman aşımına uğrayınca
/// bütün rota yüklemesi "Rota yüklenirken hata oluştu" ile düşüyordu.
Future<Position?> _quickPosition() async {
  try {
    final Position? known = CurrentLocationLayer.lastPosition ??
        await Geolocator.getLastKnownPosition();
    if (known != null) return known;
    return await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    ).timeout(const Duration(seconds: 4));
  } catch (e) {
    debugPrint('⚠️ loadRoute: GPS pozisyonu alınamadı → $e');
    return null;
  }
}

/// Kullanıcıdan ilk durağa kısa parça: TomTom 4 sn içinde dönmezse düz çizgi.
/// Kayıtlı rota çizgisi hazırken rota bu parça yüzünden bekletilmez.
Future<List<Polyline>> _quickPolylines(List<LatLng> pts, String mode) =>
    RoutePolylines.createPolylines(pts, mode).timeout(
      const Duration(seconds: 4),
      onTimeout: () =>
          RoutePolylines.createPolylines(pts, mode, skipTomTom: true),
    );
