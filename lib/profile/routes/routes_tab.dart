// lib/profile/routes/routes_tab.dart

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../map+directions/map/map.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _bgColor = Color(0xFFF7F5F2);
const _cardColor = Color(0xFFFFFFFF);
const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFF3EC9B4);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

const _accents = [
  Color(0xFF2BAE9A),
  Color(0xFF4A9CC8),
  Color(0xFF5BA85A),
  Color(0xFFD4845A),
  Color(0xFF9B7FD4),
  Color(0xFFD4A843),
];

// ─── RoutesTab ────────────────────────────────────────────────────────────────

class RoutesTab extends StatefulWidget {
  final List<Map<String, dynamic>> routes;
  const RoutesTab({super.key, required this.routes});

  @override
  State<RoutesTab> createState() => _RoutesTabState();
}

class _RoutesTabState extends State<RoutesTab>
    with SingleTickerProviderStateMixin {
  late AnimationController _stagger;
  final List<Animation<double>> _cardAnims = [];

  @override
  void initState() {
    super.initState();
    final count = widget.routes.length.clamp(0, 20);
    _stagger = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 500 + count * 60),
    );
    for (int i = 0; i < count; i++) {
      final start = (i * 0.07).clamp(0.0, 0.65);
      final end = (start + 0.35).clamp(0.0, 1.0);
      _cardAnims.add(CurvedAnimation(
        parent: _stagger,
        curve: Interval(start, end, curve: Curves.easeOutCubic),
      ));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _stagger.forward());
  }

  @override
  void dispose() {
    _stagger.dispose();
    super.dispose();
  }

  void _open(dynamic rawId) {
    if (rawId == null) return;
    final id = int.tryParse(rawId.toString());
    if (id == null) return;
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => MapScreen(routeId: id),
        transitionsBuilder: (_, a, __, child) =>
            FadeTransition(opacity: a, child: child),
        transitionDuration: const Duration(milliseconds: 320),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.routes.isEmpty) return _empty();
    return Container(
      color: _bgColor,
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _header()),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 48),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, i) {
                  final anim = i < _cardAnims.length
                      ? _cardAnims[i]
                      : const AlwaysStoppedAnimation(1.0);
                  return AnimatedBuilder(
                    animation: anim,
                    builder: (_, child) => Transform.translate(
                      offset: Offset(0, 28 * (1 - anim.value)),
                      child: Opacity(opacity: anim.value, child: child),
                    ),
                    child: _RouteCard(
                      route: widget.routes[i],
                      index: i,
                      onTap: () => _open(widget.routes[i]['route_id']),
                    ),
                  );
                },
                childCount: widget.routes.length,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 3,
                    height: 44,
                    margin: const EdgeInsets.only(top: 4),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [_teal, _tealLight],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "MY ROUTES",
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 3.2,
                          color: _teal.withOpacity(0.7),
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        "Navigate",
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                          color: _textPrimary,
                          letterSpacing: -1.0,
                          height: 1.0,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _tealPale,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _tealMid, width: 1),
                ),
                child: Text(
                  "${widget.routes.length}",
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700, color: _teal),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            height: 1,
            decoration: BoxDecoration(
              gradient:
                  LinearGradient(colors: [_tealMid, _tealMid.withOpacity(0.0)]),
            ),
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _empty() {
    return Container(
      color: _bgColor,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: _tealPale,
                shape: BoxShape.circle,
                border: Border.all(color: _tealMid, width: 1.5),
              ),
              child: const Icon(Icons.route_outlined, color: _teal, size: 30),
            ),
            const SizedBox(height: 20),
            const Text("No routes yet",
                style: TextStyle(
                    color: _textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text("Your saved routes will appear here",
                style: TextStyle(color: _textMuted, fontSize: 14)),
          ],
        ),
      ),
    );
  }
}

// ─── Route Card ───────────────────────────────────────────────────────────────

class _RouteCard extends StatefulWidget {
  final Map<String, dynamic> route;
  final int index;
  final VoidCallback onTap;

  const _RouteCard(
      {required this.route, required this.index, required this.onTap});

  @override
  State<_RouteCard> createState() => _RouteCardState();
}

class _RouteCardState extends State<_RouteCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _press;
  late Animation<double> _scale;
  late Animation<double> _glow;

  Color get accent => _accents[widget.index % _accents.length];

  @override
  void initState() {
    super.initState();
    _press = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 160));
    _scale = Tween(begin: 1.0, end: 0.968)
        .animate(CurvedAnimation(parent: _press, curve: Curves.easeOut));
    _glow = Tween(begin: 0.0, end: 1.0)
        .animate(CurvedAnimation(parent: _press, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.route['route_name'] ?? 'Unnamed Route';
    final stops = widget.route['stop_count'] ?? widget.route['stops'];
    final dist = widget.route['distance'];

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GestureDetector(
        onTapDown: (_) => _press.forward(),
        onTapUp: (_) {
          _press.reverse();
          widget.onTap();
        },
        onTapCancel: () => _press.reverse(),
        child: AnimatedBuilder(
          animation: _press,
          builder: (_, child) => Transform.scale(
            scale: _scale.value,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: accent.withOpacity(0.12 * _glow.value + 0.05),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: child,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              children: [
                Container(
                  color: _cardColor,
                  padding: const EdgeInsets.fromLTRB(20, 18, 18, 18),
                  child: Row(
                    children: [
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: accent.withOpacity(0.09),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                              color: accent.withOpacity(0.20), width: 1),
                        ),
                        child: Center(
                          child: Text(
                            (widget.index + 1).toString().padLeft(2, '0'),
                            style: TextStyle(
                              color: accent,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                color: _textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 7),
                            Row(
                              children: [
                                if (stops != null) ...[
                                  _Chip(
                                      icon: Icons.place_outlined,
                                      label: "$stops stops"),
                                  const SizedBox(width: 10),
                                ],
                                if (dist != null)
                                  _Chip(
                                      icon: Icons.straighten_outlined,
                                      label: "$dist km")
                                else
                                  _Chip(
                                      icon: Icons.near_me_outlined,
                                      label: "Navigate"),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: accent.withOpacity(0.10),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: accent.withOpacity(0.22), width: 1),
                        ),
                        child: Icon(Icons.arrow_forward_rounded,
                            color: accent, size: 20),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    width: 3,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          accent.withOpacity(0.0),
                          accent.withOpacity(0.55),
                          accent.withOpacity(0.0),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: -16,
                  top: -16,
                  child: _Arcs(color: accent),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _Chip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 11, color: _textMuted),
        const SizedBox(width: 4),
        Text(label,
            style: const TextStyle(
                fontSize: 12, color: _textMuted, fontWeight: FontWeight.w500)),
      ],
    );
  }
}

class _Arcs extends StatelessWidget {
  final Color color;
  const _Arcs({required this.color});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(72, 72), painter: _ArcsPainter(color));
}

class _ArcsPainter extends CustomPainter {
  final Color color;
  _ArcsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color.withOpacity(0.10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    for (int i = 0; i < 3; i++) {
      final r = 24.0 + i * 16.0;
      canvas.drawArc(
        Rect.fromCircle(center: Offset(size.width, 0), radius: r),
        math.pi / 2,
        math.pi,
        false,
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_ArcsPainter o) => o.color != color;
}
