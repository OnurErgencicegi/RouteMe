// lib/social/social_page.dart

import 'package:flutter/material.dart';
import 'package:routeappyeni/social/home.dart';
import 'package:routeappyeni/social/explore.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textMuted = Color(0xFF9B9B9B);

// ─────────────────────────────────────────────────────────────────────────────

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
        // Tab bar — color sadece decoration içinde, dışarıda yok
        Container(
          decoration: BoxDecoration(
            color: _cardColor,
            border: const Border(bottom: BorderSide(color: _border, width: 1)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: TabBar(
            controller: _tabController,
            labelColor: _teal,
            unselectedLabelColor: _textMuted,
            indicatorColor: _teal,
            indicatorWeight: 2.5,
            labelStyle: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
            unselectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.w400,
              fontSize: 13,
            ),
            tabs: const [
              Tab(
                icon: Icon(Icons.people_outline_rounded, size: 20),
                text: 'Arkadaşlar',
              ),
              Tab(
                icon: Icon(Icons.explore_outlined, size: 20),
                text: 'Keşfet',
              ),
            ],
          ),
        ),

        // Tab içerikleri
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: const [
              HomeFeedPage(),
              ExploreOptimized(),
            ],
          ),
        ),
      ],
    );
  }
}
