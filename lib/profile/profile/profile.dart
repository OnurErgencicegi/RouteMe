import 'package:routeappyeni/achievements/achievements.dart';
// lib/profile/profile_screen.dart

import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:image_picker/image_picker.dart';
import 'package:routeappyeni/globals.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../flask_request/api_provider.dart';
import 'package:routeappyeni/auth/logout.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/profile/routes/routes_model.dart';
import 'package:routeappyeni/profile/routes/routes_tab.dart';
import 'package:routeappyeni/social/follow_list_sheet.dart';

import '../moments/moments_tab.dart';
import 'package:image_cropper/image_cropper.dart';
import '../activities/activities_tab.dart';
import 'profile_parser.dart';
import 'sheets/blocked_and_support_sheets.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealDark = Color(0xFF1E8C7E);
const _bgColor = Color(0xFFF4F6F8);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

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
  List<ActivityModel> _userMoments = [];

  List<String> _visitedCountryIds = [];

  /// Bulunulan şehirde kazanılmış başarımlar; biyonun en altında gösterilir.
  List<Achievement> _earned = [];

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
    _loadAchievements();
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
      final profileData = await _apiProvider.getUserProfile();
      debugPrint(
          'moments length: ${(profileData?["moments"] as List?)?.length}');
      debugPrint(
          'first moment: ${(profileData?["moments"] as List?)?.firstOrNull}');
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
          _userMoments = parsed.userMoments;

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
    if (_isUploadingPfp) return;
    final raw = await _showImageSourceSheet(title: 'Profil Fotoğrafı');
    if (raw == null) return;

    // ✅ Crop ekranı aç
    final file = await _cropImage(file: raw, isWallpaper: false);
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
    if (_isUploadingWp) return;
    final raw = await _showImageSourceSheet(title: 'Kapak Fotoğrafı');
    if (raw == null) return;

    // ✅ Crop ekranı aç
    final file = await _cropImage(file: raw, isWallpaper: true);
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

  // ─── Crop ─────────────────────────────────────────────────────────────────
  Future<File?> _cropImage({
    required File file,
    required bool isWallpaper,
  }) async {
    // ✅ Wallpaper için ekranın gerçek header oranını hesapla
    CropAspectRatio? aspectRatio;
    CropAspectRatioPreset preset = CropAspectRatioPreset.original;

    if (isWallpaper) {
      final size = MediaQuery.of(context).size;
      final headerH = size.height * 0.40;
      final headerW = size.width;
      aspectRatio = CropAspectRatio(ratioX: headerW, ratioY: headerH);
      preset = CropAspectRatioPreset.original; // ✅ custom → original
    }

    final cropped = await ImageCropper().cropImage(
      sourcePath: file.path,
      aspectRatio: aspectRatio,
      compressQuality: 88,
      maxWidth: isWallpaper ? 1920 : 800,
      maxHeight: isWallpaper ? 1080 : 800,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: isWallpaper ? 'Kapak Fotoğrafı' : 'Profil Fotoğrafı',
          toolbarColor: _teal,
          toolbarWidgetColor: Colors.white,
          activeControlsWidgetColor: _teal,
          backgroundColor: Colors.black,
          initAspectRatio: preset,
          lockAspectRatio: true,
          hideBottomControls: true, // ✅ false → true
          showCropGrid: false,
        ),
        IOSUiSettings(
          title: isWallpaper ? 'Kapak Fotoğrafı' : 'Profil Fotoğrafı',
          aspectRatioLockEnabled: true,
          resetAspectRatioEnabled: false,
          aspectRatioPickerButtonHidden: true,
        ),
      ],
    );

    return cropped != null ? File(cropped.path) : null;
  }
  // ─── Çıkış onay ───────────────────────────────────────────────────────────

  Future<void> _confirmLogout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Çıkış Yap?',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        content: const Text(
          'Hesabından çıkmak istediğine emin misin?',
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
              backgroundColor: _textPrimary,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child:
                const Text('Çıkış Yap', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await globalLogout(context); // tek çağrı yeterli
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
    // Rozet satırı varsa başlık o kadar uzar; yoksa eski yüksekliğinde kalır.
    final headerHeight = MediaQuery.of(context).size.height * 0.40 +
        (_earned.isNotEmpty ? 38 : 0);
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
                      moments: _userMoments,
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
    return PopupMenuButton<String>(
      icon: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black.withOpacity(0.28),
          border: Border.all(color: Colors.white.withOpacity(0.35)),
        ),
        child: const Icon(Icons.more_vert, color: Colors.white, size: 20),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: Colors.white,
      elevation: 8,
      offset: const Offset(0, 48),
      itemBuilder: (_) => [
        // 👤 HESAP AYARLARI
        PopupMenuItem<String>(
          value: 'account',
          child: _PopupRow(
            icon: Icons.person_outline_rounded,
            iconColor: _teal,
            label: 'Hesap Ayarları',
          ),
        ),
        // 🛡️ GÜVENLİK VE DESTEK
        PopupMenuItem<String>(
          value: 'security',
          child: _PopupRow(
            icon: Icons.shield_outlined,
            iconColor: const Color(0xFF5B8DEF),
            label: 'Güvenlik ve Destek',
          ),
        ),
        const PopupMenuDivider(),
        // 🚪 ÇIKIŞ YAP
        PopupMenuItem<String>(
          value: 'logout',
          child: _PopupRow(
            icon: Icons.logout_rounded,
            iconColor: _textMuted,
            label: 'Çıkış Yap',
          ),
        ),
      ],
      onSelected: (value) {
        switch (value) {
          case 'logout':
            _confirmLogout();
            break;
          case 'account':
            showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) => AccountSettingsSheet(
                biography: _biography,
                isPrivate: _isPrivate,
                onEditProfile: _showBioEditSheet,
                onUpdateProfilePicture: _updateProfilePicture, // ✅ YENİ
                onUpdateWallpaper: _updateWallpaper, // ✅ YENİ
                onPrivacyChanged: (val) async {
                  final result =
                      await _apiProvider.updateAccountPrivacy(isPrivate: val);
                  if (result != null && mounted) {
                    await _fetchProfileData(silent: true);
                    _snack(
                        val ? '🔒 Hesap gizlendi' : '🌍 Hesap herkese açıldı');
                  } else if (mounted) {
                    _snack('Güncellenemedi 😞');
                  }
                },
              ),
            );
            break;
          case 'security':
            showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) => SecuritySupportSheet(
                // ✅ YENİ
                onDeactivate: () async {
                  final ok = await _apiProvider.deactivateAccount();
                  if (ok && mounted) {
                    accountStatusNotifier.setDeactivated(); // signOut yerine
                  }
                },
                onDelete: () async {
                  final result = await _apiProvider.requestAccountDeletion();
                  if (result != null && mounted) {
                    // AccountGate yeniden render edilecek, deletionPending ekranı gösterecek
                    accountStatusNotifier.setDeletionPending(
                      deletionDate: result['deletion_date'],
                    );
                  }
                },
              ),
            );
            break;
        }
      },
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
                memCacheWidth: MediaQuery.of(context).size.width.toInt(),
                memCacheHeight: (MediaQuery.of(context).size.height * 0.40)
                    .toInt(), // ✅ 800 → dinamik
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

        // İçerik
        Positioned(
          bottom: 24,
          left: 20,
          right: 20,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Avatar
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

                    // Bio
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

                    // Kazanılan başarımlar: biyonun en altında
                    if (_earned.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _buildEarnedBadges(),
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

  // ─── Başarımlar ───────────────────────────────────────────────────────────

  Future<void> _loadAchievements() async {
    final visits = await fetchVisits();
    if (visits == null) return;
    final all = await computeAll(visits);
    if (!mounted) return;
    // Profilde yalnızca şehir sefirlikleri görünür; diğer başarımlar
    // kazanıldığı an kutlama ekranında ve başarımlar sayfasında gösterilir.
    setState(() => _earned =
        all.where((a) => a.unlocked && a.id.endsWith('_envoy')).toList());
  }

  /// Sefiri olunan şehirler; dokununca kazanılan tüm başarımlar listelenir.
  Widget _buildEarnedBadges() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AchievementsPage()),
      ),
      child: SizedBox(
        height: 30,
        child: ListView.separated(
          shrinkWrap: true,
          primary: false,
          scrollDirection: Axis.horizontal,
          itemCount: _earned.length,
          separatorBuilder: (_, __) => const SizedBox(width: 6),
          itemBuilder: (_, i) => IgnorePointer(
            child: Container(
              padding: const EdgeInsets.fromLTRB(2, 2, 10, 2),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.32),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: Colors.white.withOpacity(0.7)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AchievementBadge(achievement: _earned[i], size: 24),
                  const SizedBox(width: 6),
                  Text(
                    _earned[i].title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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

// ═════════════════════════════════════════════════════════════════════════════
// POPUP MENU SATIR YARDIMCISI
// ═════════════════════════════════════════════════════════════════════════════

class _PopupRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;

  const _PopupRow({
    required this.icon,
    required this.iconColor,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: iconColor.withOpacity(0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: iconColor, size: 17),
      ),
      const SizedBox(width: 12),
      Text(label,
          style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1C1C1C))),
    ]);
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 👤 HESAP AYARLARI SHEET
// ═════════════════════════════════════════════════════════════════════════════

class AccountSettingsSheet extends StatelessWidget {
  final String biography;
  final bool isPrivate;
  final VoidCallback onEditProfile;
  final VoidCallback onUpdateProfilePicture; // ✅ YENİ
  final VoidCallback onUpdateWallpaper; // ✅ YENİ
  final ValueChanged<bool> onPrivacyChanged;

  const AccountSettingsSheet({
    super.key,
    required this.biography,
    required this.isPrivate,
    required this.onEditProfile,
    required this.onUpdateProfilePicture, // ✅ YENİ
    required this.onUpdateWallpaper, // ✅ YENİ
    required this.onPrivacyChanged,
  });

  @override
  Widget build(BuildContext context) {
    return _BaseSheet(
      emoji: '👤',
      title: 'Hesap Ayarları',
      children: [
        _SheetTile(
          icon: Icons.person_outline_rounded,
          iconBg: _teal.withOpacity(0.12),
          iconColor: _teal,
          title: 'Profili Düzenle',
          subtitle: ' bio, profil fotoğrafı ve duvar kağıdı ',
          onTap: () {
            Navigator.pop(context);
            onEditProfile();
          },
        ),
        const _TileDivider(),
        // ✅ YENİ — Profil Fotoğrafı
        _SheetTile(
          icon: Icons.account_circle_outlined,
          iconBg: _teal.withOpacity(0.12),
          iconColor: _teal,
          title: 'Profil Fotoğrafı',
          subtitle: 'Galeriden veya kamerayla değiştir',
          onTap: () {
            Navigator.pop(context);
            onUpdateProfilePicture();
          },
        ),
        const _TileDivider(),
        // ✅ YENİ — Kapak Fotoğrafı
        _SheetTile(
          icon: Icons.wallpaper_rounded,
          iconBg: const Color(0xFF9B59B6).withOpacity(0.12),
          iconColor: const Color(0xFF9B59B6),
          title: 'Kapak Fotoğrafı',
          subtitle: 'Galeriden veya kamerayla değiştir',
          onTap: () {
            Navigator.pop(context);
            onUpdateWallpaper();
          },
        ),
        const _TileDivider(),
        _SheetTile(
          icon: Icons.lock_outline_rounded,
          iconBg: const Color(0xFF5B8DEF).withOpacity(0.12),
          iconColor: const Color(0xFF5B8DEF),
          title: 'Hesap Gizliliği',
          subtitle: isPrivate ? '🔒 Gizli hesap' : '🌍 Açık hesap',
          onTap: () {
            Navigator.pop(context);
            showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) => PrivacyToggleSheet(
                isPrivate: isPrivate,
                onChanged: onPrivacyChanged,
              ),
            );
          },
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 🔒 HESAP GİZLİLİĞİ SHEET
// ═════════════════════════════════════════════════════════════════════════════

class PrivacyToggleSheet extends StatefulWidget {
  final bool isPrivate;
  final ValueChanged<bool> onChanged;

  const PrivacyToggleSheet({
    super.key,
    required this.isPrivate,
    required this.onChanged,
  });

  @override
  State<PrivacyToggleSheet> createState() => _PrivacyToggleSheetState();
}

class _PrivacyToggleSheetState extends State<PrivacyToggleSheet> {
  late bool _isPrivate;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _isPrivate = widget.isPrivate;
  }

  Future<void> _handleToggle(bool val) async {
    if (!val) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Hesabı Herkese Aç?',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          content: const Text(
            'Rota ve aktivitelerinizi herkes görebilir hale gelecek.',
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
      if (ok != true) return;
    }

    setState(() {
      _isPrivate = val;
      _isSaving = true;
    });
    widget.onChanged(val);
    await Future.delayed(const Duration(milliseconds: 700));
    if (mounted) setState(() => _isSaving = false);
  }

  @override
  Widget build(BuildContext context) {
    final accent = _isPrivate ? const Color(0xFF5B8DEF) : _teal;

    return Container(
      decoration: const BoxDecoration(
        color: _bgColor,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
          20, 16, 20, MediaQuery.of(context).viewInsets.bottom + 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                  color: _border, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const Text('Hesap Gizliliği',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                  letterSpacing: -0.3)),
          const SizedBox(height: 6),
          const Text(
            'Hesabını kimlerin görebileceğini buradan ayarlayabilirsin.',
            style: TextStyle(fontSize: 13, color: _textMuted, height: 1.4),
          ),
          const SizedBox(height: 24),
          // Toggle Kartı
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: _cardColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _border),
            ),
            child: Row(children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _isPrivate ? Icons.lock_rounded : Icons.lock_open_rounded,
                  color: accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: Text(
                        _isPrivate ? 'Gizli Hesap' : 'Açık Hesap',
                        key: ValueKey(_isPrivate),
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: _textPrimary),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _isPrivate
                          ? 'Sadece takipçilerin görebilir'
                          : 'Herkes görebilir',
                      style: const TextStyle(fontSize: 12, color: _textMuted),
                    ),
                  ],
                ),
              ),
              _isSaving
                  ? const SizedBox(
                      width: 30,
                      height: 30,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: _teal),
                    )
                  : CupertinoSwitch(
                      value: _isPrivate,
                      activeColor: const Color(0xFF34C759), // iOS yeşili
                      onChanged: _handleToggle,
                    ),
            ]),
          ),
          const SizedBox(height: 12),
          // Bilgi kutusu
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: accent.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 15, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _isPrivate
                        ? 'Gizli hesapta yeni takip istekleri onayını bekler. '
                            'Mevcut takipçilerin içeriklerini görmeye devam eder.'
                        : 'Açık hesapta tüm rota ve aktivitelerin herkese görünür olur.',
                    style: TextStyle(fontSize: 12, color: accent, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// 🛡️ GÜVENLİK VE DESTEK SHEET
// ═════════════════════════════════════════════════════════════════════════════

class SecuritySupportSheet extends StatelessWidget {
  final VoidCallback onDeactivate;
  final VoidCallback onDelete;

  const SecuritySupportSheet({
    super.key,
    required this.onDeactivate,
    required this.onDelete,
  });

  Future<void> _launchMail() async {
    final uri = Uri(
      scheme: 'mailto',
      path: 'support@routemeapi.com',
      queryParameters: {
        'subject': 'Destek / Hata Bildirimi',
        'body': 'Mesajınız:\n\n',
      },
    );
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _launchPrivacy() async {
    final uri = Uri.parse('https://routemeapi.com/privacy');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _confirmDeactivate(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Hesabı Dondur?',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        content: const Text(
          'Hesabın gizlenecek. İstediğin zaman giriş yaparak yeniden aktif edebilirsin.',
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
              backgroundColor: const Color(0xFFE07B39),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Dondur', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok == true) {
      Navigator.pop(context);
      onDeactivate();
    }
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Hesabı Kalıcı Sil',
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFD93B3B))),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Tüm verilerin, rotaların ve anıların kalıcı olarak silinecek. '
                'Bu işlem geri alınamaz.',
                style: TextStyle(fontSize: 14, height: 1.5),
              ),
              const SizedBox(height: 14),
              const Text('Onaylamak için "sil" yaz:',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _textMuted)),
              const SizedBox(height: 8),
              TextField(
                controller: controller,
                onChanged: (_) => setS(() {}),
                decoration: InputDecoration(
                  hintText: 'SİL',
                  hintStyle: TextStyle(color: _textMuted.withOpacity(0.5)),
                  filled: true,
                  fillColor: _bgColor,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Vazgeç', style: TextStyle(color: _textMuted)),
            ),
            ElevatedButton(
              onPressed: controller.text.trim() == 'sil'
                  ? () => Navigator.pop(ctx, true)
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD93B3B),
                disabledBackgroundColor:
                    const Color(0xFFD93B3B).withOpacity(0.3),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Kalıcı Olarak Sil',
                  style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      Navigator.pop(context);
      onDelete();
    }
  }

  @override
  Widget build(BuildContext context) {
    return _BaseSheet(
      emoji: '🛡️',
      title: 'Güvenlik ve Destek',
      children: [
        _SheetTile(
          icon: Icons.block_rounded,
          iconBg: const Color(0xFFE07B39).withOpacity(0.12),
          iconColor: const Color(0xFFE07B39),
          title: 'Engellenen Kullanıcılar',
          subtitle: 'Engellediğin kişileri yönet',
          onTap: () {
            Navigator.pop(context);
            showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) => const BlockedUsersSheet(),
            );
          },
        ),
        const _TileDivider(),
        _SheetTile(
          icon: Icons.mail_outline_rounded,
          iconBg: const Color(0xFF5B8DEF).withOpacity(0.12),
          iconColor: const Color(0xFF5B8DEF),
          title: 'Bize Ulaşın',
          subtitle: 'Genel destek ve hata bildirimi',
          onTap: () => showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => const SupportMessageSheet(),
          ),
        ),
        const _TileDivider(),
        _SheetTile(
          icon: Icons.privacy_tip_outlined,
          iconBg: const Color(0xFF5B8DEF).withOpacity(0.12),
          iconColor: const Color(0xFF5B8DEF),
          title: 'Gizlilik Politikası',
          subtitle: 'routemeapi.com/privacy',
          trailing: const Icon(Icons.open_in_new_rounded,
              size: 13, color: _textMuted),
          onTap: _launchPrivacy,
        ),
        // Tehlike bölgesi ayırıcısı
        const Padding(
          padding: EdgeInsets.fromLTRB(14, 16, 14, 8),
          child: Divider(color: Color(0xFFEDEBE6), height: 1),
        ),
        _SheetTile(
          icon: Icons.manage_accounts_rounded,
          iconBg: const Color(0xFFE07B39).withOpacity(0.12),
          iconColor: const Color(0xFFE07B39),
          title: 'Hesap Durumu',
          subtitle: 'Dondur veya kalıcı olarak sil',
          titleColor: const Color(0xFFE07B39),
          onTap: () => showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => _AccountStatusSheet(
              onDeactivate: () => _confirmDeactivate(context),
              onDelete: () => _confirmDelete(context),
            ),
          ),
        ),
        const _TileDivider(),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// YARDIMCI WİDGET'LAR
// ═════════════════════════════════════════════════════════════════════════════

class _BaseSheet extends StatelessWidget {
  final String emoji;
  final String title;
  final List<Widget> children;

  const _BaseSheet({
    required this.emoji,
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: _bgColor,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
          16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                  color: _border, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 16),
            child: Text(
              '$emoji  $title',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: _textPrimary,
                letterSpacing: -0.3,
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: _cardColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _border),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ],
      ),
    );
  }
}

class _SheetTile extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Color? titleColor;
  final Widget? trailing;
  final VoidCallback onTap;

  const _SheetTile({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    this.subtitle,
    this.titleColor,
    this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
                color: iconBg, borderRadius: BorderRadius.circular(9)),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: titleColor ?? _textPrimary)),
                if (subtitle != null) ...[
                  const SizedBox(height: 1),
                  Text(subtitle!,
                      style: const TextStyle(fontSize: 12, color: _textMuted)),
                ],
              ],
            ),
          ),
          trailing ??
              const Icon(Icons.chevron_right_rounded,
                  color: _textMuted, size: 18),
        ]),
      ),
    );
  }
}

class _TileDivider extends StatelessWidget {
  const _TileDivider();

  @override
  Widget build(BuildContext context) =>
      const Divider(height: 1, indent: 60, color: Color(0xFFEDEBE6));
}

class _AccountStatusSheet extends StatelessWidget {
  final VoidCallback onDeactivate;
  final VoidCallback onDelete;

  const _AccountStatusSheet({
    required this.onDeactivate,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return _BaseSheet(
      emoji: '⚙️',
      title: 'Hesap Durumu',
      children: [
        _SheetTile(
          icon: Icons.pause_circle_outline_rounded,
          iconBg: const Color(0xFFE07B39).withOpacity(0.12),
          iconColor: const Color(0xFFE07B39),
          title: 'Hesabı Dondur',
          subtitle: 'Geçici olarak devre dışı bırak',
          titleColor: const Color(0xFFE07B39),
          trailing: const SizedBox.shrink(),
          onTap: () {
            Navigator.pop(context);
            onDeactivate();
          },
        ),
        const _TileDivider(),
        _SheetTile(
          icon: Icons.delete_forever_rounded,
          iconBg: const Color(0xFFD93B3B).withOpacity(0.10),
          iconColor: const Color(0xFFD93B3B),
          title: 'Hesabı Kalıcı Olarak Sil',
          subtitle: 'Bu işlem geri alınamaz',
          titleColor: const Color(0xFFD93B3B),
          trailing: const SizedBox.shrink(),
          onTap: () {
            Navigator.pop(context);
            onDelete();
          },
        ),
      ],
    );
  }
}
