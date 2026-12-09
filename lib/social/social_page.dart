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
              // Yalnızca yazı, alçak sekmeler: içerik için yer kalsın.
              SizedBox(
                height: 40,
                child: TabBar(
                  controller: _tabController,
                  labelColor: const Color(0xFF1C1C1C),
                  unselectedLabelColor: _textMuted,
                  indicatorSize: TabBarIndicatorSize.label,
                  indicator: const UnderlineTabIndicator(
                    borderSide: BorderSide(color: _teal, width: 2.5),
                  ),
                  dividerColor: _border,
                  labelStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    letterSpacing: -0.1,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                    letterSpacing: -0.1,
                  ),
                  tabAlignment: TabAlignment.fill,
                  tabs: const [
                    Tab(text: 'Arkadaşlar'),
                    Tab(text: 'Keşfet'),
                  ],
                ),
              ),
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
