import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../flask_request/api_provider.dart';
import 'package:routeappyeni/auth/logout.dart';
import 'package:routeappyeni/map+directions/map/map.dart';

import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/profile/routes/routes_model.dart';

import '../moments/moments_tab.dart';
import '../activities/activities_tab.dart';
import 'profile_parser.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => ProfileScreenState();
}

class ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final ApiProvider _apiProvider = ApiProvider();
  final ImagePicker _picker = ImagePicker();

  bool _isLoading = true;
  bool _isUploadingPfp = false;
  bool _isUploadingWp = false;

  String _userName = '';
  String? _profileImageUrl;
  String? _wallpaperImageUrl;

  List<RouteModel> _routes = [];
  List<ActivityModel> _userActivities = [];
  List<String> _visitedCountryIds = [];

  late TabController _tabController;

  // Son başarılı fetch zamanı — 5 dakika geçmediyse API'ye gitme
  DateTime? _lastFetchTime;
  static const _refetchThreshold = Duration(minutes: 5);

  final Color primaryColor = Colors.deepPurple;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addObserver(this);
    _fetchProfileData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // ─── App arka plandan öne gelince refresh ────────────────────────────────
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _fetchIfStale();
    }
  }

  // main.dart'tan tab değişince çağrılır
  void refreshIfNeeded() => _fetchIfStale();

  void _fetchIfStale() {
    final now = DateTime.now();
    if (_lastFetchTime == null ||
        now.difference(_lastFetchTime!) > _refetchThreshold) {
      debugPrint("🔄 Profile stale, yeniden çekiliyor...");
      _fetchProfileData();
    }
  }

  // ─── Token refresh + veri çekme ─────────────────────────────────────────
  Future<void> _fetchProfileData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      await _ensureValidSession();

      final profileData = await _apiProvider.getUserProfile();

      if (profileData == null) {
        debugPrint("⚠️ getUserProfile null döndü — token geçersiz olabilir");
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final routesJson = profileData['routes'] as List? ?? [];
      final activitiesJson = profileData['recent_activities'] as List? ?? [];
      debugPrint(
          "👤 PROFILE RAW -> routes:${routesJson.length}, activities:${activitiesJson.length}");

      final parsedResult = await parseProfileDataInIsolate(profileData);

      debugPrint(
          "📊 PROFILE MODELS -> routes:${parsedResult.routes.length}, activities:${parsedResult.userActivities.length}");

      if (mounted) {
        setState(() {
          _userName = parsedResult.userName;
          _profileImageUrl = parsedResult.profileImageUrl;
          _wallpaperImageUrl = parsedResult.wallpaperImageUrl;
          _routes = parsedResult.routes;
          _visitedCountryIds = parsedResult.visitedCountryIds;
          _userActivities = parsedResult.userActivities;
          _lastFetchTime = DateTime.now();
        });
      }
    } catch (e) {
      debugPrint('❌ Profile fetch error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Access token expire olduysa Supabase'den refresh eder.
  Future<void> _ensureValidSession() async {
    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) return;

      final expiresAt = session.expiresAt;
      if (expiresAt == null) return;

      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      const bufferSeconds = 60;

      if (expiresAt - now < bufferSeconds) {
        debugPrint("🔄 Token expire yakın, refresh ediliyor...");
        await Supabase.instance.client.auth.refreshSession();
        debugPrint("✅ Token refresh başarılı");
      }
    } catch (e) {
      debugPrint("⚠️ Session refresh hatası: $e");
    }
  }

  // ─── Fotoğraf Seçme ve Yükleme ──────────────────────────────────────────

  Future<File?> _showImageSourceSheet({required String title}) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFEDE7F6),
                  child: Icon(Icons.photo_library_outlined,
                      color: Colors.deepPurple),
                ),
                title: const Text("Galeriden Seç"),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFEDE7F6),
                  child:
                      Icon(Icons.camera_alt_outlined, color: Colors.deepPurple),
                ),
                title: const Text("Kamera ile Çek"),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );

    if (source == null) return null;

    final XFile? picked = await _picker.pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1080,
    );

    return picked != null ? File(picked.path) : null;
  }

  Future<void> _updateProfilePicture() async {
    final file = await _showImageSourceSheet(title: "Profil Fotoğrafı");
    if (file == null) return;

    setState(() => _isUploadingPfp = true);
    try {
      final newUrl = await _apiProvider.updateProfileImage(
        imageFile: file,
        imageType: "pfp",
      );
      if (newUrl != null && mounted) {
        setState(() => _profileImageUrl = newUrl);
        _showSnackBar("Profil fotoğrafı güncellendi ✅");
      }
    } catch (e) {
      debugPrint("❌ PFP update error: $e");
      _showSnackBar("Güncelleme başarısız 😞");
    } finally {
      if (mounted) setState(() => _isUploadingPfp = false);
    }
  }

  Future<void> _updateWallpaper() async {
    final file = await _showImageSourceSheet(title: "Kapak Fotoğrafı");
    if (file == null) return;

    setState(() => _isUploadingWp = true);
    try {
      final newUrl = await _apiProvider.updateProfileImage(
        imageFile: file,
        imageType: "wp",
      );
      if (newUrl != null && mounted) {
        setState(() => _wallpaperImageUrl = newUrl);
        _showSnackBar("Kapak fotoğrafı güncellendi ✅");
      }
    } catch (e) {
      debugPrint("❌ WP update error: $e");
      _showSnackBar("Güncelleme başarısız 😞");
    } finally {
      if (mounted) setState(() => _isUploadingWp = false);
    }
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  // ─── Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final headerHeight = MediaQuery.of(context).size.height * 0.40;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: RefreshIndicator(
        onRefresh: _fetchProfileData,
        color: primaryColor,
        child: _isLoading
            ? Center(
                child: CircularProgressIndicator(color: primaryColor),
              )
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
                    ActivitiesTab(activities: _userActivities),
                    MomentsTab(moments: _userActivities),
                  ],
                ),
              ),
      ),
    );
  }

  // ─── Profile Header ──────────────────────────────────────────────────────

  Widget _buildProfileHeader() {
    return Stack(
      fit: StackFit.expand,
      children: [
        _wallpaperImageUrl?.isNotEmpty == true
            ? CachedNetworkImage(
                imageUrl: _wallpaperImageUrl!,
                fit: BoxFit.cover,
                memCacheHeight: 800,
                placeholder: (_, __) => Container(
                  color: Colors.deepPurple.shade800,
                  child: const Center(
                    child: CircularProgressIndicator(color: Colors.white24),
                  ),
                ),
                errorWidget: (_, __, ___) =>
                    Container(color: Colors.deepPurple.shade800),
              )
            : Container(color: Colors.deepPurple.shade800),

        Container(color: Colors.black38),

        // Kapak düzenle butonu
        Positioned(
          top: 12,
          right: 12,
          child: _isUploadingWp
              ? const SizedBox(
                  width: 32,
                  height: 32,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2.5),
                )
              : GestureDetector(
                  onTap: _updateWallpaper,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.black45,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.wallpaper, color: Colors.white, size: 16),
                        SizedBox(width: 4),
                        Text(
                          "Kapak",
                          style: TextStyle(color: Colors.white, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
        ),

        // Profil bilgileri
        Positioned(
          bottom: 24,
          left: 20,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Stack(
                children: [
                  CircleAvatar(
                    radius: 36,
                    backgroundImage: (_profileImageUrl?.isNotEmpty == true)
                        ? CachedNetworkImageProvider(_profileImageUrl!)
                        : (_wallpaperImageUrl?.isNotEmpty == true)
                            ? CachedNetworkImageProvider(_wallpaperImageUrl!)
                            : null,
                    backgroundColor: Colors.grey[300],
                    child: _isUploadingPfp
                        ? const CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2)
                        : null,
                  ),
                  if (!_isUploadingPfp)
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: GestureDetector(
                        onTap: _updateProfilePicture,
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.deepPurple,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(
                            Icons.camera_alt,
                            color: Colors.white,
                            size: 12,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _userName.isNotEmpty ? _userName : "...",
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

  // ─── Diğer Widgetlar ─────────────────────────────────────────────────────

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
          return ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Image.asset(
              'assets/country_flags/$countryId.png',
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

// ─── Sliver Delegate ─────────────────────────────────────────────────────────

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


