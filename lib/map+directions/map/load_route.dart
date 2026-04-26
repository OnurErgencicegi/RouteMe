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

const _teal = Color(0xFF2BAE9A);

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

    Future<Position?> positionFuture = locationAllowed
        ? Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.high,
          ).timeout(const Duration(seconds: 6)).catchError((e) {
            debugPrint('⚠️ loadRoute: GPS pozisyonu alınamadı → $e');
            return Future<Position?>.value(null);
          })
        : Future.value(null);

    Future<http.Response> apiFuture = () async {
      final String token = await apiProvider.getToken();
      final Uri uri = apiProvider.getPlayRouteUri(routeId: routeId);
      return http.get(uri, headers: {'Authorization': 'Bearer $token'});
    }();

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
        RoutePolylines.createPolylines(userToFirst, 'walking'),
        RoutePolylines.createPolylines(userToFirst, 'driving'),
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

    final List<Marker> currentLocationMarkers = normalizedCoords
        .where((c) => c['is_current_location'] == true)
        .map((c) => Marker(
              point: LatLng(
                (c['latitude'] as num).toDouble(),
                (c['longitude'] as num).toDouble(),
              ),
              width: 88,
              height: 88,
              alignment: Alignment.center,
              child: const IgnorePointer(
                child: _CurrentLocationMarker(),
              ),
            ))
        .toList();

    final allMarkers = [...currentLocationMarkers, ...regularMarkers];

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

// ─────────────────────────────────────────────────────────────────────────────
// Mevcut Konum Marker
// ─────────────────────────────────────────────────────────────────────────────

class _CurrentLocationMarker extends StatefulWidget {
  const _CurrentLocationMarker();

  @override
  State<_CurrentLocationMarker> createState() => _CurrentLocationMarkerState();
}

class _CurrentLocationMarkerState extends State<_CurrentLocationMarker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _pulse = Tween<double>(begin: 0.85, end: 1.15).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _pulse,
          builder: (_, __) => Stack(
            alignment: Alignment.center,
            children: [
              Transform.scale(
                scale: _pulse.value,
                child: Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _teal.withOpacity(0.18),
                    border:
                        Border.all(color: _teal.withOpacity(0.35), width: 1.5),
                  ),
                ),
              ),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _teal,
                  boxShadow: [
                    BoxShadow(
                      color: _teal.withOpacity(0.45),
                      blurRadius: 10,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.person_pin_circle_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: _teal,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: _teal.withOpacity(0.35),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const Text(
            'Sen buradasınız',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: 0.1,
            ),
          ),
        ),
      ],
    );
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
