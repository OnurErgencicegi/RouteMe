// 📁 lib/map+directions/map/place_markers.dart
//
// Haritadaki yer işaretlerinin çizimi:
//   PhotoTile     fotoğraf (tek yer ya da fotoğraflı küme)
//   PlaceCoin     simge (küçük: sıradan yer; büyük: görülmesi gereken yer)
//   PlaceDot      nokta (simgesi sığmayan yer)
//   WishHeart     küçük kalp (üst üste gelen istek yeri)
//   GlassCluster  sayılı küme
//   HaloLabel     yer adı
//   MarkerPop     işaretin belirme hareketi
//
// Hangisinin nerede çizileceğine marker_layout.dart karar verir; burada
// yalnızca görünüş vardır.
//
// Başarım: simge, nokta ve küme gibi sayıca çok olan işaretlerde bulanık
// gölge yoktur (yerine birkaç saydam katman çizilir) ve her işaret bir kez
// çizilip saklanır; harita kaydırılırken yalnızca yeri değişir.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'custom_markers.dart';
import 'marker_layout.dart' show LayoutSpec;

class MarkerColors {
  MarkerColors._();

  static const Color ink = Color(0xFF14262E);
  static const Color inkSoft = Color(0xFF5B6C75);
  static const Color teal = Color(0xFF17A68C);
  static const Color tealDeep = Color(0xFF0C6F5E);
  static const Color gold = Color(0xFFF0B429);
  static const Color goldLight = Color(0xFFFFE08A);
  static const Color goldDeep = Color(0xFFD98E0B);
  static const Color pink = Color(0xFFF0527A);
}

/// Vikipedi görsellerini https ve küçük boyuta çevirir; başka adresler olduğu
/// gibi kalır.
String markerPhotoUrl(String url, {int width = 330}) {
  if (!url.contains('Special:FilePath')) return url;
  final String https = url.replaceFirst('http://', 'https://');
  return https.contains('?') ? https : '$https?width=$width';
}

// ── Ortak çizimler ─────────────────────────────────────────────────────────

/// Beyaz halkalı küçük rozet: gidildi (onay) ya da istek (kalp).
void _paintBadge(Canvas canvas, Offset c, double r, {required bool wish}) {
  final Paint p = Paint()..isAntiAlias = true;
  p.color = Colors.white;
  canvas.drawCircle(c, r + 1.6, p);
  p.color = wish ? MarkerColors.pink : MarkerColors.teal;
  canvas.drawCircle(c, r, p);
  if (wish) {
    p.color = Colors.white;
    canvas.drawPath(_heartPath(c.translate(0, r * 0.06), r * 0.56), p);
  } else {
    canvas.drawPath(
      Path()
        ..moveTo(c.dx - r * 0.46, c.dy + r * 0.02)
        ..lineTo(c.dx - r * 0.12, c.dy + r * 0.36)
        ..lineTo(c.dx + r * 0.48, c.dy - r * 0.30),
      Paint()
        ..isAntiAlias = true
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.34
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }
}

/// Merkezi [c], yarı genişliği [s] olan kalp.
Path _heartPath(Offset c, double s) {
  return Path()
    ..moveTo(c.dx, c.dy + s * 0.90)
    ..cubicTo(c.dx - s * 1.55, c.dy - s * 0.05, c.dx - s * 0.78,
        c.dy - s * 1.12, c.dx, c.dy - s * 0.36)
    ..cubicTo(c.dx + s * 0.78, c.dy - s * 1.12, c.dx + s * 1.55,
        c.dy - s * 0.05, c.dx, c.dy + s * 0.90)
    ..close();
}

/// Dairenin altına yumuşak gölge: bulanıklık yerine üç saydam daire.
void _paintDiscShadow(Canvas canvas, Offset c, double r) {
  final Paint p = Paint()..isAntiAlias = true;
  p.color = const Color(0x0D0B2A33);
  canvas.drawCircle(c.translate(0, 2.4), r + 1.8, p);
  p.color = const Color(0x140B2A33);
  canvas.drawCircle(c.translate(0, 1.5), r + 0.9, p);
  p.color = const Color(0x1F0B2A33);
  canvas.drawCircle(c.translate(0, 0.8), r + 0.2, p);
}

// ── Belirme hareketi ───────────────────────────────────────────────────────

/// Yeni beliren işaret yaylanarak büyür; anahtarı aynı kalan (yerinde duran)
/// işaret yeniden oynamaz. [seed] komşu işaretlerin sırayla belirmesini sağlar.
class MarkerPop extends StatelessWidget {
  final Widget child;
  final int seed;

  /// Büyürken aynı anda belirsin mi (yalnızca az sayıdaki büyük işaretlerde).
  final bool fade;

  /// Yalnızca belirsin, büyümesin (yazılar).
  final bool fadeOnly;

  const MarkerPop({
    super.key,
    required this.child,
    this.seed = 0,
    this.fade = false,
    this.fadeOnly = false,
  });

  static const Curve _spring = Cubic(0.34, 1.38, 0.64, 1.0);

  @override
  Widget build(BuildContext context) {
    final int delay = (seed.abs() % 5) * 22;
    final int total = (fadeOnly ? 240 : 300) + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1.0,
          curve: fadeOnly ? Curves.easeOut : _spring),
      child: child,
      builder: (_, double t, Widget? c) {
        if (fadeOnly) {
          return Opacity(opacity: t.clamp(0.0, 1.0).toDouble(), child: c);
        }
        if (!fade) return Transform.scale(scale: t, child: c);
        return Opacity(
          opacity: (t * 2.2).clamp(0.0, 1.0).toDouble(),
          child: Transform.scale(scale: 0.62 + 0.38 * t, child: c),
        );
      },
    );
  }
}

// ── Simge ──────────────────────────────────────────────────────────────────

/// Beyaz zemin üstünde yerin tür simgesi. Aynı görünüş bir kez üretilir,
/// bütün işaretlerde aynı parça kullanılır.
class PlaceCoin {
  PlaceCoin._();

  static final Map<int, Widget> _cache = <int, Widget>{};

  /// [size]: simgenin çapı. [gold]: "görülmesi gereken" halkası.
  static Widget get({
    required int typeId,
    required double size,
    bool gold = false,
    bool visited = false,
    bool wish = false,
  }) {
    final ui.Image? icon = CustomMarkers.getRawImage(typeId);
    final int key = ((typeId * 128 + size.round()) << 3) |
        (gold ? 4 : 0) |
        (visited ? 2 : 0) |
        (wish ? 1 : 0);
    if (icon != null) {
      final Widget? hit = _cache[key];
      if (hit != null) return hit;
    }
    final Widget w = RepaintBoundary(
      child: CustomPaint(
        size: Size.square(size + 14),
        painter: _CoinPainter(
          d: size,
          gold: gold,
          visited: visited,
          wish: wish,
          icon: icon,
        ),
      ),
    );
    // Simgeler henüz yüklenmediyse saklanmaz: sonraki çizimde simgeli gelir.
    if (icon != null) _cache[key] = w;
    return w;
  }

  static void clearCache() => _cache.clear();
}

class _CoinPainter extends CustomPainter {
  final double d;
  final bool gold;
  final bool visited;
  final bool wish;
  final ui.Image? icon;

  const _CoinPainter({
    required this.d,
    required this.gold,
    required this.visited,
    required this.wish,
    required this.icon,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    final double r = d / 2;
    final Paint p = Paint()..isAntiAlias = true;

    _paintDiscShadow(canvas, c, r);

    if (gold) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..isAntiAlias = true
          ..shader = ui.Gradient.linear(
            c.translate(-r, -r),
            c.translate(r, r),
            const <Color>[
              MarkerColors.goldLight,
              MarkerColors.gold,
              MarkerColors.goldDeep,
            ],
            const <double>[0.0, 0.5, 1.0],
          ),
      );
      p.color = Colors.white;
      canvas.drawCircle(c, r - 2.4, p);
    } else {
      p.color = Colors.white;
      canvas.drawCircle(c, r, p);
      canvas.drawCircle(
        c,
        r - 0.3,
        Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6
          ..color = const Color(0x240B2A33),
      );
    }

    final ui.Image? img = icon;
    if (img != null) {
      final double s = d * (gold ? 0.58 : 0.64);
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromCenter(center: c, width: s, height: s),
        Paint()
          ..isAntiAlias = true
          ..filterQuality = FilterQuality.medium,
      );
    } else {
      p.color = MarkerColors.teal;
      canvas.drawCircle(c, d * 0.14, p);
    }

    if (wish || visited) {
      _paintBadge(canvas, c.translate(r * 0.74, -r * 0.74), d < 30 ? 5.0 : 6.2,
          wish: wish);
    }
  }

  @override
  bool shouldRepaint(covariant _CoinPainter old) =>
      old.d != d ||
      old.gold != gold ||
      old.visited != visited ||
      old.wish != wish ||
      old.icon != icon;
}

// ── Nokta ve kalp ──────────────────────────────────────────────────────────

/// Simgesi sığmayan yer: beyaz halkalı küçük nokta.
class PlaceDot extends StatelessWidget {
  const PlaceDot({super.key});

  @override
  Widget build(BuildContext context) => const RepaintBoundary(
        child: CustomPaint(size: Size.square(22), painter: _DotPainter()),
      );
}

class _DotPainter extends CustomPainter {
  const _DotPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    final Paint p = Paint()..isAntiAlias = true;
    p.color = const Color(0x1F0B2A33);
    canvas.drawCircle(c.translate(0, 0.6), 4.7, p);
    p.color = Colors.white;
    canvas.drawCircle(c, 4.15, p);
    p.color = MarkerColors.teal;
    canvas.drawCircle(c, 2.75, p);
  }

  @override
  bool shouldRepaint(covariant _DotPainter old) => false;
}

/// Başka bir istek yerinin altında kalan istek yeri: küçük kalp.
class WishHeart extends StatelessWidget {
  const WishHeart({super.key});

  @override
  Widget build(BuildContext context) => const RepaintBoundary(
        child: CustomPaint(size: Size.square(24), painter: _HeartPainter()),
      );
}

class _HeartPainter extends CustomPainter {
  const _HeartPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    _paintDiscShadow(canvas, c, 7.4);
    _paintBadge(canvas, c, 6.4, wish: true);
  }

  @override
  bool shouldRepaint(covariant _HeartPainter old) => false;
}

// ── Sayılı küme ────────────────────────────────────────────────────────────

/// Sayılı küme: saydam beyaz bir cam disk, ince yeşil halka, ortasında sayı.
/// İçinde "görülmesi gereken" yer varsa köşesinde altın nokta durur.
class GlassCluster {
  GlassCluster._();

  static final Map<String, Widget> _cache = <String, Widget>{};

  static String labelFor(int n) {
    if (n < 1000) return '$n';
    final String s = (n / 1000).toStringAsFixed(1);
    return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s}K';
  }

  /// Diskin çevresindeki hale ve köşe noktası için kutu payı.
  static const double pad = 16;

  static Widget get(int count, {required bool hasMustSee}) {
    final String label = labelFor(count);
    final double d = LayoutSpec.clusterSize(count);
    final String key = '$label|${d.round()}|${hasMustSee ? 1 : 0}';
    final Widget? hit = _cache[key];
    if (hit != null) return hit;
    if (_cache.length > 400) _cache.clear();
    return _cache[key] = RepaintBoundary(
      child: CustomPaint(
        size: Size.square(d + pad),
        painter: _ClusterPainter(label: label, d: d, must: hasMustSee),
      ),
    );
  }
}

class _ClusterPainter extends CustomPainter {
  final String label;
  final double d;
  final bool must;

  _ClusterPainter({required this.label, required this.d, required this.must});

  late final TextPainter _tp = TextPainter(
    text: TextSpan(
      text: label,
      style: TextStyle(
        color: MarkerColors.tealDeep,
        fontSize: math.min(d * 0.38, (d - 9) / (label.length * 0.60)),
        fontWeight: FontWeight.w800,
        height: 1.0,
        letterSpacing: -0.2,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    final double r = d / 2;
    final Paint p = Paint()..isAntiAlias = true;

    // Hale, gölge, cam disk
    p.color = const Color(0x59FFFFFF);
    canvas.drawCircle(c, r + 6, p);
    p.color = const Color(0x170B2A33);
    canvas.drawCircle(c.translate(0, 1.2), r + 0.8, p);
    p.color = const Color(0xEDFFFFFF);
    canvas.drawCircle(c, r, p);
    canvas.drawCircle(
      c,
      r - 0.7,
      Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = MarkerColors.teal,
    );

    _tp.paint(canvas, Offset(c.dx - _tp.width / 2, c.dy - _tp.height / 2));

    if (must) {
      final Offset g = c.translate(r * 0.70, -r * 0.70);
      p.color = Colors.white;
      canvas.drawCircle(g, 5.6, p);
      p.color = MarkerColors.gold;
      canvas.drawCircle(g, 4.0, p);
    }
  }

  @override
  bool shouldRepaint(covariant _ClusterPainter old) =>
      old.label != label || old.d != d || old.must != must;
}

// ── Yer adı ────────────────────────────────────────────────────────────────

/// Ölçülmüş bir yer adı: beyaz haleli koyu yazı, en fazla iki satır.
/// Ölçüm pahalı olduğu için bir kez yapılır; hem yerleşim (kutu boyutu) hem
/// çizim aynı nesneyi kullanır.
class LabelSpec {
  final TextPainter _stroke;
  final TextPainter _fill;

  /// Kutu boyutu (çevresindeki [pad] payı dahil).
  final double w;
  final double h;

  /// Yazının kutu içindeki yatay kayması (çok satırlı adlarda satırlar
  /// kutuya göre hizalansın diye).
  final double _dx;

  LabelSpec._(this._stroke, this._fill, this.w, this.h, this._dx);

  static const double pad = 2;
  static const double maxWidth = 104;

  static const TextStyle _base = TextStyle(
    fontSize: 11,
    height: 13 / 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.1,
  );

  factory LabelSpec(String text, {TextAlign align = TextAlign.center}) {
    TextPainter make(TextStyle style) => TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
          textAlign: align,
          maxLines: 2,
          ellipsis: '…',
        )..layout(maxWidth: maxWidth);

    final TextPainter fill = make(_base.copyWith(color: MarkerColors.ink));
    final TextPainter stroke = make(_base.copyWith(
      foreground: Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xF5FFFFFF),
    ));

    double tight = 0;
    for (final ui.LineMetrics m in fill.computeLineMetrics()) {
      if (m.width > tight) tight = m.width;
    }
    if (tight <= 0) tight = fill.width;
    final double slack = math.max(0, fill.width - tight);
    final double dx = align == TextAlign.center
        ? -slack / 2
        : (align == TextAlign.right ? -slack : 0);
    return LabelSpec._(
        stroke, fill, tight + pad * 2, fill.height + pad * 2, dx);
  }

  void paint(Canvas canvas) {
    final Offset o = Offset(pad + _dx, pad);
    _stroke.paint(canvas, o);
    _fill.paint(canvas, o);
  }
}

class HaloLabel extends StatelessWidget {
  final LabelSpec spec;

  const HaloLabel({super.key, required this.spec});

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          size: Size(spec.w, spec.h),
          painter: _LabelPainter(spec),
        ),
      );
}

class _LabelPainter extends CustomPainter {
  final LabelSpec spec;

  const _LabelPainter(this.spec);

  @override
  void paint(Canvas canvas, Size size) => spec.paint(canvas);

  @override
  bool shouldRepaint(covariant _LabelPainter old) => !identical(old.spec, spec);
}

// ── Fotoğraf ───────────────────────────────────────────────────────────────

/// Beyaz çerçeveli, köşeleri yumuşak fotoğraf. Fotoğraflı kümede köşesinde
/// kalan yer sayısı ("+12") durur; kümede birden çok fotoğraflı yer varsa
/// arkasında ikinci bir kart görünür.
class PhotoTile extends StatelessWidget {
  final String imageUrl;

  /// Çerçeve dahil boyut.
  final double width;
  final double height;

  /// Fotoğraf gelene kadar (ya da gelmezse) gösterilecek tür simgesi.
  final int typeId;

  final String? chip;
  final bool stacked;
  final bool visited;
  final bool wish;
  final VoidCallback? onTap;

  const PhotoTile({
    super.key,
    required this.imageUrl,
    required this.width,
    required this.height,
    required this.typeId,
    this.chip,
    this.stacked = false,
    this.visited = false,
    this.wish = false,
    this.onTap,
  });

  /// İşaret kutusunun fotoğrafın çevresinde bıraktığı pay (gölge, köşe
  /// etiketi ve rozet buraya taşar).
  static const double margin = 12;
  static const double radius = 17;
  static const double frame = 3;

  @override
  Widget build(BuildContext context) {
    final Widget empty = _TilePlaceholder(typeId: typeId);
    return RepaintBoundary(
      child: SizedBox(
        width: width + margin * 2,
        height: height + margin * 2,
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            if (stacked)
              Positioned(
                left: margin - 1,
                top: margin - 1,
                width: width,
                height: height,
                child: Transform.rotate(
                  angle: -9 * math.pi / 180,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xF2FFFFFF),
                      borderRadius: BorderRadius.circular(radius),
                      border: Border.all(
                          color: const Color(0x240B2A33), width: 0.6),
                      boxShadow: const <BoxShadow>[
                        BoxShadow(
                          color: Color(0x1F0B2A33),
                          blurRadius: 5,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Positioned(
              left: margin,
              top: margin,
              width: width,
              height: height,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(radius),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x380B2A33),
                      blurRadius: 12,
                      offset: Offset(0, 5),
                    ),
                    BoxShadow(
                      color: Color(0x240B2A33),
                      blurRadius: 2,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.all(frame),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(radius - frame),
                    child: CachedNetworkImage(
                      imageUrl: imageUrl,
                      width: double.infinity,
                      height: double.infinity,
                      fit: BoxFit.cover,
                      memCacheWidth: 330,
                      fadeInDuration: const Duration(milliseconds: 220),
                      fadeOutDuration: const Duration(milliseconds: 120),
                      placeholder: (_, __) => empty,
                      errorWidget: (_, __, ___) => empty,
                    ),
                  ),
                ),
              ),
            ),
            if (chip != null)
              Positioned(
                right: margin - LayoutSpec.chipOverRight,
                top: margin - LayoutSpec.chipOverTop,
                child: _Chip(chip!),
              )
            else if (visited || wish)
              Positioned(
                right: margin - 7,
                top: margin - 7,
                child: CustomPaint(
                  size: const Size.square(20),
                  painter: _BadgePainter(wish: wish),
                ),
              ),
            // Dokunma alanı: fotoğrafın kendisi (gölge payı hariç)
            if (onTap != null)
              Positioned(
                left: margin - 5,
                top: margin - 7,
                right: margin - 9,
                bottom: margin - 5,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TilePlaceholder extends StatelessWidget {
  final int typeId;

  const _TilePlaceholder({required this.typeId});

  @override
  Widget build(BuildContext context) {
    final ui.Image? icon = CustomMarkers.getRawImage(typeId);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFFEDF7F4), Color(0xFFD9ECE7)],
        ),
      ),
      child: icon == null
          ? const SizedBox.expand()
          : Center(
              child: RawImage(
                image: icon,
                width: 24,
                height: 24,
                filterQuality: FilterQuality.medium,
              ),
            ),
    );
  }
}

class _BadgePainter extends CustomPainter {
  final bool wish;

  const _BadgePainter({required this.wish});

  @override
  void paint(Canvas canvas, Size size) =>
      _paintBadge(canvas, size.center(Offset.zero), size.width / 2 - 1.8,
          wish: wish);

  @override
  bool shouldRepaint(covariant _BadgePainter old) => old.wish != wish;
}

/// Fotoğraflı kümenin köşesindeki "+N".
class _Chip extends StatelessWidget {
  final String text;

  const _Chip(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: LayoutSpec.chipHeight,
      constraints: const BoxConstraints(minWidth: LayoutSpec.chipHeight),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: MarkerColors.teal,
        borderRadius: BorderRadius.circular(LayoutSpec.chipHeight / 2),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        textScaler: TextScaler.noScaling,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          height: 1.0,
          letterSpacing: -0.1,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}
