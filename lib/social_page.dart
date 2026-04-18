import 'package:flutter/material.dart';
import 'package:routeappyeni/social/home.dart';
import 'package:routeappyeni/social/explore.dart';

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

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: _cardColor,
          child: Column(
            children: [
              // Üst çizgi — ince separator
              Container(height: 1, color: _border),
              TabBar(
                controller: _tabController,
                labelColor: _teal,
                unselectedLabelColor: _textMuted,
                // Tab'ların tüm genişlikte değil label genişliğinde indicator
                indicatorSize: TabBarIndicatorSize.label,
                indicator: UnderlineTabIndicator(
                  borderSide: const BorderSide(color: _teal, width: 2.5),
                  borderRadius: BorderRadius.circular(2),
                ),
                dividerColor:
                    Colors.transparent, // Flutter 3.x'te çift çizgiyi önler
                labelStyle: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  letterSpacing: 0.1,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontWeight: FontWeight.w400,
                  fontSize: 13,
                ),
                // Tab padding — icon ile text arasındaki boşluğu dengeler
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
        Expanded(
          child: ColoredBox(
            color: _bg, // tab içeriği arka planı beyaz yerine hafif krem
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
