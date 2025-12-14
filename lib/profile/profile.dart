import 'package:flutter/material.dart';
import 'dart:ui'; // Glassmorphism için gerekli
import '../flask_request/api_provider.dart';
import 'package:routeappyeni/auth/logout.dart';

// --- Gerekli Importlar ---
import 'package:routeappyeni/social/funciton/activity_card_module.dart';
import 'package:routeappyeni/social/funciton/comment_model.dart';
import 'package:routeappyeni/map+directions/map/map.dart'; // MapScreen importu
// -------------------------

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
  bool _likeLock = false;

  // Tasarım Sabitleri
  final Color primaryColor = Colors.deepPurple;
  final Color accentColor = Colors.deepPurpleAccent;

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

  Future<void> _fetchProfileData() async {
    try {
      final profileData = await _apiProvider.getUserProfile();
      if (profileData != null) {
        setState(() {
          _userName = profileData['user_name']?.toString() ?? 'No name';
          _profileImageUrl = profileData['profile_image_url']?.toString() ?? '';
          _wallpaperImageUrl =
              profileData['wallpaper_image_url']?.toString() ?? '';

          if (profileData['routes'] is List) {
            _routes = List<Map<String, dynamic>>.from(profileData['routes']);
          }

          if (profileData['recent_activities'] is List) {
            _activities = List<Map<String, dynamic>>.from(
                profileData['recent_activities']);
            _activities = _activities.map((activity) {
              activity['comments'] = (activity['comments'] ?? [])
                  .map((c) => Comment.fromJson(c))
                  .toList();
              return activity;
            }).toList();
          }

          if (profileData['visited_country_ids'] is List) {
            _userhasbeencountryids = List<String>.from(
                profileData['visited_country_ids'].map((e) => e.toString()));
          }
        });
      }
    } catch (e) {
      debugPrint('❌ Profil hatası: $e');
      setState(() {
        _userName = 'Hata oluştu';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _toggleLike(int index) async {
    if (_likeLock) return;
    _likeLock = true;
    final activity = _activities[index];
    final activityId = activity['id'];
    final int validId =
        activityId is int ? activityId : int.parse(activityId.toString());
    final liked = activity['liked_by_user'] ?? false;

    setState(() {
      _activities[index]['liked_by_user'] = !liked;
      _activities[index]['likes'] = (activity['likes'] ?? 0) + (liked ? -1 : 1);
    });

    try {
      await ApiProvider().toggleLike(validId);
    } catch (e) {
      setState(() {
        _activities[index]['liked_by_user'] = liked;
        _activities[index]['likes'] = activity['likes'];
      });
    } finally {
      _likeLock = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final headerHeight = screenHeight * 0.40; // Header biraz daha büyütüldü

    return Scaffold(
      backgroundColor: Colors.grey[50], // Daha temiz arka plan
      body: _isLoading
          ? Center(
              child: CircularProgressIndicator(color: primaryColor),
            )
          : NestedScrollView(
              headerSliverBuilder:
                  (BuildContext context, bool innerBoxIsScrolled) {
                return <Widget>[
                  SliverAppBar(
                    expandedHeight: headerHeight,
                    floating: false,
                    pinned: true,
                    elevation: 0,
                    backgroundColor: primaryColor,
                    flexibleSpace: FlexibleSpaceBar(
                      collapseMode: CollapseMode.parallax, // Parallax efekti
                      background: _buildProfileHeader(),
                    ),
                    actions: [
                      Container(
                        margin: const EdgeInsets.only(right: 16),
                        decoration: BoxDecoration(
                          color: Colors.black26,
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: PopupMenuButton<String>(
                          icon:
                              const Icon(Icons.more_vert, color: Colors.white),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15)),
                          onSelected: (value) {
                            if (value == 'logout') {
                              globalLogout(context);
                            }
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: 'logout',
                              child: Row(
                                children: [
                                  Icon(Icons.logout, color: Colors.red),
                                  SizedBox(width: 10),
                                  Text('Çıkış Yap',
                                      style: TextStyle(color: Colors.red)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SliverPersistentHeader(
                    delegate: _SliverAppBarDelegate(
                      TabBar(
                        controller: _tabController,
                        labelColor: primaryColor,
                        unselectedLabelColor: Colors.grey,
                        indicatorColor: primaryColor,
                        indicatorWeight: 3,
                        indicatorSize: TabBarIndicatorSize.label,
                        labelStyle: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16),
                        tabs: const [
                          Tab(text: "Rotalar"),
                          Tab(text: "Aktiviteler"),
                        ],
                      ),
                    ),
                    pinned: true,
                  ),
                ];
              },
              body: TabBarView(
                controller: _tabController,
                children: [
                  _buildRoutesList(),
                  _buildActivitiesList(),
                ],
              ),
            ),
    );
  }

  // --- MODERN PROFİL BAŞLIĞI ---
  Widget _buildProfileHeader() {
    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Arka Plan Resmi (Wallpaper)
        _wallpaperImageUrl != null && _wallpaperImageUrl!.isNotEmpty
            ? Image.network(
                _wallpaperImageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) => Container(color: Colors.grey[300]),
              )
            : Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.deepPurple.shade800,
                      Colors.deepPurple.shade400
                    ],
                  ),
                ),
              ),

        // Karartma Katmanı (Yazıların okunması için)
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withOpacity(0.1),
                Colors.black.withOpacity(0.6),
              ],
            ),
          ),
        ),

        // 2. Profil İçeriği
        Positioned(
          bottom: 20,
          left: 20,
          right: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min, // İçeriği sıkıştır
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // Profil Fotoğrafı (Kenarlıklı ve Gölgeli)
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          blurRadius: 10,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: CircleAvatar(
                      radius: 45,
                      backgroundColor: Colors.grey[200],
                      backgroundImage: (_profileImageUrl != null &&
                              _profileImageUrl!.isNotEmpty)
                          ? NetworkImage(_profileImageUrl!)
                          : null,
                      child: (_profileImageUrl == null ||
                              _profileImageUrl!.isEmpty)
                          ? Icon(Icons.person,
                              size: 50, color: Colors.grey[400])
                          : null,
                    ),
                  ),
                  const SizedBox(width: 15),

                  // İsim ve Alt Bilgi
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _userName,
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            shadows: [
                              Shadow(blurRadius: 4, color: Colors.black45)
                            ],
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        // İsteğe bağlı unvan veya lokasyon eklenebilir
                        const Text(
                          "Traveler & Explorer",
                          style: TextStyle(color: Colors.white70, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // Bayraklar Listesi
              if (_userhasbeencountryids.isNotEmpty) _buildFlagsRow(),
            ],
          ),
        ),
      ],
    );
  }

  // --- ROTA LİSTESİ ---
  Widget _buildRoutesList() {
    if (_routes.isEmpty) {
      return _buildEmptyState(
          Icons.map_outlined, "Henüz oluşturulmuş rota yok.");
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _routes.length,
      itemBuilder: (context, index) {
        final route = _routes[index];
        final rawId = route['route_id'];

        return Container(
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withOpacity(0.1),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                debugPrint("🔘 Rota tıklandı! Ham ID: $rawId");
                if (rawId != null) {
                  int? routeId;
                  try {
                    routeId = int.parse(rawId.toString());
                  } catch (e) {
                    debugPrint("❌ ID Hatası: $e");
                  }

                  if (routeId != null) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => MapScreen(routeId: routeId!),
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text("Geçersiz Rota ID")),
                    );
                  }
                }
              },
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    // Rota İkonu
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.deepPurple.shade50,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child:
                          Icon(Icons.directions, color: primaryColor, size: 28),
                    ),
                    const SizedBox(width: 16),

                    // Rota Bilgileri
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            route['route_name'] ?? 'İsimsiz Rota',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Rota ID: $rawId',
                            style: TextStyle(
                                color: Colors.grey[500], fontSize: 12),
                          ),
                        ],
                      ),
                    ),

                    // Ok İkonu
                    Icon(Icons.arrow_forward_ios_rounded,
                        color: Colors.grey[300], size: 20),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // --- AKTİVİTE LİSTESİ ---
  Widget _buildActivitiesList() {
    if (_activities.isEmpty) {
      return _buildEmptyState(Icons.history_edu, "Henüz aktivite yok.");
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _activities.length,
      separatorBuilder: (context, index) => const SizedBox(height: 16),
      itemBuilder: (context, index) {
        return ActivityCard(
          activity: _activities[index],
          onLikePressed: () => _toggleLike(index),
          onUserTap: () {},
          onRefreshRequest: () => _fetchProfileData(),
        );
      },
    );
  }

  // --- BAYRAKLAR SATIRI ---
  // --- ARKA PLANSIZ SAF BAYRAK SATIRI ---
  Widget _buildFlagsRow() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Ziyaret Edilen Ülkeler',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 45,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: _userhasbeencountryids.length,
            itemBuilder: (context, index) {
              final id = _userhasbeencountryids[index];
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                // Container'ın rengini ve border'ını kaldırdık
                child: Container(
                  width: 45,
                  height: 45,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    // Sadece çok hafif bir gölge bıraktım ki bayrak havada dursun
                    // İstersen boxShadow: [] yaparak bunu da silebilirsin.
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.15),
                        blurRadius: 5,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/country_flags/$id.png',
                      // BoxFit.cover: Resmi dairenin içine tam yayar (boşluk kalmaz)
                      // Eğer resmin tamamı görünsün istersen burayı BoxFit.contain yapabilirsin
                      fit: BoxFit.cover,
                      errorBuilder: (c, e, s) =>
                          const Icon(Icons.flag, color: Colors.white),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // --- BOŞ DURUM GÖSTERGESİ ---
  Widget _buildEmptyState(IconData icon, String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 80, color: Colors.grey[300]),
          const SizedBox(height: 16),
          Text(
            message,
            style: TextStyle(color: Colors.grey[500], fontSize: 16),
          ),
        ],
      ),
    );
  }
}

// --- YARDIMCI CLASS ---
class _SliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar _tabBar;

  _SliverAppBarDelegate(this._tabBar);

  @override
  double get minExtent =>
      _tabBar.preferredSize.height + 1; // +1 çizgi hatasını önler
  @override
  double get maxExtent => _tabBar.preferredSize.height + 1;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: Colors.white,
      child: Column(
        children: [
          _tabBar,
          const Divider(
              height: 1, thickness: 1, color: Colors.black12), // Alt çizgi
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(_SliverAppBarDelegate oldDelegate) {
    return false;
  }
}
