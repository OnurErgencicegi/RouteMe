// 📁 lib/widgets/tap_burst.dart
//
// Beğeni, takip, listeye ekleme gibi tuşlara basınca tuşun üstünden küçük
// simgeler saçılır. Tuşun kendi dokunma davranışına karışmaz.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:routeappyeni/auth/guest.dart';

/// [child] tuşuna basılınca (ve [enabled] ise) simge saçar.
/// [enabled] "henüz beğenilmemiş / takip edilmemiş" durumunu taşır: geri
/// alırken ya da misafirken animasyon oynamaz.
class TapBurst extends StatelessWidget {
  final Widget child;
  final IconData icon;
  final Color color;
  final bool enabled;

  const TapBurst({
    super.key,
    required this.child,
    required this.icon,
    required this.color,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    Offset? down;
    return Listener(
      onPointerDown: (e) => down = e.position,
      onPointerUp: (e) {
        final start = down;
        down = null;
        // Kaydırma değil, yerinde bırakılan dokunuş.
        if (start == null || (e.position - start).distance > 18) return;
        if (!enabled || isGuest) return;
        showTapBurst(context, at: e.position, icon: icon, color: color);
      },
      child: child,
    );
  }
}

/// Ekranın [at] noktasından simge saçar.
void showTapBurst(
  BuildContext context, {
  required Offset at,
  required IconData icon,
  required Color color,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  HapticFeedback.lightImpact();
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Burst(
      origin: at,
      icon: icon,
      color: color,
      onDone: () => entry.remove(),
    ),
  );
  overlay.insert(entry);
}

class _Particle {
  final double angle; // radyan; yukarı doğru yelpaze
  final double distance;
  final double size;
  final double spin;
  final double delay; // 0–0.25
  _Particle(this.angle, this.distance, this.size, this.spin, this.delay);
}

class _Burst extends StatefulWidget {
  final Offset origin;
  final IconData icon;
  final Color color;
  final VoidCallback onDone;

  const _Burst({
    required this.origin,
    required this.icon,
    required this.color,
    required this.onDone,
  });

  @override
  State<_Burst> createState() => _BurstState();
}

class _BurstState extends State<_Burst> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final List<_Particle> _particles;

  @override
  void initState() {
    super.initState();
    final rnd = Random();
    _particles = List.generate(9, (i) {
      // -160°..-20° arası yelpaze (yukarı), eşit aralık + küçük sapma
      final base = -160 + 140 * (i / 8);
      final angle = (base + rnd.nextDouble() * 14 - 7) * pi / 180;
      return _Particle(
        angle,
        46 + rnd.nextDouble() * 58,
        11 + rnd.nextDouble() * 11,
        (rnd.nextDouble() - 0.5) * 1.2,
        rnd.nextDouble() * 0.22,
      );
    });
    _c.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Stack(
          children: [
            for (final p in _particles) _buildParticle(p),
          ],
        ),
      ),
    );
  }

  Widget _buildParticle(_Particle p) {
    final t = ((_c.value - p.delay) / (1 - p.delay)).clamp(0.0, 1.0);
    if (t <= 0) return const SizedBox.shrink();
    final move = Curves.easeOutCubic.transform(t);
    // Önce saçılır, sonra hafifçe süzülerek yükselir ve söner.
    final dx = cos(p.angle) * p.distance * move;
    final dy = sin(p.angle) * p.distance * move - 26 * t * t;
    final scale = t < 0.25 ? Curves.easeOutBack.transform(t / 0.25) : 1.0;
    final opacity = t < 0.55 ? 1.0 : (1 - (t - 0.55) / 0.45);
    return Positioned(
      left: widget.origin.dx + dx - p.size / 2,
      top: widget.origin.dy + dy - p.size / 2,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Transform.rotate(
          angle: p.spin * t,
          child: Transform.scale(
            scale: scale,
            child: Icon(widget.icon, size: p.size, color: widget.color),
          ),
        ),
      ),
    );
  }
}
