import 'package:flutter/material.dart';
import '../flask_request/api_provider.dart';
import 'routes_tab.dart';
import 'package:routeappyeni/auth/logout.dart';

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
  List<String> _userhasbeencountryids = [];

  late TabController _tabController;

  Future<void> _fetchProfileData() async {
    try {
      final profileData = await _apiProvider.getUserProfile();
      if (profileData != null) {
        setState(() {
          // user_name'ı doğrudan string olarak alıyoruz (null ise 'No name')
          final rawUserName = profileData['user_name'];
          _userName = rawUserName?.toString() ?? 'No name';
          debugPrint('👤 User name: $_userName');

          // routes array bekliyoruz, gelmezse boş liste ata
          if (profileData['routes'] is List) {
            _routes = List<Map<String, dynamic>>.from(profileData['routes']);
          } else {
            _routes = [];
          }

          // recent_activities array bekliyoruz, gelmezse boş liste ata
          if (profileData['recent_activities'] is List) {
            _activities = List<Map<String, dynamic>>.from(
                profileData['recent_activities']);
          } else {
            _activities = [];
          }

          // profile_image_url ve wallpaper_image_url string olarak alıyoruz
          _profileImageUrl = profileData['profile_image_url']?.toString() ?? '';
          _wallpaperImageUrl =
              profileData['wallpaper_image_url']?.toString() ?? '';

          // visited_country_ids array bekliyoruz, gelmezse boş liste ata
          if (profileData['visited_country_ids'] is List) {
            _userhasbeencountryids = List<String>.from(
                profileData['visited_country_ids'].map((e) => e.toString()));
          } else {
            _userhasbeencountryids = [];
          }
        });
      } else {
        setState(() {
          _userName = 'Error loading profile';
        });
      }
    } catch (e) {
      setState(() {
        _userName = 'Error: $e';
        debugPrint(_userName);
      });
      debugPrint('❌ Profil verisi alınırken hata: $e');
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
        preferredSize: Size.fromHeight(wallpaperHeight + 50),
        child: AppBar(
          automaticallyImplyLeading: false,
          flexibleSpace: Stack(
            clipBehavior: Clip.none,
            children: [
              // Wallpaper
              Container(
                height: wallpaperHeight,
                width: screenWidth,
                decoration:
                    _wallpaperImageUrl != null && _wallpaperImageUrl!.isNotEmpty
                        ? BoxDecoration(
                            image: DecorationImage(
                              image: NetworkImage(_wallpaperImageUrl!),
                              fit: BoxFit.cover,
                              colorFilter: ColorFilter.mode(
                                Colors.black.withOpacity(0.4),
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
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                buildFlagsRow(), // Bayraklar en üstte
                TabBar(
                  controller: _tabController,
                  tabs: const [
                    Tab(text: 'Routes'),
                    Tab(text: 'Activities'),
                  ],
                  indicatorColor: Theme.of(context).primaryColor,
                  labelColor: Theme.of(context).primaryColor,
                  unselectedLabelColor: Colors.grey,
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      buildRoutesTab(context, _routes),
                      buildActivitiesTab(context, _activities),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

// Aynı buildFlagsRow() fonksiyonu:
  Widget buildFlagsRow() {
    if (_userhasbeencountryids.isEmpty) {
      // Liste boşsa sadece bayrakları göster (yoksa boş olur)
      return Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 6,
                runSpacing: 8,
                children: _userhasbeencountryids.map((id) {
                  return Image.asset(
                    'assets/country_flags/$id.png',
                    height: 60,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return const Icon(Icons.flag,
                          size: 60, color: Colors.grey);
                    },
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      );
    } else {
      // Liste boş değilse başlık + bayrakları göster
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              'I have been visited these countries!',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: Colors.deepPurple,
              ),
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 6,
                runSpacing: 8,
                children: _userhasbeencountryids.map((id) {
                  return Image.asset(
                    'assets/country_flags/$id.png',
                    height: 60,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return const Icon(Icons.flag,
                          size: 60, color: Colors.grey);
                    },
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      );
    }
  }
}
