// 📁 lib/widgets/heart_rise.dart
//
// "Keşke orada olsam" tuşuna basınca tuşun üstünden kalpler yükselir:
// sağa sola salınarak çıkar, yukarıda söner.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _heartColors = [
  Color(0xFFFF4D6A),
  Color(0xFFFF7A8F),
  Color(0xFFFFB3C0),
  Color(0xFFFF4D6A),
  Color(0xFFFFC857),
  Color(0xFFFF7A8F),
];

/// Ekrandaki [from] dikdörtgeninin (tuşun) üst kenarından kalp yükseltir.
void showHeartRise(BuildContext context, {required Rect from}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  HapticFeedback.mediumImpact();
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _HeartRise(from: from, onDone: () => entry.remove()),
  );
  overlay.insert(entry);
}

class _Heart {
  final double x; // başlangıç, tuş genişliğine oranla 0–1
  final double rise; // toplam yükseliş (px)
  final double size;
  final double sway; // salınım genliği (px)
  final double phase;
  final double delay; // 0–0.35
  final double tilt;
  final Color color;
  _Heart(this.x, this.rise, this.size, this.sway, this.phase, this.delay,
      this.tilt, this.color);
}

class _HeartRise extends StatefulWidget {
  final Rect from;
  final VoidCallback onDone;
  const _HeartRise({required this.from, required this.onDone});

  @override
  State<_HeartRise> createState() => _HeartRiseState();
}

class _HeartRiseState extends State<_HeartRise>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  late final List<_Heart> _hearts;

  @override
  void initState() {
    super.initState();
    final rnd = Random();
    _hearts = List.generate(16, (i) {
      return _Heart(
        0.08 + 0.84 * rnd.nextDouble(),
        150 + rnd.nextDouble() * 150,
        14 + rnd.nextDouble() * 20,
        8 + rnd.nextDouble() * 16,
        rnd.nextDouble() * pi * 2,
        rnd.nextDouble() * 0.35,
        (rnd.nextDouble() - 0.5) * 0.8,
        _heartColors[i % _heartColors.length],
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
          children: [for (final h in _hearts) _buildHeart(h)],
        ),
      ),
    );
  }

  Widget _buildHeart(_Heart h) {
    final t = ((_c.value - h.delay) / (1 - h.delay)).clamp(0.0, 1.0);
    if (t <= 0) return const SizedBox.shrink();
    final up = Curves.easeOutCubic.transform(t);
    final dx = sin(h.phase + t * pi * 2.2) * h.sway * t;
    final x = widget.from.left + widget.from.width * h.x + dx;
    final y = widget.from.top + 6 - h.rise * up;
    final scale = t < 0.2 ? Curves.easeOutBack.transform(t / 0.2) : 1.0;
    final opacity = t < 0.5 ? 1.0 : (1 - (t - 0.5) / 0.5);
    return Positioned(
      left: x - h.size / 2,
      top: y - h.size / 2,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Transform.rotate(
          angle: h.tilt * (1 - t * 0.5),
          child: Transform.scale(
            scale: scale,
            child: Icon(Icons.favorite, size: h.size, color: h.color),
          ),
        ),
      ),
    );
  }
}
