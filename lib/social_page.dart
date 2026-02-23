// lib/social/social_page.dart

import 'package:flutter/material.dart';
import 'package:routeappyeni/social/home.dart';
import 'package:routeappyeni/social/explore.dart';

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
        // Tab bar
        Container(
          color: Colors.white,
          child: TabBar(
            controller: _tabController,
            labelColor: Colors.deepPurple,
            unselectedLabelColor: Colors.grey.shade500,
            indicatorColor: Colors.deepPurple,
            indicatorWeight: 2.5,
            labelStyle: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
            unselectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.normal,
              fontSize: 14,
            ),
            tabs: const [
              Tab(
                icon: Icon(Icons.home_outlined, size: 20),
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