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
          marker: _clusterMarker(item, onClusterTap),
          order: -1,
        ));
      } else {
        built.add(_singleMarker(
          clusterer,
          item,
          zoom,
          res.clustered,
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
    ClusterTapCallback onClusterTap,
  ) {
    final double size = _clusterSize(item.count);
    return Marker(
      key: ValueKey<String>('k${item.index}'),
      point: LatLng(item.lat, item.lng),
      width: size,
      height: size,
      alignment: Alignment.center,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onClusterTap(item),
        child: _Appear(
          child: ClusterBubble(
            count: item.count,
            size: size,
            hasMustSee: item.hasMustSee,
          ),
        ),
      ),
    );
  }

  ({Marker marker, int order}) _singleMarker(
    MarkerClusterer clusterer,
    ClusterItem item,
    double zoom,
    bool clustered,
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
    // Küme modunda tek kalan yer zaten çevresinden ayrık: minik noktaya
    // düşürülmez, her zaman tanınır bir pin olarak çizilir.
    final MarkerTier tier = clustered && decision.tier == MarkerTier.micro
        ? MarkerTier.standard
        : decision.tier;

    final double size = _canvasSize(tier);
    final Widget markerWidget = MicroMarkerPainter.get(
      status,
      tier,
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
        child: _Appear(child: markerWidget),
      ),
    );
    return (marker: marker, order: _tierOrder(tier));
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
    if (count < 10) return 36;
    if (count < 100) return 42;
    if (count < 1000) return 48;
    return 54;
  }

  static int _parseInt(dynamic v, {int fallback = 0}) {
    if (v == null) return fallback;
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }
}

/// Yeni beliren pin/balon kısa bir büyüme ve belirmeyle gelir; anahtarı aynı
/// kalan (yerinde duran) öğe yeniden oynamaz. Zoom seviyesi değişirken pinlerin
/// "yanıp sönmesi" yerine yumuşak bir geçiş olur.
class _Appear extends StatelessWidget {
  final Widget child;
  const _Appear({required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (_, double t, Widget? c) => Opacity(
        opacity: t,
        child: Transform.scale(scale: 0.7 + 0.3 * t, child: c),
      ),
    );
  }
}

/// Küme balonu: beyaz çerçeveli tek renk (uygulamanın teal'i) daire ve sayı.
/// İçinde must-see yer varsa sağ üstte küçük altın nokta.
/// Bulanık gölge yok: harita kaydırılırken yüzlerce balonda pahalıydı; gölge
/// hissi koyu, yarı saydam ince bir dış halkayla verilir.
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
  static const Color _teal = Color(0xFF2BAE9A);

  static String labelFor(int n) {
    if (n < 1000) return '$n';
    final String s = (n / 1000).toStringAsFixed(1);
    return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s}K';
  }

  /// Eski çağrılar için: artık tek renk.
  static Color colorFor(int n) => _teal;

  @override
  Widget build(BuildContext context) {
    final double dot = size * 0.26;
    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // ince koyu halka = gölge
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black.withOpacity(0.10),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(1.5),
              child: Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: _teal,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    labelFor(count),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: size * 0.34,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ),
            if (hasMustSee)
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  width: dot,
                  height: dot,
                  decoration: BoxDecoration(
                    color: _gold,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
