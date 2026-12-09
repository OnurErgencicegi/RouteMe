import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _teal = Color(0xFF2BAE9A);
const _tealDark = Color(0xFF14665C);
const _ink = Color(0xFF1C1C1C);

/// Açılış ekranı: yerel açılış ekranındaki logo aynı yerde başlar, sonra yerini
/// kendini çizen bir rotaya bırakır. Rota kesik çizgilerle ilerler, 1-2-3
/// pinleri sırayla belirir, altta "Rotala" yazısı görünür. Yükleme sürerse
/// rota üzerinde küçük bir nokta dolaşır.
class StartupSplash extends StatefulWidget {
  /// true ise animasyon oynamış hâlde başlar (logo yukarıda, rota çizili,
  /// nokta dolaşıyor): açılıştan hemen sonraki beklemelerde kullanılır.
  final bool settled;

  const StartupSplash({super.key, this.settled = false});

  /// Animasyonun bir kez tamamlanması için gereken süre.
  static const Duration introDuration = Duration(milliseconds: 2200);

  @override
  State<StartupSplash> createState() => _StartupSplashState();
}

class _StartupSplashState extends State<StartupSplash>
    with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: StartupSplash.introDuration,
  );
  late final AnimationController _travel = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );

  /// Android 12+ açılış ekranındaki logonun ekrandaki kenarı (dp).
  static const double _logoSize = 136;

  @override
  void initState() {
    super.initState();
    if (widget.settled) {
      _intro.value = 1;
      _travel.repeat();
      return;
    }
    _intro.forward().whenComplete(() {
      if (mounted) _travel.repeat();
    });
  }

  @override
  void dispose() {
    _intro.dispose();
    _travel.dispose();
    super.dispose();
  }

  double _span(double from, double to, [Curve curve = Curves.easeOut]) {
    final t = ((_intro.value - from) / (to - from)).clamp(0.0, 1.0);
    return curve.transform(t);
  }

  @override
  Widget build(BuildContext context) {
    // Yerel ekran logoyu tüm ekranın ortasına koyar; Flutter görünümü gezinme
    // çubuğunu içermiyorsa aradaki farkın yarısı kadar aşağı kaydırılır.
    final view = View.of(context);
    final gap = (view.display.size.height - view.physicalSize.height) /
        view.devicePixelRatio;
    final shift = gap > 0 ? gap / 2 : 0.0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: Transform.translate(
            offset: Offset(0, shift),
            child: AnimatedBuilder(
              animation: Listenable.merge([_intro, _travel]),
              builder: (context, _) {
                final lift = _span(0.12, 0.34, Curves.easeInOutCubic);
                final word = _span(0.60, 0.95, Curves.easeOutCubic);
                return Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    // Logo ortadan başlar (yerel açılış ekranıyla aynı yer),
                    // küçülerek yukarı çekilir ve orada kalır.
                    Transform.translate(
                      offset: Offset(0, -190 * lift),
                      child: Transform.scale(
                        scale: 1 - 0.36 * lift,
                        child: Image.asset(
                          'assets/images/splash_logo.png',
                          width: _logoSize,
                          height: _logoSize,
                        ),
                      ),
                    ),
                    Transform.translate(
                      offset: const Offset(0, 22),
                      child: Transform.scale(
                        scale: 1.15,
                        child: SizedBox(
                          width: 240,
                          height: 150,
                          child: CustomPaint(
                            painter: _RoutePainter(
                              draw: _span(0.28, 0.86, Curves.easeInOutCubic),
                              travel: _intro.isCompleted ? _travel.value : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Transform.translate(
                      offset: Offset(0, 152 + 10 * (1 - word)),
                      child: Opacity(
                        opacity: word,
                        child: const Text(
                          'Rotala',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1.2,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  /// 0→1: rotanın ne kadarı çizildi.
  final double draw;

  /// Rota bittikten sonra üzerinde dolaşan noktanın konumu (0→1) ya da null.
  final double? travel;

  _RoutePainter({required this.draw, required this.travel});

  // 240x150'lik alanda iki ilmekli rota: 1'den iner, solda aşağıya doğru bir
  // ilmek atar, ortada yukarı doğru ikinci ilmeği (tepesinde 2) atar, sağdan
  // dolanıp 3'e çıkar. İlmekler aynı boyda (yarıçap 28), geçişler kesintisiz.
  static Path _route() => Path()
    ..moveTo(30, 24)
    ..cubicTo(24, 56, 74, 90, 74, 112)
    ..cubicTo(74, 127.5, 61.5, 140, 46, 140)
    ..cubicTo(30.5, 140, 18, 127.5, 18, 112)
    ..cubicTo(18, 92, 56, 82, 84, 80)
    ..cubicTo(118, 78, 156, 74, 156, 52)
    ..cubicTo(156, 36.5, 143.5, 24, 128, 24)
    ..cubicTo(112.5, 24, 100, 36.5, 100, 52)
    ..cubicTo(100, 92, 118, 134, 150, 134)
    ..cubicTo(192, 134, 214, 96, 214, 34);

  /// İlmeğin tepe noktasının rota boyundaki yeri (0→1): 2 numaralı pin.
  static double _loopTop(ui.PathMetric m) {
    var best = 0.5, minY = double.infinity;
    for (var i = 40; i <= 80; i++) {
      final y = m.getTangentForOffset(m.length * i / 100)!.position.dy;
      if (y < minY) {
        minY = y;
        best = i / 100;
      }
    }
    return best;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (draw <= 0) return;
    final metric = _route().computeMetrics().first;
    final length = metric.length;
    final shown = length * draw;

    // Kesik çizgi: çizilen kısım kadar.
    final line = Paint()
      ..color = _teal
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round;
    const dash = 10.0, space = 9.0;
    for (double d = 0; d < shown; d += dash + space) {
      final end = (d + dash).clamp(0.0, shown);
      canvas.drawPath(metric.extractPath(d, end), line);
    }

    // Rota üzerinde dolaşan nokta (yükleme sürüyorsa).
    final t = travel;
    if (t != null) {
      final pos = metric.getTangentForOffset(length * t)?.position;
      if (pos != null) {
        final fade = (t < 0.1 ? t / 0.1 : (t > 0.9 ? (1 - t) / 0.1 : 1.0));
        canvas.drawCircle(
            pos, 7.5, Paint()..color = Colors.white.withOpacity(fade));
        canvas.drawCircle(pos, 5, Paint()..color = _tealDark.withOpacity(fade));
      }
    }

    // Pinler: çizgi durağa ulaşınca yaylanarak belirir.
    final at = [0.0, _loopTop(metric), 1.0];
    for (var i = 0; i < at.length; i++) {
      final start = (at[i] - 0.10).clamp(0.0, 1.0);
      final local = ((draw - start) / 0.22).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final tip = metric.getTangentForOffset(length * at[i])!.position;
      _pin(canvas, tip, '${i + 1}', Curves.easeOutBack.transform(local), local);
    }
  }

  void _pin(Canvas canvas, Offset tip, String label, double scale, double a) {
    // Zemindeki gölge
    canvas.drawOval(
      Rect.fromCenter(center: tip, width: 16 * scale, height: 5 * scale),
      Paint()..color = Colors.black.withOpacity(0.10 * a),
    );

    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.scale(scale);

    const r = 14.0;
    const cy = -30.0; // baş merkezinin uca uzaklığı
    final body = Path()
      ..moveTo(0, 0)
      ..cubicTo(-4, -9, -r, -17, -r, cy)
      ..arcToPoint(const Offset(r, cy), radius: const Radius.circular(r))
      ..cubicTo(r, -17, 4, -9, 0, 0)
      ..close();
    canvas.drawPath(body, Paint()..color = _tealDark);
    canvas.drawCircle(const Offset(0, cy), 9.5, Paint()..color = Colors.white);

    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          color: _tealDark,
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(-tp.width / 2, cy - tp.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RoutePainter old) =>
      old.draw != draw || old.travel != travel;
}
