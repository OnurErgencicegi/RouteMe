import 'package:flutter/material.dart';
import 'package:routeappyeni/social/home.dart';
import 'package:routeappyeni/social/explore.dart';
import 'package:routeappyeni/social/search_overlay.dart';

const _teal = Color(0xFF2BAE9A);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textMuted = Color(0xFF9B9B9B);
const _bg = Color(0xFFF7F6F3);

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

  void _openSearch() {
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

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // ── Arama çubuğu (tıklanabilir, kalması gereken alan input) ────────────────────
        Container(
          color: _cardColor,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: GestureDetector(
            onTap: _openSearch,
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: _bg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _border),
              ),
              child: const Row(
                children: [
                  SizedBox(width: 10),
                  Icon(Icons.search_rounded, size: 18, color: _textMuted),
                  SizedBox(width: 8),
                  Text(
                    'Rotalar, kullanıcılar ra...',
                    style: TextStyle(fontSize: 14, color: _textMuted),
                  ),
                ],
              ),
            ),
          ),
        ),

        // ── Tab Bar ───────────────────────────────────────────────────────
        Container(
          color: _cardColor,
          child: Column(
            children: [
              Container(height: 1, color: _border),
              TabBar(
                controller: _tabController,
                labelColor: _teal,
                unselectedLabelColor: _textMuted,
                indicatorSize: TabBarIndicatorSize.label,
                indicator: UnderlineTabIndicator(
                  borderSide: const BorderSide(color: _teal, width: 2.5),
                  borderRadius: BorderRadius.circular(2),
                ),
                dividerColor: Colors.transparent,
                labelStyle: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  letterSpacing: 0.1,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontWeight: FontWeight.w400,
                  fontSize: 13,
                ),
                tabAlignment: TabAlignment.fill,
                tabs: const [
                  Tab(
                    iconMargin: EdgeInsets.only(bottom: 4),
                    icon: Icon(Icons.people_outline_rounded, size: 20),
                    text: 'Arkadaşlar',
                  ),
                  Tab(
                    iconMargin: EdgeInsets.only(bottom: 4),
                    icon: Icon(Icons.explore_outlined, size: 20),
                    text: 'Keşfet',
                  ),
                ],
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
