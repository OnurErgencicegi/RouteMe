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
      return const SizedBox(height: 8);
    }

    final visible = _suggestions
        .where((u) => !_dismissed.contains(_resolveUserId(u)))
        .toList();

    if (visible.isEmpty) return const SizedBox.shrink();

    // Tek satır: akış hemen başlasın. Dokununca tüm öneriler açılır.
    final first = visible.first;
    final firstNick = (first['nick_name'] ?? '').toString();
    final firstReason = (first['reason'] ?? '').toString().trim();
    final rest = visible.length - 1;
    final subtitle = [
      firstNick,
      if (firstReason.isNotEmpty) firstReason,
      if (rest > 0) 've $rest kişi daha',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _showAllSuggestions,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                _AvatarStack(users: visible.take(3).toList()),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        visible.length == 1
                            ? 'Tanıyor olabileceğin 1 kişi'
                            : 'Tanıyor olabileceğin ${visible.length} kişi',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF12201E),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: _mutedGrey),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Gör',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: _teal,
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, size: 18, color: _teal),
              ],
            ),
          ),
        ),
      ),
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
// _AvatarStack
// ─────────────────────────────────────────────────────────────────────────────

/// Üst üste binen küçük profil resimleri.
class _AvatarStack extends StatelessWidget {
  final List<Map<String, dynamic>> users;
  const _AvatarStack({required this.users});

  @override
  Widget build(BuildContext context) {
    const size = 32.0;
    const step = 21.0;
    return SizedBox(
      width: size + step * (users.length - 1),
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < users.length; i++)
            Positioned(
              left: step * i,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFCFE9E4),
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: ClipOval(
                  child: (users[i]['pfp_image_url'] ?? '').toString().isEmpty
                      ? const Icon(Icons.person, size: 18, color: Colors.white)
                      : CachedNetworkImage(
                          imageUrl: users[i]['pfp_image_url'].toString(),
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) => const Icon(Icons.person,
                              size: 18, color: Colors.white),
                        ),
                ),
              ),
            ),
        ],
      ),
    );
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
              final reason = (u['reason'] ?? '').toString().trim();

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
                subtitle: reason.isNotEmpty
                    ? Text(
                        reason,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _teal, fontSize: 12),
                      )
                    : fc > 0
                        ? Text(
                            '$fc takipçi',
                            style: const TextStyle(
                                color: _mutedGrey, fontSize: 12),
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
