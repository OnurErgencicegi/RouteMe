// 📁 lib/map+directions/map/coord_prescorer.dart
//
// ── NEDEN GEREKLI ─────────────────────────────────────────────────────────
// ImportanceScorer.calculate() × 8000 = ~2ms (tek başına hızlı)
// Ama bu her viewport refresh'te tekrar hesaplanıyor.
// Çözüm: veri yüklenince BİR KEZ hesapla, sonuçları SpatialIndex'e koy.
// compute() → ayrı isolate → main thread bloke olmaz → UI kasmaz.
//
// ── KULLANIM ──────────────────────────────────────────────────────────────
//   final result = await CoordPrescorer.score(locations);
//   spatialIndex.setPrecomputedScores(result.scores, result.tiers);

import 'package:flutter/foundation.dart' show compute;

// MarkerTier index'leri (enum import olmadan — isolate boundary için)
const int _tierMicro = 0;
const int _tierStandard = 1;
const int _tierFeatured = 2;
const int _tierHero = 3;

class PrescoredResult {
  final List<double> scores;
  final List<int> tiers;
  const PrescoredResult(this.scores, this.tiers);
}

class CoordPrescorer {
  /// 8000 coord'u ayrı isolate'te puanlar.
  /// main thread bloke olmaz.
  static Future<PrescoredResult> score(
    List<Map<String, dynamic>> locations,
  ) async {
    // compute() sadece plain Dart tiplerini taşıyabilir
    // Map<String,dynamic> listesi uygun
    final raw = await compute(_scoreAll, locations);
    return PrescoredResult(
      List<double>.from(raw[0] as List),
      List<int>.from(raw[1] as List),
    );
  }

  // ── Isolate'te çalışan pure fonksiyon ─────────────────────────────────
  // NOT: Bu fonksiyon isolate'te çalışır → flutter import yok, sadece dart core
  static List<List<dynamic>> _scoreAll(List<Map<String, dynamic>> locs) {
    final scores = List<double>.filled(locs.length, 0.0);
    final tiers = List<int>.filled(locs.length, _tierMicro);

    for (int i = 0; i < locs.length; i++) {
      final loc = locs[i];

      final dynamic rawRating = loc['coord_rating'];
      final double r = _toDouble(rawRating, 2.5).clamp(0.0, 5.0);
      final bool mustSee = loc['must_see'] == true;
      final int ratingsTotal = _toInt(loc['ratings_total']);

      final double score = (r * 8.0 +
              (mustSee ? 30.0 : 0.0) +
              (ratingsTotal * 0.03).clamp(0.0, 25.0))
          .clamp(0.0, 100.0);

      scores[i] = score;
      tiers[i] = _tierFromScore(score);
    }

    return [scores, tiers];
  }

  static int _tierFromScore(double score) {
    if (score >= 70) return _tierHero;
    if (score >= 45) return _tierFeatured;
    if (score >= 20) return _tierStandard;
    return _tierMicro;
  }

  static double _toDouble(dynamic v, double fallback) {
    if (v == null) return fallback;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? fallback;
    return fallback;
  }

  static int _toInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }
}
