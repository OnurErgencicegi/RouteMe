// lib/social/suggested_users_widget.dart

import 'package:routeappyeni/auth/guest.dart';
import 'package:flutter/material.dart';
import 'package:routeappyeni/widgets/tap_burst.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';

const _teal = Color(0xFF2BAE9A);
const _cardBg = Color.fromARGB(255, 255, 255, 255);
const _pillColor = Color(0xFF2BAE9A);
const _mutedGrey = Color(0xFF8E8E93);

class SuggestedUsersWidget extends StatefulWidget {
  const SuggestedUsersWidget({super.key});

  @override
  State<SuggestedUsersWidget> createState() => _SuggestedUsersWidgetState();
}

class _SuggestedUsersWidgetState extends State<SuggestedUsersWidget> {
  final ApiProvider _api = ApiProvider();

  List<Map<String, dynamic>> _suggestions = [];
  final Set<String> _dismissed = {};

  /// userId → 'loading' | 'pending' | 'following' | 'mutual' | null
  final Map<String, String?> _followStatus = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await _api.fetchSuggestedUsers(cityId: globalCityId);
    if (!mounted) return;
    setState(() {
      _suggestions = data;
      _loading = false;
    });
  }

  Future<void> _follow(String userId) async {
    if (!requireAccount(context)) return;
    if (userId.isEmpty) return;
    setState(() => _followStatus[userId] = 'loading');

    final result = await _api.sendFollowRequest(userId);
    if (!mounted) return;

    // ✅ FIX: null gelirse → API body dönmemiş, hesap açık varsayıyoruz
    // account_privacy=false → backend 'accepted' döner → 'following' göster
    // account_privacy=true  → backend 'pending'  döner → 'pending'  göster
    final raw = result?['status'] as String?;
    final resolved = switch (raw) {
      'accepted' => 'following',
      'pending' => 'pending',
      _ => 'following', // null veya tanımsız → herkese açık kabul et
    };

    setState(() => _followStatus[userId] = resolved);
  }

  String _resolveUserId(Map<String, dynamic> user) =>
      (user['user_id'] ?? '').toString();

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SizedBox(
        height: 180,
        child: Center(child: CircularProgressIndicator(color: _teal)),
      );
    }

    final visible = _suggestions
        .where((u) => !_dismissed.contains(_resolveUserId(u)))
        .toList();

    if (visible.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Senin için önerilenler',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Color.fromRGBO(43, 174, 154, 1),
                ),
              ),
              TextButton(
                onPressed: _showAllSuggestions,
                style: TextButton.styleFrom(
                  foregroundColor: const Color.fromRGBO(43, 174, 154, 1),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'Tümünü Gör',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 196,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            itemCount: visible.length,
            itemBuilder: (_, i) {
              final uid = _resolveUserId(visible[i]);
              return _UserCard(
                user: visible[i],
                followStatus: _followStatus[uid],
                onFollow: () => _follow(uid),
                onDismiss: () => setState(() => _dismissed.add(uid)),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  void _showAllSuggestions() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF111111),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        builder: (ctx, scrollController) => _AllSuggestionsSheet(
          suggestions: _suggestions,
          followStatus: _followStatus,
          dismissed: _dismissed,
          onFollow: (id) => _follow(id),
          onDismiss: (id) => setState(() => _dismissed.add(id)),
          scrollController: scrollController,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _UserCard
// ─────────────────────────────────────────────────────────────────────────────

class _UserCard extends StatelessWidget {
  final Map<String, dynamic> user;
  final String? followStatus;
  final VoidCallback onFollow;
  final VoidCallback onDismiss;

  const _UserCard({
    required this.user,
    required this.followStatus,
    required this.onFollow,
    required this.onDismiss,
  });

  bool get _followsYou => user['follows_you'] == true;

  String get _buttonLabel {
    if (followStatus == 'pending') return 'İstek Gönderildi';
    if (followStatus == 'following' || followStatus == 'mutual') {
      return 'Takip Ediliyor';
    }
    if (_followsYou) return 'Sen de Takip Et';
    return 'Takip Et';
  }

  bool get _isFollowed =>
      followStatus == 'pending' ||
      followStatus == 'following' ||
      followStatus == 'mutual';

  @override
  Widget build(BuildContext context) {
    final nickName = (user['nick_name'] ?? '').toString();
    final pfpUrl = (user['pfp_image_url'] ?? '').toString();
    final fcRaw = user['follower_count'];
    final followerCount =
        fcRaw is int ? fcRaw : (fcRaw is num ? fcRaw.toInt() : 0);

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VisitProfileScreen(nickName: nickName),
        ),
      ),
      child: Container(
        width: 132,
        clipBehavior: Clip.hardEdge,
        margin: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(
          color: const Color.fromARGB(255, 255, 254, 254),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withOpacity(0.07), width: 1),
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: Colors.white.withOpacity(0.08),
                    backgroundImage: pfpUrl.isNotEmpty
                        ? CachedNetworkImageProvider(pfpUrl)
                        : null,
                    child: pfpUrl.isEmpty
                        ? const Icon(Icons.person,
                            color: Colors.white38, size: 28)
                        : null,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    nickName,
                    style: const TextStyle(
                      color: Color.fromARGB(255, 0, 0, 0),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                  if (followerCount > 0) ...[
                    const SizedBox(height: 2),
                    Text(
                      _formatCount(followerCount),
                      style: const TextStyle(color: _mutedGrey, fontSize: 11),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 32,
                    child: followStatus == 'loading'
                        ? const Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _teal,
                              ),
                            ),
                          )
                        : TapBurst(
                            icon: Icons.person_add_alt_1_rounded,
                            color: _teal,
                            enabled: !_isFollowed,
                            child: ElevatedButton(
                              onPressed: _isFollowed ? null : onFollow,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _isFollowed
                                    ? Colors.white.withOpacity(0.10)
                                    : _pillColor,
                                disabledBackgroundColor:
                                    Colors.white.withOpacity(0.10),
                                elevation: 0,
                                padding: EdgeInsets.zero,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: Text(
                                _buttonLabel,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: _isFollowed
                                      ? Colors.white54
                                      : Colors.white,
                                ),
                                textAlign: TextAlign.center,
                                maxLines: 2,
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 6,
              right: 6,
              child: GestureDetector(
                onTap: onDismiss,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child:
                      const Icon(Icons.close, size: 12, color: Colors.white54),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatCount(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M takipçi';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}B takipçi';
    return '$n takipçi';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _AllSuggestionsSheet
// ─────────────────────────────────────────────────────────────────────────────

class _AllSuggestionsSheet extends StatefulWidget {
  final List<Map<String, dynamic>> suggestions;
  final Map<String, String?> followStatus;
  final Set<String> dismissed;
  final Future<void> Function(String id) onFollow;
  final void Function(String id) onDismiss;
  final ScrollController scrollController;

  const _AllSuggestionsSheet({
    required this.suggestions,
    required this.followStatus,
    required this.dismissed,
    required this.onFollow,
    required this.onDismiss,
    required this.scrollController,
  });

  @override
  State<_AllSuggestionsSheet> createState() => _AllSuggestionsSheetState();
}

class _AllSuggestionsSheetState extends State<_AllSuggestionsSheet> {
  late Map<String, String?> _localStatus;

  @override
  void initState() {
    super.initState();
    _localStatus = Map.from(widget.followStatus);
  }

  Future<void> _handleFollow(String uid) async {
    setState(() => _localStatus[uid] = 'loading');

    await widget.onFollow(uid);

    if (!mounted) return;

    // Üst widget'tan güncel status'u al
    final updated = widget.followStatus[uid];
    setState(() {
      _localStatus[uid] = updated ?? 'following'; // ✅ FIX: null → 'following'
    });
  }

  String _sheetButtonLabel(String? status, bool followsYou) {
    if (status == 'pending') return 'İstek Gönderildi';
    if (status == 'following' || status == 'mutual') return 'Takip Ediliyor';
    if (followsYou) return 'Sen de Takip Et';
    return 'Takip Et';
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.suggestions
        .where(
            (u) => !widget.dismissed.contains((u['user_id'] ?? '').toString()))
        .toList();

    return Column(
      children: [
        const SizedBox(height: 12),
        Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: Colors.white24,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Tanıyor Olabileceğin Kişiler',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.separated(
            controller: widget.scrollController,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: visible.length,
            separatorBuilder: (_, __) =>
                const Divider(color: Colors.white10, height: 1),
            itemBuilder: (_, i) {
              final u = visible[i];
              final uid = (u['user_id'] ?? '').toString();
              final nick = (u['nick_name'] ?? '').toString();
              final pfpUrl = (u['pfp_image_url'] ?? '').toString();
              final fcRaw = u['follower_count'];
              final fc =
                  fcRaw is int ? fcRaw : (fcRaw is num ? fcRaw.toInt() : 0);
              final status = _localStatus[uid];
              final followed = status == 'pending' ||
                  status == 'following' ||
                  status == 'mutual';
              final followsYou = u['follows_you'] == true;

              return ListTile(
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                leading: GestureDetector(
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => VisitProfileScreen(nickName: nick),
                      ),
                    );
                  },
                  child: CircleAvatar(
                    radius: 26,
                    backgroundColor: Colors.white12,
                    backgroundImage: pfpUrl.isNotEmpty
                        ? CachedNetworkImageProvider(pfpUrl)
                        : null,
                    child: pfpUrl.isEmpty
                        ? const Icon(Icons.person, color: Colors.white38)
                        : null,
                  ),
                ),
                title: Text(
                  nick,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                subtitle: fc > 0
                    ? Text(
                        '$fc takipçi',
                        style: const TextStyle(color: _mutedGrey, fontSize: 12),
                      )
                    : null,
                trailing: status == 'loading'
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _teal,
                        ),
                      )
                    : TapBurst(
                        icon: Icons.person_add_alt_1_rounded,
                        color: _teal,
                        enabled: !followed,
                        child: ElevatedButton(
                          onPressed: followed ? null : () => _handleFollow(uid),
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                followed ? Colors.white12 : _pillColor,
                            disabledBackgroundColor: Colors.white12,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                          ),
                          child: Text(
                            _sheetButtonLabel(status, followsYou),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: followed ? Colors.white38 : Colors.white,
                            ),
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
}
