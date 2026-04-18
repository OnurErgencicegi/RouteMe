// lib/profile/profile_screen.dart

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
import 'package:routeappyeni/social/follow_list_sheet.dart';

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

// Profil/kapak fotoğrafı için istemci tarafı limit.
// share_activity.dart ve main.py'daki MAX_UPLOAD_BYTES ile eşleşmeli.
const _maxImageBytes = 5 * 1024 * 1024; // 5 MB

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
  bool _isUpdatingPrivacy = false;

  String _userName = '';
  String? _profileImageUrl;
  String? _wallpaperImageUrl;
  String _biography = '';
  bool _isPrivate = false;
  int _followerCount = 0;
  int _followingCount = 0;
  String _checkinVisibility = 'only_me';
  String _wishlistVisibility = 'only_me';

  List<RouteModel> _routes = [];
  List<ActivityModel> _userActivities = [];
  List<String> _visitedCountryIds = [];

  late TabController _tabController;
  final ScrollController _outerScrollController = ScrollController();
  ActivityModel? _pendingOpenActivity;

  DateTime? _lastFetchTime;
  static const _refetchThreshold = Duration(minutes: 5);

  // ─── Lifecycle ────────────────────────────────────────────────────────────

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

  // ─── Veri çek ─────────────────────────────────────────────────────────────

  Future<void> _fetchProfileData({bool silent = false}) async {
    if (!mounted) return;
    if (!silent) setState(() => _isLoading = true);
    try {
      // _ensureValidSession() KALDIRILDI:
      // ApiProvider.getToken() zaten token yenilemeyi yapıyor.
      // Burada ayrıca çağırmak iki paralel refresh tetikleyebilir
      // (race condition → her ikisi de başarısız olabilir).
      final profileData = await _apiProvider.getUserProfile();
      if (profileData == null) {
        if (mounted && !silent) setState(() => _isLoading = false);
        return;
      }
      final parsed = await parseProfileDataInIsolate(profileData);
      if (mounted) {
        setState(() {
          _userName = parsed.userName;
          _profileImageUrl = parsed.profileImageUrl;
          _wallpaperImageUrl = parsed.wallpaperImageUrl;
          _biography = parsed.biography;
          _isPrivate = parsed.isPrivate;
          _followerCount = parsed.followerCount;
          _followingCount = parsed.followingCount;
          _routes = parsed.routes;
          _visitedCountryIds = parsed.visitedCountryIds;
          _userActivities = parsed.userActivities;
          _checkinVisibility = parsed.checkinVisibility;
          _wishlistVisibility = parsed.wishlistVisibility;
          _lastFetchTime = DateTime.now();
        });
      }
    } catch (e) {
      debugPrint('❌ [PROFILE] Fetch error: $e');
    } finally {
      if (mounted && !silent) setState(() => _isLoading = false);
    }
  }

  // ─── Moment place tap ─────────────────────────────────────────────────────

  void _handleMomentPlaceTap(ActivityModel activity) {
    _tabController.animateTo(1);
    setState(() => _pendingOpenActivity = activity);
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _pendingOpenActivity = null);
    });
  }

  // ─── Gizlilik ─────────────────────────────────────────────────────────────

  Future<void> _togglePrivacy() async {
    final newValue = !_isPrivate;

    if (!newValue) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Hesabı Herkese Aç?',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          content: const Text(
            'Hesabını açık yaparsanız, aktivitelerinizi ve anılarınızı herkes görebilir.',
            style: TextStyle(fontSize: 14, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Vazgeç', style: TextStyle(color: _textMuted)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child:
                  const Text('Evet, Aç', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }

    setState(() => _isUpdatingPrivacy = true);
    final result = await _apiProvider.updateAccountPrivacy(isPrivate: newValue);

    if (result != null && mounted) {
      await _fetchProfileData(silent: true);
      _snack(newValue
          ? '🔒 Hesap gizlendi — sadece takipçiler görebilir'
          : '🌍 Hesap herkese açıldı');
    } else if (mounted) {
      _snack('Güncellenemedi 😞');
    }
    if (mounted) setState(() => _isUpdatingPrivacy = false);
  }

  // ─── Bio düzenle ──────────────────────────────────────────────────────────

  Future<void> _showBioEditSheet() async {
    final controller = TextEditingController(text: _biography);

    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _cardColor,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                    color: _border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const Text('Hakkımda',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary)),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLength: 300,
              maxLines: 4,
              decoration: InputDecoration(
                hintText: 'Kendin hakkında bir şeyler yaz...',
                hintStyle: const TextStyle(color: _textMuted),
                filled: true,
                fillColor: _bgColor,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _border)),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _border)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _teal)),
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              if (_biography.isNotEmpty)
                TextButton.icon(
                  onPressed: () => Navigator.pop(ctx, ''),
                  icon: const Icon(Icons.delete_outline,
                      color: Colors.redAccent, size: 18),
                  label: const Text('Sil',
                      style: TextStyle(color: Colors.redAccent)),
                ),
              const Spacer(),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('İptal', style: TextStyle(color: _textMuted)),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, controller.text.trim()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _teal,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child:
                    const Text('Kaydet', style: TextStyle(color: Colors.white)),
              ),
            ]),
          ],
        ),
      ),
    );

    if (result == null) return;
    final success = await _apiProvider.updateBiography(result);
    if (success && mounted) {
      setState(() => _biography = result);
      _snack(result.isEmpty ? 'Bio silindi' : 'Bio güncellendi ✅');
    } else if (mounted) {
      _snack('Güncellenemedi 😞');
    }
  }

  // ─── Görsel seç ───────────────────────────────────────────────────────────
  // imageQuality + maxWidth ile büyük fotoğraflar picker seviyesinde
  // küçültülür. Picker sonrası byte kontrolü kalan kenar vakaları yakalar.
  Future<File?> _showImageSourceSheet({required String title}) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: _cardColor,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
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
                    color: _border, borderRadius: BorderRadius.circular(2)),
              ),
              Text(title,
                  style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _textPrimary)),
              const SizedBox(height: 16),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: _teal.withOpacity(0.10),
                  child: const Icon(Icons.photo_library_outlined, color: _teal),
                ),
                title: const Text('Galeriden Seç'),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: _teal.withOpacity(0.10),
                  child: const Icon(Icons.camera_alt_outlined, color: _teal),
                ),
                title: const Text('Kamera ile Çek'),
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
    if (picked == null) return null;

    final file = File(picked.path);
    final bytes = await file.length();

    // İstemci tarafı boyut kontrolü — sunucuya göndermeden önce yakala
    if (bytes > _maxImageBytes) {
      if (mounted) {
        _snack(
          'Dosya çok büyük (${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB). '
          'Maksimum 5 MB yüklenebilir.',
        );
      }
      return null;
    }

    return file;
  }

  Future<void> _updateProfilePicture() async {
    if (_isUploadingPfp) return; // çift tap koruması
    final file = await _showImageSourceSheet(title: 'Profil Fotoğrafı');
    if (file == null) return;
    setState(() => _isUploadingPfp = true);
    try {
      final newUrl = await _apiProvider.updateProfileImage(
          imageFile: file, imageType: 'pfp');
      if (newUrl != null && mounted) {
        setState(() => _profileImageUrl = newUrl);
        _snack('Profil fotoğrafı güncellendi ✅');
      }
    } catch (_) {
      _snack('Güncelleme başarısız 😞');
    } finally {
      if (mounted) setState(() => _isUploadingPfp = false);
    }
  }

  Future<void> _updateWallpaper() async {
    if (_isUploadingWp) return; // çift tap koruması
    final file = await _showImageSourceSheet(title: 'Kapak Fotoğrafı');
    if (file == null) return;
    setState(() => _isUploadingWp = true);
    try {
      final newUrl = await _apiProvider.updateProfileImage(
          imageFile: file, imageType: 'wp');
      if (newUrl != null && mounted) {
        setState(() => _wallpaperImageUrl = newUrl);
        _snack('Kapak fotoğrafı güncellendi ✅');
      }
    } catch (_) {
      _snack('Güncelleme başarısız 😞');
    } finally {
      if (mounted) setState(() => _isUploadingWp = false);
    }
  }

  // ─── Snackbar ─────────────────────────────────────────────────────────────

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      backgroundColor: _textPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final headerHeight = MediaQuery.of(context).size.height * 0.40;
    final myUserId = Supabase.instance.client.auth.currentUser?.id ?? '';

    return Scaffold(
      backgroundColor: _bgColor,
      body: RefreshIndicator(
        onRefresh: _fetchProfileData,
        color: _teal,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator(color: _teal))
            : NestedScrollView(
                controller: _outerScrollController,
                headerSliverBuilder: (_, __) => [
                  SliverAppBar(
                    expandedHeight: headerHeight,
                    pinned: true,
                    backgroundColor: _teal,
                    flexibleSpace: FlexibleSpaceBar(
                      background: _buildProfileHeader(myUserId),
                    ),
                    actions: [_buildAppBarActions()],
                  ),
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
                            fontWeight: FontWeight.w700, fontSize: 13),
                        tabs: const [
                          Tab(text: 'Rotalar'),
                          Tab(text: 'Activities'),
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
                    RoutesTab(
                      routes: _routes
                          .map((r) => {
                                'route_id': r.routeId,
                                'route_name': r.routeName,
                              })
                          .toList(),
                    ),
                    ActivitiesTab(
                      activities: _userActivities,
                      pendingOpenActivity: _pendingOpenActivity,
                      outerScrollController: _outerScrollController,
                      isPrivate: _isPrivate,
                      checkinVisibility: _checkinVisibility,
                      wishlistVisibility: _wishlistVisibility,
                    ),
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

  // ─── AppBar aksiyonları ───────────────────────────────────────────────────

  Widget _buildAppBarActions() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _isUpdatingPrivacy
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2),
                ),
              )
            : IconButton(
                onPressed: _togglePrivacy,
                tooltip: _isPrivate ? 'Hesap Gizli' : 'Hesap Açık',
                icon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Icon(
                    _isPrivate ? Icons.lock_rounded : Icons.lock_open_rounded,
                    key: ValueKey(_isPrivate),
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
        PopupMenuButton<String>(
          onSelected: (_) async {
            // ApiProvider.logout() HTTP client'ı kapatır ve
            // Supabase oturumunu sonlandırır.
            await ApiProvider.logout();
            if (context.mounted) globalLogout(context);
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'logout', child: Text('Çıkış Yap')),
          ],
        ),
      ],
    );
  }

  // ─── Profil başlığı ───────────────────────────────────────────────────────

  Widget _buildProfileHeader(String myUserId) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Duvar kağıdı
        _wallpaperImageUrl?.isNotEmpty == true
            ? CachedNetworkImage(
                imageUrl: _wallpaperImageUrl!,
                fit: BoxFit.cover,
                // Duvar kağıdı ekran genişliğini aşmayan bir cache boyutunda tutar
                memCacheWidth: MediaQuery.of(context).size.width.toInt(),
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

        // Kapak değiştir butonu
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
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.35),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.wallpaper, color: Colors.white, size: 16),
                        SizedBox(width: 4),
                        Text('Kapak',
                            style:
                                TextStyle(color: Colors.white, fontSize: 12)),
                      ],
                    ),
                  ),
                ),
        ),

        // İçerik
        Positioned(
          bottom: 24,
          left: 20,
          right: 20,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Avatar + kamera ikonu
              Stack(children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: Colors.white.withOpacity(0.5), width: 2.5),
                  ),
                  child: CircleAvatar(
                    radius: 36,
                    backgroundImage: _profileImageUrl?.isNotEmpty == true
                        ? CachedNetworkImageProvider(
                            _profileImageUrl!,
                            // Avatar 72px çap → 144px @2x yeterli.
                            // Büyük profil fotoğrafları tam çözünürlükte
                            // cache'e girmesin diye maxCacheWidth sınırlı.
                            maxWidth: 144,
                          )
                        : null,
                    backgroundColor: Colors.white.withOpacity(0.20),
                    child: _isUploadingPfp
                        ? const CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2)
                        : (_profileImageUrl == null ||
                                _profileImageUrl!.isEmpty)
                            ? const Icon(Icons.person,
                                size: 34, color: Colors.white54)
                            : null,
                  ),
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
              ]),

              const SizedBox(width: 16),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // İsim + gizlilik rozeti
                    Row(children: [
                      Flexible(
                        child: Text(
                          _userName.isNotEmpty ? _userName : '...',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: -0.3,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (_isPrivate) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.35),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: Colors.white.withOpacity(0.30),
                                width: 1),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_rounded,
                                  color: Colors.white, size: 10),
                              SizedBox(width: 3),
                              Text('Gizli',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ],
                    ]),

                    // Bio (tıklanabilir)
                    GestureDetector(
                      onTap: _showBioEditSheet,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                _biography.isNotEmpty
                                    ? _biography
                                    : 'Bio ekle...',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _biography.isNotEmpty
                                      ? Colors.white.withOpacity(0.90)
                                      : Colors.white.withOpacity(0.50),
                                  fontStyle: _biography.isEmpty
                                      ? FontStyle.italic
                                      : FontStyle.normal,
                                  height: 1.4,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(Icons.edit,
                                size: 12,
                                color: Colors.white.withOpacity(0.55)),
                          ],
                        ),
                      ),
                    ),

                    // Takipçi / Takip sayıları
                    FollowStatChips(
                      followerCount: _followerCount,
                      followingCount: _followingCount,
                      targetUserId: myUserId,
                      canView: true,
                      isOwnProfile: true,
                    ),

                    // Ülke bayrakları
                    if (_visitedCountryIds.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _buildVisitedCountries(),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ─── Bayraklar ────────────────────────────────────────────────────────────

  Widget _buildVisitedCountries() {
    return SizedBox(
      height: 26,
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
              width: 34,
              height: 22,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                width: 34,
                height: 22,
                color: Colors.white.withOpacity(0.20),
                child: const Icon(Icons.flag, size: 14, color: Colors.white54),
              ),
            ),
          );
        },
      ),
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
  Widget build(_, __, ___) => Container(color: _cardColor, child: tabBar);

  @override
  bool shouldRebuild(_SliverTabBarDelegate old) => false;
}
