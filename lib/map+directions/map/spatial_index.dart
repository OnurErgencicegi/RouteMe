// 📁 lib/map+directions/map/spatial_index.dart
//
// ── NEDEN GEREKLI ─────────────────────────────────────────────────────────
// 8000 coord × her pan/zoom = O(n) linear lat/lng bounds check
// SpatialIndex ile O(1) amortized: sadece viewport bbox'ı kaplayan grid
// hücrelerinden coord'lar döner.
//
// ── MİMARİ ────────────────────────────────────────────────────────────────
// Grid-based bucketing:
//   Dünya → cellDeg derece kare hücrelerine bölünür (default 0.05° ≈ 5km)
//   Her coord yüklenince kendi hücresine eklenir → Map<String, List<int>>
//   Viewport query: hangi hücreler bbox ile kesişiyor → o hücrelerdeki indisler
//
// ── KULLANIM ──────────────────────────────────────────────────────────────
//   final idx = SpatialIndex(locations);
//   final visible = idx.query(bounds);   // List<Map<String,dynamic>>

import 'package:flutter_map/flutter_map.dart' show LatLngBounds;
import 'package:latlong2/latlong.dart' hide Path;

class SpatialIndex {
  // Hücre boyutu — küçük = daha hassas culling, büyük = daha az bellek
  // 0.05° ≈ İstanbul'da ~4km × 5km, şehir içi kullanım için ideal
  static const double cellDeg = 0.05;

  final List<Map<String, dynamic>> _locations;

  // key: "latBucket_lngBucket", value: bu hücredeki konum indisleri
  final Map<String, List<int>> _grid = {};

  // Her coord'un önceden hesaplanmış skoru ve tier'ı
  // format: [score, tierIndex]  (double, int) — boxing overhead'i minimize eder
  final List<double> _scores;
  final List<int> _tiers; // MarkerTier.index

  SpatialIndex(this._locations)
      : _scores = List.filled(_locations.length, 0.0),
        _tiers = List.filled(_locations.length, 0) {
    _build();
  }

  // ── Build ──────────────────────────────────────────────────────────────
  void _build() {
    for (int i = 0; i < _locations.length; i++) {
      final loc = _locations[i];
      final lat = _parseDouble(loc['latitude']);
      final lng = _parseDouble(loc['longitude']);
      if (lat == null || lng == null) continue;

      final key = _cellKey(lat, lng);
      (_grid[key] ??= []).add(i);
    }
  }

  // Score + tier'ları dışarıdan set edilir (compute() isolate'ten geliyor)
  void setPrecomputedScores(List<double> scores, List<int> tiers) {
    assert(scores.length == _locations.length);
    assert(tiers.length == _locations.length);
    for (int i = 0; i < scores.length; i++) {
      _scores[i] = scores[i];
      _tiers[i] = tiers[i];
    }
  }

  // ── Viewport Query ─────────────────────────────────────────────────────
  /// [bounds] ile kesişen tüm hücrelerden koordinat listesi döner.
  /// Dönen koordinatlar sadece bbox içindeki coord'lardır (hassas kontrol
  /// hücre içinde yapılır).
  List<Map<String, dynamic>> query(LatLngBounds bounds) {
    final minLatCell = _bucketFloor(bounds.south);
    final maxLatCell = _bucketFloor(bounds.north);
    final minLngCell = _bucketFloor(bounds.west);
    final maxLngCell = _bucketFloor(bounds.east);

    final result = <Map<String, dynamic>>[];

    for (double latB = minLatCell; latB <= maxLatCell; latB += cellDeg) {
      for (double lngB = minLngCell; lngB <= maxLngCell; lngB += cellDeg) {
        final key = _cellKey(latB, lngB);
        final indices = _grid[key];
        if (indices == null) continue;

        for (final i in indices) {
          final loc = _locations[i];
          final lat = _parseDouble(loc['latitude'])!;
          final lng = _parseDouble(loc['longitude'])!;
          // Hassas bbox kontrolü (hücre kenarlarındaki false positive'leri eler)
          if (lat >= bounds.south &&
              lat <= bounds.north &&
              lng >= bounds.west &&
              lng <= bounds.east) {
            result.add(loc);
          }
        }
      }
    }

    return result;
  }

  /// Tüm koordinatları döner (route veya singleCoord modu için)
  List<Map<String, dynamic>> all() => _locations;

  int get length => _locations.length;

  // ── Grid Helpers ────────────────────────────────────────────────────────
  static String _cellKey(double lat, double lng) {
    // int bucket key — String concat yerine daha hızlı
    final latB = _bucketFloor(lat);
    final lngB = _bucketFloor(lng);
    // Unique string: "411_289" formatı (× 10 ile integer'a çevir)
    return '${(latB * 1000).round()}_${(lngB * 1000).round()}';
  }

  static double _bucketFloor(double val) => (val / cellDeg).floor() * cellDeg;

  static double? _parseDouble(dynamic v) {
    if (v == null) return null;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }
}
