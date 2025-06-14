import 'package:flutter/material.dart';
import '../flask_request/api_provider.dart';
import 'routes_tab.dart';
import 'package:routeappyeni/logout.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  final ApiProvider _apiProvider = ApiProvider();
  String _userName = 'Loading...';
  bool _isLoading = true;
  List<Map<String, dynamic>> _routes = [];
  List<Map<String, dynamic>> _activities = [];

  String? _profileImageUrl;
  String? _wallpaperImageUrl;
  String? _userhasbeencountryids;

  late TabController _tabController;

  Future<void> _fetchProfileData() async {
    try {
      final profileData = await _apiProvider.getUserProfile();
      if (profileData != null) {
        setState(() {
          _userName = profileData['user_name'] ?? 'No name';
          _routes =
              List<Map<String, dynamic>>.from(profileData['routes'] ?? []);
          _activities = List<Map<String, dynamic>>.from(
              profileData['recent_activities'] ?? []);
          _profileImageUrl = profileData['profile_image_url'];
          _wallpaperImageUrl = profileData['wallpaper_image_url'];
          _userhasbeencountryids = profileData['visited_country_ids'];
        });
      } else {
        setState(() {
          _userName = 'Error loading profile';
        });
      }
    } catch (e) {
      debugPrint("❌ Hata oluştu: $e");
      setState(() {
        _userName = 'Error: $e';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _fetchProfileData();
    if (_userhasbeencountryids != null) {
      debugPrint("🎯🎯🎯🎯🎯🎯🎯🎯🎯🎯🎯");

      debugPrint(_userhasbeencountryids);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final wallpaperHeight = MediaQuery.of(context).size.height / 5;

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(wallpaperHeight + 110),
        child: AppBar(
          automaticallyImplyLeading: false,
          flexibleSpace: Stack(
            clipBehavior: Clip.none,
            children: [
              // Wallpaper
              Container(
                height: wallpaperHeight,
                width: screenWidth,
                decoration: _wallpaperImageUrl != null
                    ? BoxDecoration(
                        image: DecorationImage(
                          image: NetworkImage(_wallpaperImageUrl!),
                          fit: BoxFit.cover,
                          colorFilter: ColorFilter.mode(
                            Colors.black.withOpacity(0.3),
                            BlendMode.darken,
                          ),
                        ),
                      )
                    : BoxDecoration(color: Colors.grey[300]),
              ),
              // Sağ üstte menü
              Positioned(
                top: 8,
                right: 8,
                child: PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, color: Colors.white),
                  onSelected: (value) {
                    if (value == 'logout') {
                      globalLogout(context);
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'logout', child: Text('Logout')),
                  ],
                ),
              ),
              // Profil fotoğrafı
              Positioned(
                left: 16,
                bottom: -60,
                child: CircleAvatar(
                  radius: 60,
                  backgroundColor: Colors.white,
                  child: CircleAvatar(
                    radius: 56,
                    backgroundImage: (_profileImageUrl != null &&
                            _profileImageUrl!.isNotEmpty)
                        ? NetworkImage(_profileImageUrl!)
                        : null,
                    backgroundColor: Colors.grey[300],
                    child:
                        (_profileImageUrl == null || _profileImageUrl!.isEmpty)
                            ? const Icon(Icons.person,
                                size: 60, color: Colors.white)
                            : null,
                  ),
                ),
              ),
              // Kullanıcı adı
              Positioned(
                left: 140,
                bottom: 12,
                child: Text(
                  _userName,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    shadows: [
                      Shadow(
                          blurRadius: 5,
                          color: Colors.black54,
                          offset: Offset(0, 2))
                    ],
                  ),
                ),
              ),
            ],
          ),
          bottom: TabBar(
            controller: _tabController,
            tabs: const [
              Tab(text: 'Routes'),
              Tab(text: 'Activities'),
            ],
            indicatorColor: Colors.white,
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                buildRoutesTab(
                  context,
                  _routes,
                ),
                buildActivitiesTab(context, _activities),
              ],
            ),
    );
  }
}
