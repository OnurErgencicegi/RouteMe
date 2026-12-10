// lib/social/suggested_users_widget.dart

import 'package:routeappyeni/auth/guest.dart';
import 'package:flutter/material.dart';
import 'package:routeappyeni/widgets/tap_burst.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/social/custom_header.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';

const _teal = Color(0xFF2BAE9A);
const _mutedGrey = Color(0xFF8E8E93);

class SuggestedUsersWidget extends StatefulWidget {
  const SuggestedUsersWidget({super.key});

  @override
  State<SuggestedUsersWidget> createState() => _SuggestedUsersWidgetState();
}

class _SuggestedUsersWidgetState extends State<SuggestedUsersWidget> {
  final ApiProvider _api = ApiProvider();

  List<Map<String, dynamic>> _suggestions = [];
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

  String _resolveUserId(Map<String, dynamic> user) =>
      (user['user_id'] ?? '').toString();

  /// Öneriler bildirimler sayfasında yaşar; kapanınca liste tazelenir
  /// (takip edilen ve kaldırılan kişiler satırdan düşer).
  Future<void> _openList() async {
    await showNotificationPanel(context);
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SizedBox(height: 8);
    }

    final visible = _suggestions
        .where((u) => !_dismissedSuggestions.contains(_resolveUserId(u)))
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
          onTap: _openList,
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
// SuggestedPeopleList
// ─────────────────────────────────────────────────────────────────────────────

/// Çarpıyla kaldırılan öneriler; uygulama kapanana kadar geri gelmez.
final Set<String> _dismissedSuggestions = {};

/// Bildirimler sayfasının altındaki "Tanıyor olabileceğin kişiler" bölümü:
/// her satırda neden önerildiği ve tek dokunuşla takip.
class SuggestedPeopleList extends StatefulWidget {
  final List<Map<String, dynamic>> users;

  /// Üstünde başka içerik varsa bölüm kalın bir ayraçla ayrılır.
  final bool separated;

  const SuggestedPeopleList({
    super.key,
    required this.users,
    this.separated = false,
  });

  @override
  State<SuggestedPeopleList> createState() => _SuggestedPeopleListState();
}

class _SuggestedPeopleListState extends State<SuggestedPeopleList> {
  static const _max = 10;

  /// userId → 'loading' | 'pending' | 'following'
  final Map<String, String> _status = {};

  String _id(Map<String, dynamic> u) => (u['user_id'] ?? '').toString();

  Future<void> _follow(String uid) async {
    if (!requireAccount(context)) return;
    if (uid.isEmpty) return;
    setState(() => _status[uid] = 'loading');
    final result = await ApiProvider().sendFollowRequest(uid);
    if (!mounted) return;
    // Gizli hesap 'pending' döner; açık hesap 'accepted' ya da gövdesiz yanıt.
    final raw = result?['status'] as String?;
    setState(() => _status[uid] = raw == 'pending' ? 'pending' : 'following');
  }

  void _openProfile(String nick) {
    if (nick.isEmpty) return;
    Navigator.pop(context);
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => VisitProfileScreen(nickName: nick)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.users
        .where((u) => !_dismissedSuggestions.contains(_id(u)))
        .take(_max)
        .toList();
    if (visible.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.separated)
          Container(
            height: 8,
            margin: const EdgeInsets.only(top: 10),
            color: const Color(0xFFF4F6F8),
          ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 6),
          child: Text(
            'Tanıyor olabileceğin kişiler',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF9B9B9B),
            ),
          ),
        ),
        for (final u in visible) _row(u),
      ],
    );
  }

  Widget _row(Map<String, dynamic> u) {
    final uid = _id(u);
    final nick = (u['nick_name'] ?? '').toString();
    final pfp = (u['pfp_image_url'] ?? '').toString();
    final reason = (u['reason'] ?? '').toString().trim();
    final fcRaw = u['follower_count'];
    final fc = fcRaw is num ? fcRaw.toInt() : 0;
    final followsYou = u['follows_you'] == true;
    final status = _status[uid];
    final followed = status == 'pending' || status == 'following';
    final sub = reason.isNotEmpty ? reason : (fc > 0 ? '$fc takipçi' : '');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 7, 6, 7),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openProfile(nick),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFFCFE9E4),
                    ),
                    child: ClipOval(
                      child: pfp.isEmpty
                          ? const Icon(Icons.person, color: Colors.white)
                          : CachedNetworkImage(
                              imageUrl: pfp,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) =>
                                  const Icon(Icons.person, color: Colors.white),
                            ),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nick,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF12201E),
                          ),
                        ),
                        if (sub.isNotEmpty)
                          Text(
                            sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: reason.isNotEmpty
                                  ? const Color(0xFF1E8E7D)
                                  : _mutedGrey,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (status == 'loading')
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 22),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: _teal),
              ),
            )
          else
            TapBurst(
              icon: Icons.person_add_alt_1_rounded,
              color: _teal,
              enabled: !followed,
              child: Material(
                color: followed ? const Color(0xFFEFF2F1) : _teal,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: followed ? null : () => _follow(uid),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Text(
                      status == 'pending'
                          ? 'İstek gönderildi'
                          : followed
                              ? 'Takip ediliyor'
                              : followsYou
                                  ? 'Sen de takip et'
                                  : 'Takip et',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: followed ? _mutedGrey : Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          IconButton(
            onPressed: () => setState(() => _dismissedSuggestions.add(uid)),
            icon: const Icon(Icons.close_rounded, size: 17),
            color: const Color(0xFFB5BEBB),
            tooltip: 'Öneriyi kaldır',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          ),
        ],
      ),
    );
  }
}
