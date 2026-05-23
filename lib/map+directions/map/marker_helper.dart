// 📁 lib/map+directions/map/marker_helper.dart
//
// OPTİMİZASYON:
//   - _markerCache: aynı coord+status+tier+typeId → aynı Marker nesnesi döner
//   - MicroMarkerPainter kendi widget cache'ini yönetir, burada _widgetCache yok
//   - setStateCallback tap'ten kaldırıldı — double rebuild önlendi
//   - bounds viewport culling aktif edildi
//   - debugPrint'ler assert() ile guard'landı (release build'de çalışmaz)

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' show Marker, LatLngBounds;
import 'package:latlong2/latlong.dart' hide Path;

import 'custom_markers.dart';
import 'importance_scorer.dart';
import 'micro_marker_painter.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';

typedef OnMarkerTap = void Function(Map<String, dynamic> location);
typedef SetStateCallback = void Function(void Function());

// ── Tier sıralama & boyut ───────────────────────────────────────────────────

int _tierOrder(MarkerTier t) {
  switch (t) {
    case MarkerTier.micro:
      return 0;
    case MarkerTier.standard:
      return 1;
    case MarkerTier.featured:
      return 2;
    case MarkerTier.hero:
      return 3;
  }
}

double _canvasSize(MarkerTier t) {
  switch (t) {
    case MarkerTier.hero:
      return 100;
    case MarkerTier.featured:
      return 76;
    case MarkerTier.standard:
      return 60;
    case MarkerTier.micro:
      return 22;
  }
}

// ── MarkerHelper ────────────────────────────────────────────────────────────

class MarkerHelper {
  // Marker object cache:
  // Key: "$coordId-${status.index}-${tier.index}-$typeId"
  // Aynı key → aynı Marker referansı döner.
  // Flutter diff engine bunu "değişmedi" olarak görür, layout/paint tetiklemez.
  static final Map<String, Marker> _markerCache = {};

  /// Cache'i tamamen temizler.
  /// _clearCache() veya şehir değişiminde çağrılmalı.
  /// MicroMarkerPainter widget cache'ini de birlikte sıfırlar.
  static void clearCache() {
    _markerCache.clear();
    MicroMarkerPainter.clearCache();
  }

  // ── Ana marker oluşturucu ───────────────────────────────────────────────

  static List<Marker> createMarkers(
    List<Map<String, dynamic>> locations,
    List<Map<String, dynamic>> cachedLocations,
    OnMarkerTap onMarkerTap,
    SetStateCallback
        setStateCallback, // artık tap'te kullanılmıyor, imza korundu
    Set<int> visitedIds, {
    Set<int> wishlistIds = const {},
    double zoom = 14.0,
    bool isPeopleMode = false,
    LatLngBounds? bounds,
    bool forceVisible = false,
  }) {
    final List<Map<String, dynamic>> usedLocations =
        locations.isNotEmpty ? locations : cachedLocations;

    if (usedLocations.isEmpty) {
      assert(() {
        debugPrint('⚠️ createMarkers: liste boş');
        return true;
      }());
      return const [];
    }

    final List<({Marker marker, MarkerTier tier})> results = [];

    for (final loc in usedLocations) {
      final double? lat = _parseDouble(loc['latitude']);
      final double? lng = _parseDouble(loc['longitude']);
      if (lat == null || lng == null) continue;

      final LatLng point = LatLng(lat, lng);

      // ── Viewport culling ──────────────────────────────────────────────
      // bounds geçilmişse ekran dışı koordinatlar hiç işlenmez.
      if (bounds != null && !bounds.contains(point)) continue;

      final int coordId = _parseInt(loc['id']);
      final bool mustSee = loc['must_see'] == true;
      final double? rating = _parseDouble(loc['coord_rating']);
      final int ratingsTotal = _parseInt(loc['ratings_total']);
      final int typeId = _parseInt(loc['type_id'], fallback: 1);

      final CoordStatus status = wishlistIds.contains(coordId)
          ? CoordStatus.wishlist
          : visitedIds.contains(coordId)
              ? CoordStatus.visited
              : CoordStatus.unvisited;

      final double score = ImportanceScorer.calculate(
        coordRating: rating,
        mustSee: mustSee,
        ratingsTotal: ratingsTotal,
      );

      final MarkerRenderDecision decision = ImportanceScorer.decide(
        score: score,
        mustSee: mustSee,
        zoom: zoom,
        forceHero: isPeopleMode || status == CoordStatus.wishlist,
        forceVisible: forceVisible,
      );

      // importance_scorer visible:false döndürdüğünde atla
      if (!decision.visible) continue;

      final double size = _canvasSize(decision.tier);

      // ── Marker object cache ─────────────────────────────────────────
      // Aynı coord, aynı görsel durum → cache'ten döner, yeni nesne yaratılmaz.
      final String cacheKey =
          '$coordId-${status.index}-${decision.tier.index}-$typeId';

      final Marker? cached = _markerCache[cacheKey];
      if (cached != null) {
        results.add((marker: cached, tier: decision.tier));
        continue;
      }

      // ── Widget: MicroMarkerPainter kendi cache'ini halleder ─────────
      final Widget markerWidget = MicroMarkerPainter.get(
        status,
        decision.tier,
        typeId: typeId,
        score: score,
      );

      // ── Tap: setStateCallback KALDIRILDI ────────────────────────────
      // Önceden: setStateCallback(() => onMarkerTap(loc))  → 2x rebuild
      // Şimdi:   onMarkerTap(loc)                          → 1x rebuild
      // _handleMarkerTap zaten kendi setState'ini içeriyor.
      final marker = Marker(
        point: point,
        width: size,
        height: size,
        alignment: Alignment.center,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            assert(() {
              debugPrint(
                '🟡 ${loc['name']} | $status | tier=${decision.tier.name} | '
                'score=${score.toStringAsFixed(1)} | people=$isPeopleMode',
              );
              return true;
            }());
            onMarkerTap(loc);
          },
          child: markerWidget,
        ),
      );

      _markerCache[cacheKey] = marker;
      results.add((marker: marker, tier: decision.tier));
    }

    // Tier sıralaması: micro en altta, hero en üstte render edilir
    results.sort((a, b) => _tierOrder(a.tier).compareTo(_tierOrder(b.tier)));

    final markers = results.map((r) => r.marker).toList();

    assert(() {
      debugPrint(
        '✅ createMarkers: ${markers.length}/${usedLocations.length} '
        '(zoom=$zoom | people=$isPeopleMode | '
        'culled=${bounds != null} | forceVisible=$forceVisible)',
      );
      return true;
    }());

    return markers;
  }

  // ── Activity marker'ları ──────────────────────────────────────────────────

  static List<Marker> createMarkersFromActivities(
    List<ActivityModel> activities,
    SetStateCallback setStateCallback, {
    required void Function(ActivityModel activity) onMarkerTap,
    Set<int> wishlistIds = const {},
  }) {
    final List<Map<String, dynamic>> mapped = activities
        .where((a) => a.latitude != null && a.longitude != null)
        .map((a) => {
              'id': a.coordId,
              'name': a.placeName,
              'latitude': a.latitude,
              'longitude': a.longitude,
              'type_id': a.typeId,
              'must_see': false,
              'coord_rating': null,
              'ratings_total': 0,
              'raw_model': a,
            })
        .toList();

    return createMarkers(
      mapped,
      const [],
      (loc) => onMarkerTap(loc['raw_model'] as ActivityModel),
      setStateCallback,
      const {},
      wishlistIds: wishlistIds,
      zoom: 15.5,
      isPeopleMode: true,
      // Activity marker'ları viewport dışına çıksa da görünür kalsın
      bounds: null,
    );
  }

  // ── Type helpers ───────────────────────────────────────────────────────────

  static double? _parseDouble(dynamic v) {
    if (v == null) return null;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  static int _parseInt(dynamic v, {int fallback = 0}) {
    if (v == null) return fallback;
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }
}
