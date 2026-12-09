// lib/social/follow_list_sheet.dart

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF4F6F8);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

// ─────────────────────────────────────────────────────────────────────────────
// FollowStatChips
// ─────────────────────────────────────────────────────────────────────────────

class FollowStatChips extends StatelessWidget {
  final int followerCount;
  final int followingCount;
  final String targetUserId;
  final bool canView;

  /// Kendi profilinde mi gösteriliyor?
  /// true  → takipçi çıkar / takipten çık butonları görünür
  /// false → sadece liste, aksiyon yok
  final bool isOwnProfile;

  const FollowStatChips({
    super.key,
    required this.followerCount,
    required this.followingCount,
    required this.targetUserId,
    required this.canView,
    this.isOwnProfile = false,
  });

  void _open(BuildContext context, bool isFollowers) {
    if (!canView) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FollowListSheet(
        targetUserId: targetUserId,
        isFollowers: isFollowers,
        initialCount: isFollowers ? followerCount : followingCount,
        isOwnProfile: isOwnProfile,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Chip(
          count: followerCount,
          label: 'Takipçi',
          canView: canView,
          onTap: () => _open(context, true),
        ),
        const SizedBox(width: 10),
        _Chip(
          count: followingCount,
          label: 'Takip',
          canView: canView,
          onTap: () => _open(context, false),
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  final int count;
  final String label;
  final bool canView;
  final VoidCallback onTap;

  const _Chip({
    required this.count,
    required this.label,
    required this.canView,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: canView ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.25),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withOpacity(0.25), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _fmt(count),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withOpacity(0.80),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (canView) ...[
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded,
                  color: Colors.white.withOpacity(0.60), size: 14),
            ],
          ],
        ),
      ),
    );
  }

  String _fmt(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return '$n';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FollowListSheet
// ─────────────────────────────────────────────────────────────────────────────

class FollowListSheet extends StatefulWidget {
  final String targetUserId;
  final bool isFollowers;
  final int initialCount;

  /// Kendi profilindeyse aksiyon butonları gösterilir
  final bool isOwnProfile;

  const FollowListSheet({
    super.key,
    required this.targetUserId,
    required this.isFollowers,
    required this.initialCount,
    this.isOwnProfile = false,
  });

  @override
  State<FollowListSheet> createState() => _FollowListSheetState();
}

class _FollowListSheetState extends State<FollowListSheet> {
  final ApiProvider _api = ApiProvider();
  final ScrollController _scroll = ScrollController();

  List<Map<String, dynamic>> _users = [];
  bool _isLoading = true;
  bool _hasMore = true;
  bool _isFetching = false;
  int _offset = 0;
  static const int _pageSize = 30;

  @override
  void initState() {
    super.initState();
    _fetch();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 200 &&
        _hasMore &&
        !_isFetching) {
      _fetch();
    }
  }

  Future<void> _fetch() async {
    if (_isFetching) return;
    setState(() => _isFetching = true);
    try {
      final result = widget.isFollowers
          ? await _api.fetchFollowers(
              userId: widget.targetUserId,
              limit: _pageSize,
              offset: _offset,
            )
          : await _api.fetchFollowing(
              userId: widget.targetUserId,
              limit: _pageSize,
              offset: _offset,
            );

      if (!mounted) return;
      final List<Map<String, dynamic>> newUsers =
          List<Map<String, dynamic>>.from(result['users'] ?? []);

      setState(() {
        _users.addAll(newUsers);
        _offset += newUsers.length;
        _hasMore = newUsers.length == _pageSize;
        _isLoading = false;
        _isFetching = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isFetching = false;
        });
      }
    }
  }

  /// Aksiyon başarılı olunca kullanıcıyı listeden kaldır
  void _onUserRemoved(String userId) {
    setState(() {
      _users.removeWhere((u) => u['user_id']?.toString() == userId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.isFollowers ? 'Takipçiler' : 'Takip Edilenler';

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: _bgColor,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          // Handle
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 36,
            height: 4,
            decoration: BoxDecoration(
                color: _border, borderRadius: BorderRadius.circular(2)),
          ),
          // Header
          Container(
            color: _cardColor,
            padding: const EdgeInsets.fromLTRB(24, 20, 20, 16),
            child: Row(
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: _textPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: _tealPale,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _tealMid),
                  ),
                  child: Text(
                    '${widget.initialCount}',
                    style: const TextStyle(
                        color: _teal,
                        fontWeight: FontWeight.w700,
                        fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          Container(height: 1, color: _border),
          // List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: _teal))
                : _users.isEmpty
                    ? _buildEmpty()
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: _users.length + (_hasMore ? 1 : 0),
                        itemBuilder: (_, i) {
                          if (i == _users.length) {
                            return const Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(
                                  child: CircularProgressIndicator(
                                      color: _teal, strokeWidth: 2)),
                            );
                          }
                          return _UserTile(
                            user: _users[i],
                            isFollowers: widget.isFollowers,
                            isOwnProfile: widget.isOwnProfile,
                            onRemoved: _onUserRemoved,
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: _tealPale,
              shape: BoxShape.circle,
              border: Border.all(color: _tealMid, width: 1.5),
            ),
            child: const Icon(Icons.people_outline_rounded,
                size: 32, color: _teal),
          ),
          const SizedBox(height: 16),
          const Text('Henüz kimse yok',
              style: TextStyle(
                  fontSize: 16,
                  color: _textPrimary,
                  fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

// ─── User Tile ────────────────────────────────────────────────────────────────

class _UserTile extends StatefulWidget {
  final Map<String, dynamic> user;
  final bool isFollowers;
  final bool isOwnProfile;

  /// Aksiyon başarılı olunca üst listeyi günceller
  final void Function(String userId) onRemoved;

  const _UserTile({
    required this.user,
    required this.isFollowers,
    required this.isOwnProfile,
    required this.onRemoved,
  });

  @override
  State<_UserTile> createState() => _UserTileState();
}

class _UserTileState extends State<_UserTile> {
  final ApiProvider _api = ApiProvider();
  bool _isActing = false;

  String get _userId => widget.user['user_id']?.toString() ?? '';
  String get _nick => widget.user['nick_name'] as String? ?? '';
  String? get _pfp => widget.user['pfp_image_url'] as String?;

  Future<void> _handleAction() async {
    if (_userId.isEmpty || _isActing) return;
    setState(() => _isActing = true);

    try {
      Map<String, dynamic>? result;

      if (widget.isFollowers) {
        // Takipçiler sekmesi → takipçiyi çıkar
        result = await _api.removeFollower(_userId);
      } else {
        // Takip edilenler sekmesi → takipten çık
        result = await _api.unfollow(_userId);
      }

      if (!mounted) return;

      if (result != null) {
        widget.onRemoved(_userId);
      } else {
        _showError();
      }
    } catch (_) {
      if (mounted) _showError();
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  void _showError() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            widget.isFollowers ? 'Çıkarılamadı 😞' : 'Takipten çıkılamadı 😞'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.redAccent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Future<bool> _confirmAction(BuildContext context) async {
    final label = widget.isFollowers ? 'Çıkar' : 'Takipten Çık';
    final body = widget.isFollowers
        ? '@$_nick kişisini takipçilerinden çıkarmak istediğine emin misin?'
        : '@$_nick kişisini takip etmeyi bırakmak istediğine emin misin?';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(label,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        content: Text(body,
            style:
                const TextStyle(fontSize: 14, height: 1.5, color: _textMuted)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç', style: TextStyle(color: _textMuted)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(label, style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  @override
  Widget build(BuildContext context) {
    final actionLabel = widget.isFollowers ? 'Çıkar' : 'Takipten Çık';

    return InkWell(
      onTap: () {
        if (_nick.isEmpty) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => VisitProfileScreen(nickName: _nick),
          ),
        );
      },
      child: Container(
        color: _cardColor,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          children: [
            // Avatar
            CircleAvatar(
              radius: 22,
              backgroundColor: _tealPale,
              backgroundImage: _pfp != null && _pfp!.isNotEmpty
                  ? CachedNetworkImageProvider(_pfp!)
                  : null,
              child: _pfp == null || _pfp!.isEmpty
                  ? Text(
                      _nick.isNotEmpty ? _nick[0].toUpperCase() : '?',
                      style: const TextStyle(
                          color: _teal,
                          fontWeight: FontWeight.w700,
                          fontSize: 16),
                    )
                  : null,
            ),
            const SizedBox(width: 14),
            // Nick
            Expanded(
              child: Text(
                _nick.isNotEmpty ? '@$_nick' : 'Kullanıcı',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            // Aksiyon butonu — sadece kendi profilinde göster
            if (widget.isOwnProfile) ...[
              const SizedBox(width: 8),
              _isActing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          color: _teal, strokeWidth: 2),
                    )
                  : GestureDetector(
                      onTap: () async {
                        final ok = await _confirmAction(context);
                        if (ok) _handleAction();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: Colors.redAccent.withOpacity(0.30),
                              width: 1),
                        ),
                        child: Text(
                          actionLabel,
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
            ] else ...[
              const Icon(Icons.chevron_right_rounded,
                  color: _textMuted, size: 20),
            ],
          ],
        ),
      ),
    );
  }
}
