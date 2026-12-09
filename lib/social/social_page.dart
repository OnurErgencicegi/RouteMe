import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:routeappyeni/social/home.dart';
import 'package:routeappyeni/social/explore.dart';
import 'package:routeappyeni/social/search_overlay.dart';

const _teal = Color(0xFF2BAE9A);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textMuted = Color(0xFF9B9B9B);
const _bg = Color(0xFFF7F6F3);

/// Arama sayfasını açar (kullanıcılar, mekânlar, rotalar).
void openSocialSearch(BuildContext context) {
  Navigator.of(context).push(
    PageRouteBuilder(
      pageBuilder: (_, __, ___) => const SearchOverlay(),
      transitionsBuilder: (_, animation, __, child) {
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, -0.04),
              end: Offset.zero,
            ).animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOut)),
            child: child,
          ),
        );
      },
      transitionDuration: const Duration(milliseconds: 220),
    ),
  );
}

class SocialPage extends StatefulWidget {
  const SocialPage({Key? key}) : super(key: key);

  @override
  State<SocialPage> createState() => _SocialPageState();
}

class _SocialPageState extends State<SocialPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // ── Tab Bar ───────────────────────────────────────────────────────
        Container(
          color: _cardColor,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: _FeedSwitch(controller: _tabController),
              ),
              Container(height: 1, color: _border),
            ],
          ),
        ),

        // ── Tab İçerikleri ────────────────────────────────────────────────
        Expanded(
          child: ColoredBox(
            color: _bg,
            child: TabBarView(
              controller: _tabController,
              children: const [
                HomeFeedPage(),
                ExploreOptimized(),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Arkadaşlar / Keşfet geçişi. Üstündeki arama çubuğuyla aynı dil: 40 yükseklik,
/// aynı gri zemin, tam yuvarlak uçlar. Beyaz "baş" seçili bölümün altında durur
/// ve sayfa parmakla kaydırılırken onunla birlikte kayar; yolun ortasında
/// hafifçe uzayıp varınca toparlanır.
class _FeedSwitch extends StatelessWidget {
  final TabController controller;
  const _FeedSwitch({required this.controller});

  static const _track = Color(0xFFF1F3F5);
  static const _ink = Color(0xFF1C1C1C);
  static const _muted = Color(0xFF8A9199);
  static const _teal = Color(0xFF2BAE9A);

  static const _items = <(String, IconData)>[
    ('Arkadaşlar', Icons.people_alt_rounded),
    ('Keşfet', Icons.public_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final Animation<double> anim = controller.animation!;
    return SizedBox(
      height: 40,
      child: LayoutBuilder(
        builder: (context, box) {
          const double pad = 3;
          final double seg = (box.maxWidth - pad * 2) / _items.length;
          return AnimatedBuilder(
            animation: anim,
            builder: (context, _) {
              final double v =
                  anim.value.clamp(0.0, (_items.length - 1).toDouble());
              // Yol ortasında en fazla 14 px uzar.
              final double stretch = 14 * math.sin(math.pi * (v - v.floor()));
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: _track,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Stack(
                  children: [
                    // Baş: uzarken genişliği gerçekten değişir (ölçekleme
                    // köşeleri eğriltiyordu), raydan dışarı taşmaz.
                    Positioned(
                      left: (pad + v * seg - stretch / 2)
                          .clamp(pad, box.maxWidth - pad - seg - stretch),
                      top: pad,
                      bottom: pad,
                      width: seg + stretch,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.all(Radius.circular(17)),
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x14000000),
                              blurRadius: 6,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Yazılar rayın tamamını kaplar: dikeyde tam ortada.
                    Positioned.fill(
                      child: Row(
                        children: [
                          for (var i = 0; i < _items.length; i++)
                            Expanded(
                              child: _label(i, (1 - (v - i).abs()).clamp(0, 1)),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// [t] 1: tam seçili, 0: seçili değil.
  Widget _label(int i, double t) {
    final (String text, IconData icon) = _items[i];
    return Semantics(
      button: true,
      selected: t > 0.5,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (controller.index == i) return;
          HapticFeedback.selectionClick();
          controller.animateTo(i,
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic);
        },
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: Color.lerp(_muted, _teal, t)),
            const SizedBox(width: 6),
            Text(
              text,
              style: TextStyle(
                fontSize: 14,
                height: 1.15,
                letterSpacing: -0.1,
                fontWeight: t > 0.5 ? FontWeight.w700 : FontWeight.w600,
                color: Color.lerp(_muted, _ink, t),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
