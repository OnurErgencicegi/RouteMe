// 📁 lib/profile/profile/profile_screen.dart
//
// Değişiklikler:
//   • _outerScrollController eklendi — NestedScrollView outer scroll'u kontrol eder
//   • SliverPersistentHeader(pinned: false) yapıldı — tab bar artık kayabilir
//   • ActivitiesTab'a outerScrollController geçildi
//   • Panel sürüklenince tab bar da birlikte yukarı kayar

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../flask_request/api_provider.dart';
import 'package:routeappyeni/auth/logout.dart';

import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/profile/routes/routes_model.dart';
import 'package:routeappyeni/profile/routes/routes_tab.dart';

import '../moments/moments_tab.dart';
import '../activities/activities_tab.dart';
import 'profile_parser.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealDark = Color(0xFF1E8C7E);
const _bgColor = Color(0xFFF7F5F2);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

// ─────────────────────────────────────────────────────────────────────────────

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

  /// ActivitiesTab içindeki SlidingUpPanel'in dışarıdaki scroll'u sürüklemesi
  /// için paylaşılan controller. Panel yukarı çekilince bu controller üzerinden
  /// NestedScrollView'ın outer scroll'u ilerletilir, tab bar görünümden kayar.
  final ScrollController _outerScrollController = ScrollController();

  ActivityModel? _pendingOpenActivity;

  DateTime? _lastFetchTime;
  static const _refetchThreshold = Duration(minutes: 5);

  final Color primaryColor = _teal;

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
    _outerScrollController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _fetchIfStale();
  }

  void refreshIfNeeded() => _fetchIfStale();

  void _fetchIfStale() {
    final now = DateTime.now();
    if (_lastFetchTime == null ||
        now.difference(_lastFetchTime!) > _refetchThreshold) {
      _fetchProfileData();
    }
  }

  Future<void> _fetchProfileData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      await _ensureValidSession();

      final profileData = await _apiProvider.getUserProfile();
      if (profileData == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final parsedResult = await parseProfileDataInIsolate(profileData);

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

  Future<void> _ensureValidSession() async {
    try {
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) return;
      final expiresAt = session.expiresAt;
      if (expiresAt == null) return;
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      if (expiresAt - now < 60) {
        await Supabase.instance.client.auth.refreshSession();
      }
    } catch (e) {
      debugPrint("⚠️ Session refresh hatası: $e");
    }
  }

  // ─── MomentsTab → ActivitiesTab slider ───────────────────────────────────

  void _handleMomentPlaceTap(ActivityModel activity) {
    _tabController.animateTo(1);
    setState(() => _pendingOpenActivity = activity);
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _pendingOpenActivity = null);
    });
  }

  // ─── Photo upload helpers ─────────────────────────────────────────────────

  Future<File?> _showImageSourceSheet({required String title}) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: _cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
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
                  color: _border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: _teal.withOpacity(0.10),
                  child: const Icon(Icons.photo_library_outlined, color: _teal),
                ),
                title: const Text("Galeriden Seç"),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: _teal.withOpacity(0.10),
                  child: const Icon(Icons.camera_alt_outlined, color: _teal),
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
        source: source, imageQuality: 85, maxWidth: 1080);
    return picked != null ? File(picked.path) : null;
  }

  Future<void> _updateProfilePicture() async {
    final file = await _showImageSourceSheet(title: "Profil Fotoğrafı");
    if (file == null) return;
    setState(() => _isUploadingPfp = true);
    try {
      final newUrl = await _apiProvider.updateProfileImage(
          imageFile: file, imageType: "pfp");
      if (newUrl != null && mounted) {
        setState(() => _profileImageUrl = newUrl);
        _showSnackBar("Profil fotoğrafı güncellendi ✅");
      }
    } catch (_) {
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
          imageFile: file, imageType: "wp");
      if (newUrl != null && mounted) {
        setState(() => _wallpaperImageUrl = newUrl);
        _showSnackBar("Kapak fotoğrafı güncellendi ✅");
      }
    } catch (_) {
      _showSnackBar("Güncelleme başarısız 😞");
    } finally {
      if (mounted) setState(() => _isUploadingWp = false);
    }
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      backgroundColor: _textPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final headerHeight = MediaQuery.of(context).size.height * 0.40;

    return Scaffold(
      backgroundColor: _bgColor,
      body: RefreshIndicator(
        onRefresh: _fetchProfileData,
        color: _teal,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator(color: _teal))
            : NestedScrollView(
                // ── Outer scroll controller — ActivitiesTab ile paylaşılır ──
                controller: _outerScrollController,
                headerSliverBuilder: (_, __) => [
                  SliverAppBar(
                    expandedHeight: headerHeight,
                    pinned: true,
                    backgroundColor: _teal,
                    flexibleSpace: FlexibleSpaceBar(
                      background: _buildProfileHeader(),
                    ),
                    actions: [_buildLogoutButton(context)],
                  ),

                  // ── Tab Bar — pinned: false ──────────────────────────────
                  // pinned: false yapıldı; artık panel sürüklenince
                  // outer scroll ilerleyerek tab bar görünümden kayabilir.
                  SliverPersistentHeader(
                    pinned: false,
                    floating: true,
                    delegate: _SliverTabBarDelegate(
                      TabBar(
                        controller: _tabController,
                        indicatorColor: _teal,
                        indicatorWeight: 2.5,
                        labelColor: _teal,
                        unselectedLabelColor: _textMuted,
                        labelStyle: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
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
                    // ── Tab 0: Routes ──────────────────────────────────────
                    RoutesTab(
                      routes: _routes
                          .map((r) => {
                                'route_id': r.routeId,
                                'route_name': r.routeName,
                              })
                          .toList(),
                    ),

                    // ── Tab 1: Activities ──────────────────────────────────
                    ActivitiesTab(
                      activities: _userActivities,
                      pendingOpenActivity: _pendingOpenActivity,
                      outerScrollController: _outerScrollController,
                    ),

                    // ── Tab 2: Moments (grid) ──────────────────────────────
                    MomentsTab(
                      moments: _userActivities,
                      onPlaceTap: _handleMomentPlaceTap,
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  // ─── Profile Header ───────────────────────────────────────────────────────

  Widget _buildProfileHeader() {
    return Stack(
      fit: StackFit.expand,
      children: [
        _wallpaperImageUrl?.isNotEmpty == true
            ? CachedNetworkImage(
                imageUrl: _wallpaperImageUrl!,
                fit: BoxFit.cover,
                memCacheHeight: 800,
                placeholder: (_, __) => Container(color: _tealDark),
                errorWidget: (_, __, ___) => Container(color: _tealDark),
              )
            : Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_teal, _tealDark],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
              ),
        Container(color: Colors.black.withOpacity(0.28)),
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
                      color: Colors.black.withOpacity(0.35),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.wallpaper, color: Colors.white, size: 16),
                        SizedBox(width: 4),
                        Text("Kapak",
                            style:
                                TextStyle(color: Colors.white, fontSize: 12)),
                      ],
                    ),
                  ),
                ),
        ),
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
                    backgroundColor: Colors.white.withOpacity(0.20),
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
                            color: _teal,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(Icons.camera_alt,
                              color: Colors.white, size: 12),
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

  // ─── Visited country flags ────────────────────────────────────────────────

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
          final id = _visitedCountryIds[i];
          return ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Image.asset(
              'assets/country_flags/$id.png',
              width: 36,
              height: 24,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                width: 36,
                height: 24,
                color: Colors.white.withOpacity(0.20),
                child: const Icon(Icons.flag, size: 16, color: Colors.white54),
              ),
            ),
          );
        },
      ),
    );
  }

  // ─── Logout button ────────────────────────────────────────────────────────

  Widget _buildLogoutButton(BuildContext context) {
    return PopupMenuButton<String>(
      onSelected: (_) => globalLogout(context),
      itemBuilder: (_) =>
          const [PopupMenuItem(value: 'logout', child: Text("Çıkış Yap"))],
    );
  }
}

// ─── Sliver Tab Bar Delegate ──────────────────────────────────────────────────

class _SliverTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;
  const _SliverTabBarDelegate(this.tabBar);

  @override
  double get minExtent => tabBar.preferredSize.height;
  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(_, __, ___) => Container(
        color: _cardColor,
        child: tabBar,
      );

  @override
  bool shouldRebuild(_SliverTabBarDelegate old) => false;
}
