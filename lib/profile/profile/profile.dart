import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../../flask_request/api_provider.dart';
import 'package:routeappyeni/auth/logout.dart';
import 'package:routeappyeni/map+directions/map/map.dart';

// 🔥 YENİ: Sadece Global Model (Hem Grid hem Akış için bunu kullanacağız)
import 'package:routeappyeni/social/funciton/activity_model.dart';

import 'package:routeappyeni/profile/routes/routes_model.dart';

import '../moments/moments_tab.dart';
import '../activities/activities_tab.dart';
import 'profile_parser.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  final ApiProvider _apiProvider = ApiProvider();

  bool _isLoading = true;
  String _userName = '';

  String? _profileImageUrl;
  String? _wallpaperImageUrl;

  List<RouteModel> _routes = [];

  // 🔥 DEĞİŞİKLİK: Eski _activities ve _moments gitti.
  // Artık tek bir liste var. İkisi de buradan beslenecek.
  List<ActivityModel> _userActivities = [];

  List<String> _visitedCountryIds = [];

  late TabController _tabController;

  final Color primaryColor = Colors.deepPurple;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _fetchProfileData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  /// 🔥 OPTIMIZED: Parse JSON in isolate to prevent ANR
  Future<void> _fetchProfileData() async {
    try {
      final profileData = await _apiProvider.getUserProfile();
      if (profileData == null) {
        setState(() => _isLoading = false);
        return;
      }

      // 🔍 RAW BACKEND DEBUG
      final routesJson = profileData['routes'] as List? ?? [];
      final activitiesJson = profileData['recent_activities'] as List? ?? [];
      debugPrint(
          "👤 PROFILE RAW -> routes:${routesJson.length}, activities:${activitiesJson.length}");

      // 🔥 OFFLOAD HEAVY PARSING TO ISOLATE
      // Parser'ı önceki adımda "userActivities" döndürecek şekilde güncellemiştik.
      final parsedResult = await parseProfileDataInIsolate(profileData);

      // 🔍 MODEL DEBUG
      debugPrint(
          "📊 PROFILE MODELS -> routes:${parsedResult.routes.length}, activities:${parsedResult.userActivities.length}");

      if (mounted) {
        setState(() {
          _userName = parsedResult.userName;
          _profileImageUrl = parsedResult.profileImageUrl;
          _wallpaperImageUrl = parsedResult.wallpaperImageUrl;

          _routes = parsedResult.routes;
          _visitedCountryIds = parsedResult.visitedCountryIds;

          // 🔥 TEK KAYNAK: Hem grid hem feed listesi buna eşitlendi
          _userActivities = parsedResult.userActivities;
        });
      }
    } catch (e) {
      debugPrint('❌ Profile fetch error: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final headerHeight = MediaQuery.of(context).size.height * 0.40;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : NestedScrollView(
              headerSliverBuilder: (_, __) => [
                SliverAppBar(
                  expandedHeight: headerHeight,
                  pinned: true,
                  backgroundColor: primaryColor,
                  flexibleSpace: FlexibleSpaceBar(
                    background: _buildProfileHeader(),
                  ),
                  actions: [_buildLogoutButton(context)],
                ),
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _SliverAppBarDelegate(
                    TabBar(
                      controller: _tabController,
                      indicatorColor: primaryColor,
                      tabs: const [
                        Tab(text: "Rotalar"),
                        Tab(text: "Activities"),
                        Tab(icon: Icon(Icons.grid_on)),
                      ],
                    ),
                  ),
                ),
              ],
              body: TabBarView(
                controller: _tabController,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _buildRoutesTab(),

                  // 🔥 Grid Görünümü (Artık Global Model listesi alıyor)
                  ActivitiesTab(activities: _userActivities),

                  // 🔥 Feed Görünümü (Aynı liste)
                  MomentsTab(moments: _userActivities),
                ],
              ),
            ),
    );
  }

  // --- AŞAĞIDAKİ UI KODLARININ HİÇBİRİ DEĞİŞMEDİ ---

  Widget _buildRoutesTab() {
    if (_routes.isEmpty) {
      return _buildEmptyState(Icons.map_outlined, "Henüz rota yok.");
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _routes.length,
      itemBuilder: (_, i) {
        final route = _routes[i];
        return ListTile(
          title: Text(route.routeName),
          subtitle: Text('Rota ID: ${route.routeId}'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => MapScreen(routeId: route.routeId),
            ),
          ),
        );
      },
    );
  }

  Widget _buildProfileHeader() {
    return Stack(
      fit: StackFit.expand,
      children: [
        _wallpaperImageUrl?.isNotEmpty == true
            ? CachedNetworkImage(
                imageUrl: _wallpaperImageUrl!,
                fit: BoxFit.cover,
                memCacheHeight: 800,
                placeholder: (context, url) => Container(
                  color: Colors.deepPurple.shade800,
                  child: const Center(
                    child: CircularProgressIndicator(color: Colors.white24),
                  ),
                ),
                errorWidget: (context, url, error) => Container(
                  color: Colors.deepPurple.shade800,
                ),
              )
            : Container(color: Colors.deepPurple.shade800),
        Container(color: Colors.black38),
        Positioned(
          bottom: 24,
          left: 20,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              CircleAvatar(
                radius: 36,
                backgroundImage: (_profileImageUrl?.isNotEmpty == true ||
                        _wallpaperImageUrl?.isNotEmpty == true)
                    ? CachedNetworkImageProvider(
                        _profileImageUrl ?? _wallpaperImageUrl ?? '',
                      )
                    : null,
                backgroundColor: Colors.grey[300],
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _userName,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildVisitedCountries(),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVisitedCountries() {
    if (_visitedCountryIds.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 28,
      child: ListView.separated(
        shrinkWrap: true,
        primary: false,
        scrollDirection: Axis.horizontal,
        itemCount: _visitedCountryIds.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final countryId = _visitedCountryIds[i];
          final assetPath = 'assets/country_flags/$countryId.png';
          return ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Image.asset(
              assetPath,
              width: 36,
              height: 24,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                width: 36,
                height: 24,
                color: Colors.grey.shade300,
                child: const Icon(Icons.flag, size: 16, color: Colors.grey),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmptyState(IconData icon, String msg) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 50),
          const SizedBox(height: 8),
          Text(msg),
        ],
      ),
    );
  }

  Widget _buildLogoutButton(BuildContext context) {
    return PopupMenuButton<String>(
      onSelected: (_) => globalLogout(context),
      itemBuilder: (_) =>
          const [PopupMenuItem(value: 'logout', child: Text("Çıkış Yap"))],
    );
  }
}

class _SliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;
  _SliverAppBarDelegate(this.tabBar);

  @override
  double get minExtent => tabBar.preferredSize.height;
  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(_, __, ___) => Container(color: Colors.white, child: tabBar);

  @override
  bool shouldRebuild(_) => false;
}
