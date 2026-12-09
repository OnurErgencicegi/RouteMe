// lib/social/visit_profile_screen.dart

import 'package:routeappyeni/auth/guest.dart';
import 'package:flutter/material.dart';
import 'package:routeappyeni/widgets/tap_burst.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/profile/profile/profile.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/profile/routes/routes_tab.dart';
import 'package:routeappyeni/profile/activities/activities_tab.dart';
import 'package:routeappyeni/profile/moments/moments_tab.dart';
import 'package:routeappyeni/social/follow_list_sheet.dart';
import 'package:routeappyeni/auth/user_session.dart';
// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealDark = Color(0xFF1E8C7E);
const _bgColor = Color(0xFFF4F6F8);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);
const _dangerRed = Color(0xFFE05C5C);

// ─────────────────────────────────────────────────────────────────────────────

class VisitProfileScreen extends StatefulWidget {
  final String nickName;
  const VisitProfileScreen({super.key, required this.nickName});

  @override
  State<VisitProfileScreen> createState() => _VisitProfileScreenState();
}

class _VisitProfileScreenState extends State<VisitProfileScreen>
    with SingleTickerProviderStateMixin {
  final ApiProvider _apiProvider = ApiProvider();

  bool _isLoading = true;
  bool _isPrivate = false;
  bool _isProcessing = false;
  bool _isBlockedByMe = false;

  String _userName = '';
  String _biography = '';
  String? _profileImageUrl;
  String? _wallpaperImageUrl;
  String? _targetUserId;
  String _followStatus = 'not_following';

  int _followerCount = 0;
  int _followingCount = 0;

  List<Map<String, dynamic>> _routes = [];
  List<ActivityModel> _activities = [];
  List<String> _visitedCountryIds = [];

  late TabController _tabController;

  // ─── Helpers ──────────────────────────────────────────────────────────────

  bool get _canView =>
      !_isPrivate ||
      _followStatus == 'following' ||
      _followStatus == 'mutual' ||
      _followStatus == 'self';

  // YENİ:
  @override
  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this); // ← bu kalacak

    final myNick = UserSession().nickName ?? '';
    if (myNick.isNotEmpty &&
        myNick.toLowerCase() == widget.nickName.toLowerCase()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const ProfileScreen()),
        );
      });
      return;
    }
    _fetchVisitData(); // ← ikinci _tabController satırı burada yoktu, bu kalacak
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ─── Veri çek ─────────────────────────────────────────────────────────────

  Future<void> _fetchVisitData() async {
    try {
      final data = await _apiProvider.visitUserProfile(widget.nickName);
      if (data == null || !mounted) return;

      final isPrivate = data['is_private'] as bool? ?? false;
      final followStatus = data['follow_status'] as String? ?? 'not_following';
      final blockedByMe = data['is_blocked_by_me'] as bool? ?? false;

      List<Map<String, dynamic>> routes = [];
      List<ActivityModel> activities = [];
      List<String> countryIds = [];

      final canView = !isPrivate ||
          followStatus == 'following' ||
          followStatus == 'mutual' ||
          followStatus == 'self';

      if (canView) {
        if (data['routes'] is List) {
          routes = List<Map<String, dynamic>>.from(data['routes'] as List);
        }
        if (data['recent_activities'] is List) {
          activities = (data['recent_activities'] as List)
              .map((j) => ActivityModel.fromJson(j as Map<String, dynamic>))
              .toList();
        }
        // moments'ı merge et (postImage'lı kayıtlar burada)
        if (data['moments'] is List) {
          final existingIds = activities.map((a) => a.id).toSet();
          final moments = (data['moments'] as List)
              .map((j) => ActivityModel.fromJson(j as Map<String, dynamic>))
              .toList();
          for (final m in moments) {
            if (!existingIds.contains(m.id)) activities.add(m);
          }
        }
      }

      if (data['visited_country_ids'] is List) {
        countryIds = (data['visited_country_ids'] as List)
            .map((e) => e.toString())
            .toList();
      }

      setState(() {
        _userName = data['user_name'] as String? ?? '';
        _biography = data['biography'] as String? ?? '';
        _profileImageUrl = data['profile_image_url'] as String?;
        _wallpaperImageUrl = data['wallpaper_image_url'] as String?;
        _targetUserId = data['target_user_id'] as String?;
        _isPrivate = isPrivate;
        _followStatus = followStatus;
        _isBlockedByMe = blockedByMe;
        _followerCount = data['follower_count'] as int? ?? 0;
        _followingCount = data['following_count'] as int? ?? 0;
        _routes = routes;
        _activities = activities;
        _visitedCountryIds = countryIds;
      });
    } catch (e) {
      debugPrint('❌ [VISIT PROFILE] $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ─── Takip et ─────────────────────────────────────────────────────────────

  Future<void> _sendFollowRequest() async {
    if (!requireAccount(context)) return;
    if (_isProcessing || _targetUserId == null) return;
    setState(() => _isProcessing = true);
    try {
      final result = await _apiProvider.sendFollowRequest(_targetUserId!);
      if (result != null && mounted) {
        final status = result['status'] as String? ?? 'pending';
        setState(() => _followStatus = status);
        _snack(
            status == 'pending' ? 'Takip isteği gönderildi' : 'Takip edildi');
      }
    } catch (_) {
      _snack('Bir hata oluştu');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _unfollow() async {
    if (_isProcessing || _targetUserId == null) return;
    setState(() => _isProcessing = true);
    try {
      final wasPending = _followStatus == 'pending';
      final result = await _apiProvider.unfollow(_targetUserId!);
      if (result != null && mounted) {
        setState(() {
          _followStatus = 'not_following';
          if (_isPrivate) {
            _routes = [];
            _activities = [];
          }
        });
        _snack(wasPending ? 'Takip isteği iptal edildi' : 'Takipten çıkıldı');
      }
    } catch (_) {
      _snack('Bir hata oluştu');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  void _showFollowingSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _FollowingActionSheet(
        userName: _userName,
        followStatus: _followStatus,
        onUnfollow: () {
          Navigator.pop(context);
          _unfollow();
        },
        onCancelRequest: () {
          Navigator.pop(context);
          _unfollow();
        },
      ),
    );
  }

  // ─── Engelle ──────────────────────────────────────────────────────────────

  Future<void> _handleBlock() async {
    if (_targetUserId == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          _isBlockedByMe
              ? '$_userName engelini kaldır?'
              : '$_userName kişisini engelle?',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: Text(
          _isBlockedByMe
              ? 'Engeli kaldırırsanız bu kişi profilinizi tekrar görebilir.'
              : 'Engellediğiniz kişi profilinizi göremez, size mesaj gönderemez.',
          style: const TextStyle(fontSize: 14, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç', style: TextStyle(color: _textMuted)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: _isBlockedByMe ? _teal : _dangerRed,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(
              _isBlockedByMe ? 'Engeli Kaldır' : 'Engelle',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;
    setState(() => _isProcessing = true);
    try {
      final result = await _apiProvider.blockUser(_targetUserId!);
      if (result != null && mounted) {
        final nowBlocked = result['blocked'] as bool? ?? false;
        setState(() {
          _isBlockedByMe = nowBlocked;
          if (nowBlocked) {
            _followStatus = 'not_following';
            _routes = [];
            _activities = [];
          }
        });
        _snack(result['message'] as String? ?? '');
      }
    } catch (_) {
      _snack('Bir hata oluştu');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  // ─── Şikayet et ───────────────────────────────────────────────────────────

  Future<void> _handleReport() async {
    if (_targetUserId == null) return;

    const reasons = {
      'spam': 'Spam / İstenmeyen içerik',
      'harassment': 'Taciz veya zorbalık',
      'inappropriate_content': 'Uygunsuz içerik',
      'child_abuse': 'Çocuk istismarı / CSAE',
      'fake_account': 'Sahte hesap',
      'other': 'Diğer',
    };

    final selectedReason = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Şikayet Nedeni',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        children: reasons.entries.map((e) {
          return SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, e.key),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(e.value,
                  style: const TextStyle(fontSize: 14, color: _textPrimary)),
            ),
          );
        }).toList(),
      ),
    );

    if (selectedReason == null || !mounted) return;
    setState(() => _isProcessing = true);
    try {
      final result = await _apiProvider.reportUser(
        targetUserId: _targetUserId!,
        reason: selectedReason,
      );
      if (mounted)
        _snack(result?['message'] as String? ?? 'Şikayetiniz alındı');
    } catch (_) {
      _snack('Bir hata oluştu');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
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
    final headerHeight = MediaQuery.of(context).size.height * 0.44;

    return Scaffold(
      backgroundColor: _bgColor,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _teal))
          : NestedScrollView(
              headerSliverBuilder: (_, __) => [
                SliverAppBar(
                  expandedHeight: headerHeight,
                  pinned: true,
                  backgroundColor: _teal,
                  leading: IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                  flexibleSpace: FlexibleSpaceBar(
                    background: _buildProfileHeader(),
                  ),
                  actions: [
                    if (_followStatus != 'self') _buildMoreMenu(),
                  ],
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
                        Tab(text: 'Rotaları'),
                        Tab(text: 'Aktiviteleri'),
                        Tab(icon: Icon(Icons.grid_on)),
                      ],
                    ),
                  ),
                ),
              ],
              body: _canView
                  ? TabBarView(
                      controller: _tabController,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        RoutesTab(
                          routes: _routes,
                          isOwnProfile: false,
                          profileUserId: _targetUserId,
                        ),
                        ActivitiesTab(
                          activities: _activities,
                          isPrivate: _isPrivate,
                          isOwnProfile: false,
                          targetUserId: _targetUserId, // ← ekle
                        ),
                        MomentsTab(moments: _activities),
                      ],
                    )
                  : _buildPrivateBody(),
            ),
    );
  }

  // ─── More menu ────────────────────────────────────────────────────────────

  Widget _buildMoreMenu() {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: (value) {
        if (value == 'block') _handleBlock();
        if (value == 'report') _handleReport();
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'block',
          child: Row(
            children: [
              Icon(
                _isBlockedByMe ? Icons.lock_open_rounded : Icons.block_rounded,
                size: 18,
                color: _isBlockedByMe ? _teal : _dangerRed,
              ),
              const SizedBox(width: 10),
              Text(
                _isBlockedByMe ? 'Engeli Kaldır' : 'Engelle',
                style: TextStyle(
                  color: _isBlockedByMe ? _teal : _dangerRed,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'report',
          child: Row(
            children: [
              Icon(Icons.flag_rounded, size: 18, color: _dangerRed),
              SizedBox(width: 10),
              Text('Şikayet Et',
                  style: TextStyle(
                      color: _dangerRed, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ],
    );
  }

  // ─── Gizli hesap ekranı ───────────────────────────────────────────────────

  Widget _buildPrivateBody() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: _teal.withOpacity(0.10),
              shape: BoxShape.circle,
              border: Border.all(color: _teal.withOpacity(0.20), width: 1.5),
            ),
            child: const Icon(Icons.lock_rounded, size: 36, color: _teal),
          ),
          const SizedBox(height: 20),
          const Text(
            'Gizli Hesap',
            style: TextStyle(
                fontSize: 17, color: _textPrimary, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            _followStatus == 'pending'
                ? 'Takip isteğin gönderildi.\nOnaylanması bekleniyor.'
                : 'Bu hesabı takip ederek\ngöndergilerini görebilirsin.',
            textAlign: TextAlign.center,
            style:
                const TextStyle(fontSize: 14, color: _textMuted, height: 1.5),
          ),
        ],
      ),
    );
  }

  // ─── Profil başlığı ───────────────────────────────────────────────────────

  Widget _buildProfileHeader() {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Duvar kağıdı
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
        Container(color: Colors.black.withOpacity(0.30)),

        // İçerik
        Positioned(
          bottom: 20,
          left: 20,
          right: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // Avatar
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: Colors.white.withOpacity(0.5), width: 2.5),
                    ),
                    child: CircleAvatar(
                      radius: 34,
                      backgroundImage: _profileImageUrl?.isNotEmpty == true
                          ? CachedNetworkImageProvider(_profileImageUrl!)
                          : null,
                      backgroundColor: Colors.white.withOpacity(0.20),
                      child:
                          _profileImageUrl == null || _profileImageUrl!.isEmpty
                              ? const Icon(Icons.person,
                                  size: 34, color: Colors.white54)
                              : null,
                    ),
                  ),

                  const SizedBox(width: 14),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // İsim + gizlilik rozeti
                        Row(
                          children: [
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
                                          fontWeight: FontWeight.w600,
                                        )),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),

                        // Bio
                        if (_biography.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              _biography,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white.withOpacity(0.80),
                                height: 1.4,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),

                        const SizedBox(height: 8),

                        // Takipçi / Takip sayıları
                        FollowStatChips(
                          followerCount: _followerCount,
                          followingCount: _followingCount,
                          targetUserId: _targetUserId ?? '',
                          canView: _canView,
                          isOwnProfile: false,
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Takip butonu
              if (_followStatus != 'self')
                _isProcessing
                    ? const Center(
                        child: SizedBox(
                          height: 44,
                          child: Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.5,
                              ),
                            ),
                          ),
                        ),
                      )
                    : _buildFollowButton(),

              // Ülke bayrakları
              if (_visitedCountryIds.isNotEmpty) ...[
                const SizedBox(height: 10),
                _buildVisitedCountries(),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ─── Takip butonu ─────────────────────────────────────────────────────────

  Widget _buildFollowButton() {
    switch (_followStatus) {
      case 'not_following':
      case 'follow_back':
        return TapBurst(
          icon: Icons.person_add_alt_1_rounded,
          color: const Color(0xFF2BAE9A),
          child: _FollowButton(
            label:
                _followStatus == 'follow_back' ? 'Sende Takip Et' : 'Takip Et',
            icon: Icons.person_add_rounded,
            style: _FollowButtonStyle.filled,
            onTap: _sendFollowRequest,
          ),
        );

      case 'pending':
        return _FollowButton(
          label: 'İstek Gönderildi',
          icon: Icons.schedule_rounded,
          style: _FollowButtonStyle.pending,
          trailingIcon: Icons.keyboard_arrow_down_rounded,
          onTap: _showFollowingSheet,
        );

      case 'following':
        return _FollowButton(
          label: 'Takip Ediyorsun',
          icon: Icons.check_rounded,
          style: _FollowButtonStyle.following,
          trailingIcon: Icons.keyboard_arrow_down_rounded,
          onTap: _showFollowingSheet,
        );

      case 'mutual':
        return _FollowButton(
          label: 'Arkadaşsınız',
          icon: Icons.people_rounded,
          style: _FollowButtonStyle.mutual,
          trailingIcon: Icons.keyboard_arrow_down_rounded,
          onTap: _showFollowingSheet,
        );

      default:
        return const SizedBox.shrink();
    }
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

// ─────────────────────────────────────────────────────────────────────────────
// _FollowButton
// ─────────────────────────────────────────────────────────────────────────────

enum _FollowButtonStyle { filled, following, mutual, pending }

class _FollowButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final _FollowButtonStyle style;
  final IconData? trailingIcon;
  final VoidCallback onTap;

  const _FollowButton({
    required this.label,
    required this.icon,
    required this.style,
    required this.onTap,
    this.trailingIcon,
  });

  @override
  Widget build(BuildContext context) {
    late Color bgColor;
    late Color fgColor;
    late Color borderColor;

    switch (style) {
      case _FollowButtonStyle.filled:
        bgColor = _teal;
        fgColor = Colors.white;
        borderColor = Colors.transparent;
      case _FollowButtonStyle.following:
        bgColor = Colors.white.withOpacity(0.15);
        fgColor = Colors.white;
        borderColor = Colors.white.withOpacity(0.60);
      case _FollowButtonStyle.mutual:
        bgColor = Colors.white.withOpacity(0.18);
        fgColor = Colors.white;
        borderColor = Colors.white.withOpacity(0.70);
      case _FollowButtonStyle.pending:
        bgColor = Colors.black.withOpacity(0.25);
        fgColor = Colors.white.withOpacity(0.70);
        borderColor = Colors.white.withOpacity(0.30);
    }

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        height: 44,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor, width: 1.5),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: fgColor),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: fgColor,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
              ),
            ),
            if (trailingIcon != null) ...[
              const SizedBox(width: 4),
              Icon(trailingIcon, size: 18, color: fgColor.withOpacity(0.70)),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _FollowingActionSheet
// ─────────────────────────────────────────────────────────────────────────────

class _FollowingActionSheet extends StatelessWidget {
  final String userName;
  final String followStatus;
  final VoidCallback onUnfollow;
  final VoidCallback onCancelRequest;

  const _FollowingActionSheet({
    required this.userName,
    required this.followStatus,
    required this.onUnfollow,
    required this.onCancelRequest,
  });

  @override
  Widget build(BuildContext context) {
    final isPending = followStatus == 'pending';

    return Container(
      decoration: const BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 4,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
                color: _border, borderRadius: BorderRadius.circular(2)),
          ),
          Text(
            '@$userName',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isPending
                ? 'Takip isteği henüz onaylanmadı'
                : followStatus == 'mutual'
                    ? 'Birbirinizi takip ediyorsunuz'
                    : 'Bu kişiyi takip ediyorsunuz',
            style: const TextStyle(fontSize: 13, color: _textMuted),
          ),
          const SizedBox(height: 20),
          Container(height: 1, color: _border),
          const SizedBox(height: 8),
          _SheetOption(
            icon: isPending
                ? Icons.cancel_outlined
                : Icons.person_remove_outlined,
            label: isPending ? 'İsteği İptal Et' : 'Takipten Çık',
            color: _dangerRed,
            onTap: isPending ? onCancelRequest : onUnfollow,
          ),
          const SizedBox(height: 4),
          _SheetOption(
            icon: Icons.close_rounded,
            label: 'Vazgeç',
            color: _textMuted,
            onTap: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SheetOption
// ─────────────────────────────────────────────────────────────────────────────

class _SheetOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _SheetOption({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        decoration: BoxDecoration(
          color: color.withOpacity(0.06),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(width: 14),
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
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
