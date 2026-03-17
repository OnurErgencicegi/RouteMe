// 📁 lib/map+directions/map/micro_marker_painter.dart
//
// DEĞİŞİKLİK: _wishlistColor #F4A261 (turuncu) → #FF4757 (canlı kırmızı)
// Wishlist marker'ları haritada diğer teal marker'lardan çok daha belirgin.

import 'dart:ui' as ui;
import 'package:flutter/material.dart';

import 'custom_markers.dart';
import 'importance_scorer.dart';

// ── Status renkleri ────────────────────────────────────────────────────────
const Color _visitedColor = Color(0xFF2C7A7B);
const Color _unvisitedColor = Color(0xFF53D1B3);
const Color _wishlistColor = Color(0xFFFF4757); // 🔴 kırmızıya döndürüldü
const Color _goldColor = Color(0xFFFFD700);

Color _fillFor(CoordStatus s) {
  switch (s) {
    case CoordStatus.visited:
      return _visitedColor;
    case CoordStatus.unvisited:
      return _unvisitedColor;
    case CoordStatus.wishlist:
      return _wishlistColor;
  }
}

// ── Widget cache ───────────────────────────────────────────────────────────
final Map<String, Widget> _widgetCache = {};

String _cacheKey(CoordStatus s, MarkerTier t, int typeId, double score) =>
    '${s.name}_${t.name}_${typeId}_${(score / 10).floor()}';

// ── Public API ─────────────────────────────────────────────────────────────
class MicroMarkerPainter {
  MicroMarkerPainter._();

  static Widget get(
    CoordStatus status,
    MarkerTier tier, {
    required int typeId,
    double score = 50,
  }) {
    final key = _cacheKey(status, tier, typeId, score);
    if (_widgetCache.containsKey(key)) return _widgetCache[key]!;

    final double size = _sizeFor(tier);
    final Widget w = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _MarkerPainter(
          status: status,
          tier: tier,
          typeId: typeId,
          score: score,
          iconImage: CustomMarkers.getRawImage(typeId),
        ),
      ),
    );

    _widgetCache[key] = w;
    return w;
  }

  static double _sizeFor(MarkerTier t) {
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

  static void clearCache() => _widgetCache.clear();
}

// ── CustomPainter ──────────────────────────────────────────────────────────
class _MarkerPainter extends CustomPainter {
  final CoordStatus status;
  final MarkerTier tier;
  final int typeId;
  final double score;
  final ui.Image? iconImage;

  const _MarkerPainter({
    required this.status,
    required this.tier,
    required this.typeId,
    required this.score,
    required this.iconImage,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (tier == MarkerTier.micro) {
      _paintMicroDot(canvas, size);
    } else {
      _paintTieredIcon(canvas, size);
    }
  }

  // ── MICRO DOT ────────────────────────────────────────────────────────────
  void _paintMicroDot(Canvas canvas, Size size) {
    final Color fill = _fillFor(status);
    const double r = 6.0;
    final c = Offset(size.width / 2, size.height / 2);

    canvas.drawCircle(
        c,
        r + 4,
        Paint()
          ..color = fill.withOpacity(0.22)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    canvas.drawCircle(
        c, r + 1.5, Paint()..color = Colors.white.withOpacity(0.55));
    canvas.drawCircle(c, r, Paint()..color = fill);
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = ui.Gradient.radial(
              Offset(c.dx - r * 0.25, c.dy - r * 0.25),
              r * 0.7,
              [Colors.white.withOpacity(0.4), Colors.transparent]));

    if (status == CoordStatus.visited) {
      canvas.drawPath(
          Path()
            ..moveTo(c.dx - 2.5, c.dy)
            ..lineTo(c.dx - 0.5, c.dy + 2)
            ..lineTo(c.dx + 2.5, c.dy - 2),
          Paint()
            ..color = Colors.white.withOpacity(0.80)
            ..strokeWidth = 1.2
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round);
    }
  }

  // ── TIERED ICON ──────────────────────────────────────────────────────────
  void _paintTieredIcon(Canvas canvas, Size size) {
    final double canvasSize = size.width;
    final Color fill = _fillFor(status);
    final bool isHero = tier == MarkerTier.hero;

    // Wishlist marker'lar için glow her zaman kırmızı — sarı animasyonların
    // üstünde çok daha belirgin görünür.
    final Color glow = status == CoordStatus.wishlist
        ? _wishlistColor
        : isHero
            ? _goldColor
            : fill;

    final int ringCount = tier == MarkerTier.hero
        ? 3
        : tier == MarkerTier.featured
            ? 2
            : 1;
    final double ringWidth = tier == MarkerTier.hero
        ? 3.0
        : tier == MarkerTier.featured
            ? 2.5
            : 2.0;
    final double glowRadius = tier == MarkerTier.hero
        ? 22
        : tier == MarkerTier.featured
            ? 14
            : 8;
    final double iconSize = tier == MarkerTier.hero
        ? 64
        : tier == MarkerTier.featured
            ? 48
            : 36;
    final bool showBadge = tier != MarkerTier.standard;

    final center = Offset(canvasSize / 2, canvasSize / 2);
    final outerR = iconSize / 2;

    // 1. Dış glow — wishlist için daha güçlü opacity
    final double glowOpacity =
        status == CoordStatus.wishlist ? 0.50 : (isHero ? 0.35 : 0.20);
    canvas.drawCircle(
        center,
        outerR + ringCount * ringWidth * 3,
        Paint()
          ..color = glow.withOpacity(glowOpacity)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, glowRadius));

    // 2. Halkalar
    for (int i = ringCount; i >= 1; i--) {
      canvas.drawCircle(
          center,
          outerR + i * ringWidth * 2.2,
          Paint()
            ..color = fill.withOpacity(
                (0.12 + 0.10 * (ringCount - i + 1)).clamp(0.0, 1.0))
            ..style = PaintingStyle.stroke
            ..strokeWidth = ringWidth);
    }

    // 3. Beyaz border — wishlist için daha kalın
    final double borderExtra = status == CoordStatus.wishlist ? 3.5 : 2.0;
    canvas.drawCircle(
        center,
        outerR + borderExtra,
        Paint()
          ..color = Colors.white
              .withOpacity(status == CoordStatus.wishlist ? 0.95 : 0.70));

    // 4. Ana daire (radial gradient)
    final hsl = HSLColor.fromColor(fill);
    final lighter =
        hsl.withLightness((hsl.lightness + 0.14).clamp(0, 1.0)).toColor();
    final darker =
        hsl.withLightness((hsl.lightness - 0.10).clamp(0, 1.0)).toColor();
    canvas.drawCircle(
        center,
        outerR,
        Paint()
          ..shader = ui.Gradient.radial(
              Offset(center.dx - outerR * 0.2, center.dy - outerR * 0.25),
              outerR * 1.3,
              [lighter, fill, darker],
              [0.0, 0.5, 1.0]));

    // 5. İkon
    if (iconImage != null) {
      canvas.save();
      canvas.clipPath(
          Path()..addOval(Rect.fromCircle(center: center, radius: outerR - 1)));
      final double padding = outerR * 0.20;
      final double drawSize = (outerR - padding) * 2;
      canvas.drawImageRect(
        iconImage!,
        Rect.fromLTWH(
            0, 0, iconImage!.width.toDouble(), iconImage!.height.toDouble()),
        Rect.fromCenter(center: center, width: drawSize, height: drawSize),
        Paint()
          ..colorFilter = const ColorFilter.matrix(<double>[
            0.85,
            0.00,
            0.00,
            0.0,
            50,
            0.00,
            0.85,
            0.00,
            0.0,
            50,
            0.00,
            0.00,
            0.85,
            0.0,
            50,
            0.00,
            0.00,
            0.00,
            1.0,
            0,
          ]),
      );
      canvas.restore();
    }

    // 6. Visited badge
    if (status == CoordStatus.visited) {
      final bR = iconSize * 0.16;
      final bp = Offset(center.dx + outerR * 0.60, center.dy - outerR * 0.60);
      canvas.drawCircle(bp, bR + 1.5, Paint()..color = Colors.white);
      canvas.drawCircle(bp, bR, Paint()..color = const Color(0xFF38A169));
      canvas.drawPath(
          Path()
            ..moveTo(bp.dx - bR * 0.55, bp.dy)
            ..lineTo(bp.dx - bR * 0.05, bp.dy + bR * 0.50)
            ..lineTo(bp.dx + bR * 0.60, bp.dy - bR * 0.45),
          Paint()
            ..color = Colors.white
            ..strokeWidth = bR * 0.32
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round);
    }

    // 7. Wishlist badge — kırmızı kalp
    if (status == CoordStatus.wishlist) {
      final bR = iconSize * 0.16;
      final bp = Offset(center.dx + outerR * 0.60, center.dy - outerR * 0.60);
      canvas.drawCircle(bp, bR + 2.0, Paint()..color = Colors.white);
      canvas.drawCircle(bp, bR, Paint()..color = _wishlistColor);
      final hp = Paint()..color = Colors.white;
      canvas.drawCircle(
          Offset(bp.dx - bR * 0.28, bp.dy - bR * 0.15), bR * 0.35, hp);
      canvas.drawCircle(
          Offset(bp.dx + bR * 0.28, bp.dy - bR * 0.15), bR * 0.35, hp);
      canvas.drawPath(
        Path()
          ..moveTo(bp.dx - bR * 0.55, bp.dy - bR * 0.05)
          ..lineTo(bp.dx, bp.dy + bR * 0.50)
          ..lineTo(bp.dx + bR * 0.55, bp.dy - bR * 0.05),
        hp..style = PaintingStyle.fill,
      );
    }

    // 8. Skor badge
    if (showBadge && score > 0) {
      final bR = iconSize * 0.175;
      final bp = Offset(center.dx + outerR * 0.62, center.dy + outerR * 0.62);

      canvas.drawCircle(
          bp,
          bR + 3,
          Paint()
            ..color = _goldColor.withOpacity(0.40)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
      canvas.drawCircle(bp, bR + 1, Paint()..color = Colors.white);
      canvas.drawCircle(bp, bR, Paint()..color = isHero ? _goldColor : fill);

      final text = (score / 10).round().toString();
      final tp = TextPainter(
        text: TextSpan(
            text: text,
            style: TextStyle(
              color: isHero ? Colors.black87 : Colors.white,
              fontSize: bR * 1.05,
              fontWeight: FontWeight.w900,
            )),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(bp.dx - tp.width / 2, bp.dy - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _MarkerPainter old) =>
      old.status != status ||
      old.tier != tier ||
      old.typeId != typeId ||
      old.score != score ||
      old.iconImage != iconImage;
}
