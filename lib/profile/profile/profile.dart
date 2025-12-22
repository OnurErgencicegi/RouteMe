import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../flask_request/api_provider.dart';
import 'package:routeappyeni/auth/logout.dart';
import 'package:routeappyeni/social/funciton/comment_model.dart';
import 'package:routeappyeni/map+directions/map/map.dart'; // MapScreen için gerekli

// --- YENİ MODÜLLER ---
import '../moments/moments_tab.dart';
import "../globe/globe_tab.dart";
// ---------------------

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
  List<Map<String, dynamic>> _activities = []; // tüm aktiviteler (Globe için)
  List<Map<String, dynamic>> _moments = []; // sadece post (Moments tab)
  Set<Marker> _visitedMarkers = {};

  String? _profileImageUrl;
  String? _wallpaperImageUrl;
  List<String> _userhasbeencountryids = [];

  late TabController _tabController;
  bool _likeLock = false;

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
            // raw list
            final allActivities = List<Map<String, dynamic>>.from(
                profileData['recent_activities']);

            // 1) Globe için tüm aktiviteler
            _activities = allActivities;

            // 2) Moments tab için sadece post olanlar
            _moments = allActivities
                .where((a) => a['activity_type'] == 'post')
                .toList();

            // 3) Comments parse (sadece moments)
            _moments = _moments.map((activity) {
              activity['comments'] = (activity['comments'] ?? [])
                  .map((c) => Comment.fromJson(c))
                  .toList();
              return activity;
            }).toList();

            // 4) Markers -> aktiviteler üzerinden
            _visitedMarkers = _activities.map((activity) {
              // robust latitude/longitude extraction with fallbacks
              final latRaw = activity['latitude'] ??
                  activity['lat'] ??
                  activity['coord_lat'] ??
                  activity['coordLatitude'];
              final lngRaw = activity['longitude'] ??
                  activity['lng'] ??
                  activity['lon'] ??
                  activity['coord_lng'] ??
                  activity['coordLongitude'];

              final double lat =
                  double.tryParse(latRaw?.toString() ?? '') ?? 41.0082;
              final double lng =
                  double.tryParse(lngRaw?.toString() ?? '') ?? 28.9784;

              // activity id fallback: activity_id or id or coord_id
              final String markerIdStr = (activity['activity_id'] ??
                      activity['id'] ??
                      activity['coord_id'] ??
                      DateTime.now().microsecondsSinceEpoch)
                  .toString();

              return Marker(
                markerId: MarkerId(markerIdStr),
                position: LatLng(lat, lng),
                infoWindow: InfoWindow(
                  title: activity['name']?.toString() ?? 'Unknown',
                  snippet: activity['created_at']?.toString() ?? '',
                ),
                icon: BitmapDescriptor.defaultMarkerWithHue(
                    BitmapDescriptor.hueViolet),
              );
            }).toSet();
          }

          if (profileData['visited_country_ids'] is List) {
            _userhasbeencountryids = List<String>.from(
                profileData['visited_country_ids'].map((e) => e.toString()));
          }
        });
      }
    } catch (e) {
      debugPrint('❌ Profil hatası: $e');
      setState(() => _userName = 'Hata oluştu');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _toggleLike(int index) async {
    if (_likeLock) return;
    _likeLock = true;

    // toggle moments list (moments tab shows posts and has like UI)
    final activity = _moments[index];

    // id fallback: activity_id veya id
    final activityIdRaw = activity['activity_id'] ?? activity['id'];
    final int validId = activityIdRaw is int
        ? activityIdRaw
        : int.tryParse(activityIdRaw?.toString() ?? '') ?? -1;

    if (validId == -1) {
      _likeLock = false;
      return;
    }

    final liked = activity['liked_by_user'] ?? false;

    setState(() {
      _moments[index]['liked_by_user'] = !liked;
      _moments[index]['likes'] = (activity['likes'] ?? 0) + (liked ? -1 : 1);
    });

    try {
      await ApiProvider().toggleLike(validId);
    } catch (e) {
      // rollback on error
      setState(() {
        _moments[index]['liked_by_user'] = liked;
        _moments[index]['likes'] = activity['likes'];
      });
    } finally {
      _likeLock = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final headerHeight = screenHeight * 0.40;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : NestedScrollView(
              headerSliverBuilder: (context, innerBoxIsScrolled) {
                return <Widget>[
                  SliverAppBar(
                    expandedHeight: headerHeight,
                    floating: false,
                    pinned: true,
                    backgroundColor: primaryColor,
                    flexibleSpace: FlexibleSpaceBar(
                      collapseMode: CollapseMode.parallax,
                      background: _buildProfileHeader(),
                    ),
                    actions: [
                      _buildLogoutButton(context),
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
                        labelStyle:
                            const TextStyle(fontWeight: FontWeight.bold),
                        tabs: const [
                          Tab(text: "Rotalar"),
                          Tab(text: "Activities"),
                          Tab(icon: Icon(Icons.grid_on)),
                        ],
                      ),
                    ),
                    pinned: true,
                  ),
                ];
              },
              body: TabBarView(
                controller: _tabController,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  // 1. TAB: ROTALAR
                  _buildRoutesTab(),

                  // 2. TAB: GLOBE -> artık activities ile çalışır
                  GlobeTab(
                    visitedMarkers: _visitedMarkers,
                    activities: _activities,
                  ),

                  // 3. TAB: MOMENTS -> sadece post'lar
                  MomentsTab(
                    moments: _moments,
                    onLikeToggle: _toggleLike,
                  ),
                ],
              ),
            ),
    );
  }

  // --- TAB 1: ROTALAR (Senin Orijinal Kodun, Dokunulmadı) ---
  Widget _buildRoutesTab() {
    if (_routes.isEmpty) {
      return _buildEmptyState(Icons.map_outlined, "Henüz rota yok.");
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
                  offset: const Offset(0, 4)),
            ],
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.all(12),
            leading: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.deepPurple.shade50,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.directions, color: primaryColor),
            ),
            title: Text(route['route_name'] ?? 'İsimsiz Rota',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('Rota ID: $rawId'),
            trailing: Icon(Icons.arrow_forward_ios_rounded,
                color: Colors.grey[300], size: 20),
            onTap: () {
              if (rawId != null) {
                int? routeId = int.tryParse(rawId.toString());
                if (routeId != null) {
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (context) => MapScreen(routeId: routeId)));
                }
              }
            },
          ),
        );
      },
    );
  }

  // --- HEADER VE YARDIMCILAR ---
  Widget _buildProfileHeader() {
    return Stack(
      fit: StackFit.expand,
      children: [
        _wallpaperImageUrl != null && _wallpaperImageUrl!.isNotEmpty
            ? Image.network(_wallpaperImageUrl!, fit: BoxFit.cover)
            : Container(color: Colors.deepPurple.shade800),
        Container(color: Colors.black38),
        Positioned(
          bottom: 20,
          left: 20,
          right: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                        color: Colors.white, shape: BoxShape.circle),
                    child: CircleAvatar(
                      radius: 45,
                      backgroundImage: (_profileImageUrl != null &&
                              _profileImageUrl!.isNotEmpty)
                          ? NetworkImage(_profileImageUrl!)
                          : null,
                      child: _profileImageUrl == null
                          ? const Icon(Icons.person)
                          : null,
                    ),
                  ),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _userName,
                          style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: Colors.white),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const Text(
                          "Global Traveler",
                          style: TextStyle(color: Colors.white70, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 15),
              if (_userhasbeencountryids.isNotEmpty) _buildFlagsRow(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFlagsRow() {
    return SizedBox(
      height: 40,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: _userhasbeencountryids.length,
        itemBuilder: (context, index) {
          final id = _userhasbeencountryids[index];
          return Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ClipOval(
              child: Image.asset(
                'assets/country_flags/$id.png',
                width: 40,
                height: 40,
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) =>
                    const Icon(Icons.flag, color: Colors.white),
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
            children: [Icon(icon, size: 50, color: Colors.grey), Text(msg)]));
  }

  Widget _buildLogoutButton(BuildContext context) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, color: Colors.white),
      onSelected: (val) => val == 'logout' ? globalLogout(context) : null,
      itemBuilder: (context) =>
          [const PopupMenuItem(value: 'logout', child: Text("Çıkış Yap"))],
    );
  }
}

class _SliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar _tabBar;
  _SliverAppBarDelegate(this._tabBar);
  @override
  double get minExtent => _tabBar.preferredSize.height;
  @override
  double get maxExtent => _tabBar.preferredSize.height;
  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(color: Colors.white, child: _tabBar);
  }

  @override
  bool shouldRebuild(oldDelegate) => false;
}
