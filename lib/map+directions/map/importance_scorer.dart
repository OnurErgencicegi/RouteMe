// 📁 lib/map+directions/map/importance_scorer.dart
//
// DEĞİŞİKLİK: decide() artık hiçbir zoom seviyesinde visible: false döndürmez.
// Düşük zoom'da marker gizlenmez, micro tier'a düşer (22px nokta).
// Tüm markerlar her zaman haritada görünür kalır.

class ImportanceScorer {
  static double calculate({
    double? coordRating,
    bool mustSee = false,
    int ratingsTotal = 0,
  }) {
    final double r = (coordRating ?? 2.5).clamp(0.0, 5.0);
    final double rating = r * 8.0;
    final double must = mustSee ? 30.0 : 0.0;
    final double pop = (ratingsTotal * 0.03).clamp(0.0, 25.0);
    return (rating + must + pop).clamp(0.0, 100.0);
  }

  static MarkerTier tierFromScore(double score) {
    if (score >= 70) return MarkerTier.hero;
    if (score >= 45) return MarkerTier.featured;
    if (score >= 20) return MarkerTier.standard;
    return MarkerTier.micro;
  }

  static MarkerRenderDecision decide({
    required double score,
    required bool mustSee,
    required double zoom,
    bool forceHero = false,
    bool forceVisible = false,
  }) {
    // People modu: her zaman hero
    if (forceHero) {
      return const MarkerRenderDecision(tier: MarkerTier.hero, visible: true);
    }

    // Rota modu: zoom yok, score bazlı doğal tier
    if (forceVisible) {
      return MarkerRenderDecision(tier: tierFromScore(score), visible: true);
    }

    // Zoom kademeleri — visible her zaman TRUE
    // Düşük zoom'da marker gizlenmez, sadece tier küçülür.
    // micro tier = 22px küçük nokta, GPU yükü minimumdur.

    if (zoom < 10.0) {
      if (mustSee && score >= 60) {
        return const MarkerRenderDecision(tier: MarkerTier.hero, visible: true);
      }
      return const MarkerRenderDecision(tier: MarkerTier.micro, visible: true);
    }

    if (zoom < 12.0) {
      if (mustSee) {
        return const MarkerRenderDecision(tier: MarkerTier.hero, visible: true);
      }
      return const MarkerRenderDecision(tier: MarkerTier.micro, visible: true);
    }

    if (zoom < 14.0) {
      return mustSee
          ? const MarkerRenderDecision(tier: MarkerTier.hero, visible: true)
          : const MarkerRenderDecision(tier: MarkerTier.micro, visible: true);
    }

    if (zoom < 15.5) {
      final tier = tierFromScore(score);
      return (tier == MarkerTier.hero || tier == MarkerTier.featured)
          ? MarkerRenderDecision(tier: tier, visible: true)
          : const MarkerRenderDecision(tier: MarkerTier.micro, visible: true);
    }

    return MarkerRenderDecision(tier: tierFromScore(score), visible: true);
  }
}

enum MarkerTier { micro, standard, featured, hero }

class MarkerRenderDecision {
  final MarkerTier tier;
  final bool visible;
  const MarkerRenderDecision({required this.tier, required this.visible});
}
