// 📁 lib/map+directions/map/map_marker_engine.dart
//
// Harita ekranının "hangi pinler çizilsin" kararını verir.
//   • Noktaları MarkerClusterer ile kümeler / eler (marker_clusterer.dart)
//   • Sonucu flutter_map Marker listesine çevirir
//
// map.dart sadece: build() ile marker listesi alır, needsRebuild() ile kamera
// hareketinde yeniden hesaplamanın gerekip gerekmediğini sorar.

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' show Marker;
import 'package:latlong2/latlong.dart' hide Path;

import 'custom_markers.dart';
import 'importance_scorer.dart';
import 'marker_clusterer.dart';
import 'marker_helper.dart' show OnMarkerTap, SetStateCallback;
import 'micro_marker_painter.dart';

typedef ClusterTapCallback = void Function(ClusterItem cluster);

class MapMarkerEngine {
  MarkerClusterer? _clusterer;
  List<Map<String, dynamic>>? _sourceRef;
  int _sourceLen = -1;
  bool _sourceMustSee = false;
  int _sourceExcludeHash = 0;
  ClusterQueryResult? _last;

  /// Şehir değişince / önbellek temizlenince bellek ve durum sıfırlanır.
  void reset() {
    _clusterer = null;
    _sourceRef = null;
    _sourceLen = -1;
    _last = null;
  }

  /// Kamera [view]/[zoom] için son hesaplanan sonuç artık yetersizse true.
  bool needsRebuild(GeoBounds view, double zoom) {
    final ClusterQueryResult? last = _last;
    return last == null || !last.covers(view, zoom);
  }

  /// [source] listesinden, [view] görünür alanı için marker listesi üretir.
  /// Küme marker'ları altta, tek pinler üstte (düşük önemden yükseğe) sıralanır.
  List<Marker> build({
    required List<Map<String, dynamic>> source,
    required bool mustSeeOnly,
    required Set<int> excludeIds,
    required Set<int> visitedIds,
    required GeoBounds view,
    required double zoom,
    required OnMarkerTap onMarkerTap,
    required SetStateCallback setStateCallback,
    required ClusterTapCallback onClusterTap,
  }) {
    final MarkerClusterer clusterer =
        _clustererFor(source, mustSeeOnly, excludeIds);
    final ClusterQueryResult res = clusterer.query(view, zoom);
    _last = res;

    final List<({Marker marker, int order})> built =
        <({Marker marker, int order})>[];

    for (final ClusterItem item in res.items) {
      if (item.isCluster) {
        built.add((
          marker: _clusterMarker(item, res.stateKey, onClusterTap),
          order: -1,
        ));
      } else {
        built.add(_singleMarker(
          clusterer,
          item,
          zoom,
          visitedIds,
          onMarkerTap,
          setStateCallback,
        ));
      }
    }

    built.sort((a, b) => a.order.compareTo(b.order));
    return built.map((e) => e.marker).toList();
  }

  // ── İç ──────────────────────────────────────────────────────────────────

  MarkerClusterer _clustererFor(
    List<Map<String, dynamic>> source,
    bool mustSeeOnly,
    Set<int> excludeIds,
  ) {
    final int excludeHash =
        excludeIds.isEmpty ? 0 : Object.hashAllUnordered(excludeIds);
    final MarkerClusterer? current = _clusterer;
    if (current != null &&
        identical(source, _sourceRef) &&
        source.length == _sourceLen &&
        mustSeeOnly == _sourceMustSee &&
        excludeHash == _sourceExcludeHash) {
      return current;
    }
    final MarkerClusterer fresh = MarkerClusterer(
      source,
      mustSeeOnly: mustSeeOnly,
      excludeIds: excludeIds,
    );
    _clusterer = fresh;
    _sourceRef = source;
    _sourceLen = source.length;
    _sourceMustSee = mustSeeOnly;
    _sourceExcludeHash = excludeHash;
    _last = null;
    return fresh;
  }

  Marker _clusterMarker(
    ClusterItem item,
    int stateKey,
    ClusterTapCallback onClusterTap,
  ) {
    final double size = _clusterSize(item.count);
    return Marker(
      key: ValueKey<String>('k${stateKey}_${item.index}'),
      point: LatLng(item.lat, item.lng),
      width: size,
      height: size,
      alignment: Alignment.center,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onClusterTap(item),
        child: ClusterBubble(
          count: item.count,
          size: size,
          hasMustSee: item.hasMustSee,
        ),
      ),
    );
  }

  ({Marker marker, int order}) _singleMarker(
    MarkerClusterer clusterer,
    ClusterItem item,
    double zoom,
    Set<int> visitedIds,
    OnMarkerTap onMarkerTap,
    SetStateCallback setStateCallback,
  ) {
    final Map<String, dynamic> loc = clusterer.locationAt(item.index);
    final double score = clusterer.scoreAt(item.index);
    final bool mustSee = clusterer.mustSeeAt(item.index);
    final int coordId = _parseInt(loc['id']);
    final int typeId = _parseInt(loc['type_id'], fallback: 1);

    final CoordStatus status = visitedIds.contains(coordId)
        ? CoordStatus.visited
        : CoordStatus.unvisited;

    final MarkerRenderDecision decision = ImportanceScorer.decide(
      score: score,
      mustSee: mustSee,
      zoom: zoom,
    );

    final double size = _canvasSize(decision.tier);
    final Widget markerWidget = MicroMarkerPainter.get(
      status,
      decision.tier,
      typeId: typeId,
      score: score,
    );

    final Marker marker = Marker(
      key: ValueKey<String>('s${item.index}'),
      point: LatLng(item.lat, item.lng),
      width: size,
      height: size,
      alignment: Alignment.center,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setStateCallback(() => onMarkerTap(loc)),
        child: markerWidget,
      ),
    );
    return (marker: marker, order: _tierOrder(decision.tier));
  }

  static int _tierOrder(MarkerTier t) {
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

  static double _canvasSize(MarkerTier t) {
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

  /// MarkerClusterer.clusterRadiusPx (64) altında kalır → balonlar üst üste binmez.
  static double _clusterSize(int count) {
    if (count < 10) return 38;
    if (count < 100) return 44;
    if (count < 1000) return 50;
    return 56;
  }

  static int _parseInt(dynamic v, {int fallback = 0}) {
    if (v == null) return fallback;
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }
}

/// Küme balonu: yumuşak bir hale içinde dolu daire ve nokta sayısı.
/// Renk sayıyla koyulaşır; içinde must-see yer varsa halenin kenarı altın rengi.
/// Bulanık gölge (BoxShadow blur) yok: harita kaydırılırken her karede yeniden
/// çizilen yüzlerce balonda pahalıydı. RepaintBoundary ile çizim bir kez yapılır.
class ClusterBubble extends StatelessWidget {
  final int count;
  final double size;
  final bool hasMustSee;

  const ClusterBubble({
    super.key,
    required this.count,
    required this.size,
    required this.hasMustSee,
  });

  static const Color _gold = Color(0xFFF6C344);

  static String labelFor(int n) {
    if (n < 1000) return '$n';
    final String s = (n / 1000).toStringAsFixed(1);
    return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s}K';
  }

  static Color colorFor(int n) {
    if (n < 10) return const Color(0xFF38A3A5);
    if (n < 100) return const Color(0xFF2C7A7B);
    if (n < 1000) return const Color(0xFF22615F);
    return const Color(0xFF1B4D4B);
  }

  @override
  Widget build(BuildContext context) {
    final Color c = colorFor(count);
    final double inner = size * 0.72;
    return RepaintBoundary(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.withOpacity(0.22),
          shape: BoxShape.circle,
          border: hasMustSee ? Border.all(color: _gold, width: 2) : null,
        ),
        child: Container(
          width: inner,
          height: inner,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
            color: c,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              labelFor(count),
              style: TextStyle(
                color: Colors.white,
                fontSize: inner * 0.42,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
