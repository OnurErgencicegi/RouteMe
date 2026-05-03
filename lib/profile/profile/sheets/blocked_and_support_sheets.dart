// lib/profile/sheets/blocked_and_support_sheets.dart
//
// İçerir:
//   • BlockedUsersSheet  — gerçek API, kullanıcı arama + engel kaldır
//   • SupportMessageSheet — kategori seçici + mesaj formu

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';

// ─── Design Tokens (profile_screen ile aynı) ──────────────────────────────────
const _teal = Color(0xFF2BAE9A);
const _bgColor = Color(0xFFF7F5F2);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

// ═════════════════════════════════════════════════════════════════════════════
// ENGELLENMİŞ KULLANICILAR SHEET
// ═════════════════════════════════════════════════════════════════════════════

class BlockedUsersSheet extends StatefulWidget {
  const BlockedUsersSheet({super.key});

  @override
  State<BlockedUsersSheet> createState() => _BlockedUsersSheetState();
}

class _BlockedUsersSheetState extends State<BlockedUsersSheet>
    with SingleTickerProviderStateMixin {
  final _api = ApiProvider();

  // ── Engelli liste ──────────────────────────────────────────────────────────
  bool _loadingList = true;
  List<Map<String, dynamic>> _blockedUsers = [];

  // ── Kullanıcı arama (engelleme) ────────────────────────────────────────────
  final _searchCtrl = TextEditingController();
  bool _searching = false;
  Map<String, dynamic>? _foundUser; // visitUserProfile sonucu
  String? _searchError;

  // ── İşlem yükleyici (unblock / block) ─────────────────────────────────────
  final Set<String> _loadingIds = {};

  // ── Tab ───────────────────────────────────────────────────────────────────
  late final TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _loadBlocked();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── API çağrıları ──────────────────────────────────────────────────────────

  Future<void> _loadBlocked() async {
    if (!mounted) return;
    setState(() => _loadingList = true);
    try {
      final list = await _api.getBlockedUsers();
      if (mounted) setState(() => _blockedUsers = list);
    } catch (_) {
      if (mounted) _snack('Liste yüklenemedi');
    } finally {
      if (mounted) setState(() => _loadingList = false);
    }
  }

  Future<void> _unblock(String userId) async {
    setState(() => _loadingIds.add(userId));
    final ok = await _api.unblockUser(userId);
    if (!mounted) return;
    if (ok) {
      setState(() => _blockedUsers.removeWhere((u) => u['id'] == userId));
      _snack('Engel kaldırıldı ✅');
    } else {
      _snack('İşlem başarısız 😞');
    }
    setState(() => _loadingIds.remove(userId));
  }

  Future<void> _searchUser() async {
    final nick = _searchCtrl.text.trim();
    if (nick.isEmpty) return;
    setState(() {
      _searching = true;
      _foundUser = null;
      _searchError = null;
    });

    try {
      final result = await _api.visitUserProfile(nick);
      if (!mounted) return;
      if (result == null) {
        setState(() => _searchError = '"$nick" bulunamadı');
      } else {
        setState(() => _foundUser = {
              'user_id': result['target_user_id'],
              'nick_name': result['user_name'],
              'pfp_image_url': result['profile_image_url'],
              'biography': result['biography'],
            });
      }
    } catch (_) {
      if (mounted) setState(() => _searchError = 'Arama başarısız');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _blockFound() async {
    if (_foundUser == null) return;

    final userId = (_foundUser!['user_id'] ?? _foundUser!['id']) as String?;
    debugPrint('🔍 userId resolved: $userId'); // ← Bunu ekle

    if (userId == null) return;
    debugPrint('🔍 foundUser keys: ${_foundUser!.keys.toList()}');
    debugPrint('🔍 foundUser data: $_foundUser');

    setState(() => _loadingIds.add(userId));
    final result = await _api.blockUser(userId);
    if (!mounted) return;

    if (result != null) {
      _snack('Kullanıcı engellendi ✅');
      _searchCtrl.clear();
      setState(() {
        _foundUser = null;
        _loadingIds.remove(userId);
      });
      _loadBlocked(); // listeyi yenile
      _tabCtrl.animateTo(0); // engelli listesine geç
    } else {
      _snack('Engellenemedi 😞');
      setState(() => _loadingIds.remove(userId));
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      backgroundColor: _textPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (_, sc) => Container(
        decoration: const BoxDecoration(
          color: _bgColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(children: [
          // ── Drag handle + başlık ─────────────────────────────────────────
          _Handle(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
            child: Row(children: [
              const Text(
                '🚫  Engellemeler',
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                    letterSpacing: -0.3),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                      color: _border, shape: BoxShape.circle),
                  child: const Icon(Icons.close, size: 16, color: _textMuted),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 12),

          // ── Tab bar ───────────────────────────────────────────────────────
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              color: _border.withOpacity(0.6),
              borderRadius: BorderRadius.circular(12),
            ),
            child: TabBar(
              controller: _tabCtrl,
              indicator: BoxDecoration(
                color: _cardColor,
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.06),
                      blurRadius: 4,
                      offset: const Offset(0, 1))
                ],
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              labelColor: _textPrimary,
              unselectedLabelColor: _textMuted,
              labelStyle:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              dividerColor: Colors.transparent,
              tabs: [
                const Tab(text: 'Engellenenler'),
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(Icons.person_add_alt_1_outlined, size: 14),
                      SizedBox(width: 4),
                      Text('Engelle'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),

          // ── Tab içerikleri ────────────────────────────────────────────────
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              children: [
                _BlockedListTab(
                  isLoading: _loadingList,
                  users: _blockedUsers,
                  loadingIds: _loadingIds,
                  onUnblock: _unblock,
                  scrollController: sc,
                ),
                _SearchBlockTab(
                  controller: _searchCtrl,
                  searching: _searching,
                  foundUser: _foundUser,
                  searchError: _searchError,
                  loadingIds: _loadingIds,
                  onSearch: _searchUser,
                  onBlock: _blockFound,
                  onClear: () => setState(() {
                    _foundUser = null;
                    _searchError = null;
                    _searchCtrl.clear();
                  }),
                ),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

// ── Engelli liste tab ─────────────────────────────────────────────────────────

class _BlockedListTab extends StatelessWidget {
  final bool isLoading;
  final List<Map<String, dynamic>> users;
  final Set<String> loadingIds;
  final void Function(String) onUnblock;
  final ScrollController scrollController;

  const _BlockedListTab({
    required this.isLoading,
    required this.users,
    required this.loadingIds,
    required this.onUnblock,
    required this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator(color: _teal));
    }
    if (users.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.check_circle_outline_rounded,
              size: 52, color: _teal.withOpacity(0.45)),
          const SizedBox(height: 10),
          const Text('Engellediğin kimse yok',
              style: TextStyle(color: _textMuted, fontSize: 15)),
        ]),
      );
    }

    return ListView.separated(
      controller: scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: users.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final u = users[i];
        final uid = u['id'] as String? ?? '';
        final isLoading = loadingIds.contains(uid);

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: _cardColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _border),
          ),
          child: Row(children: [
            // Avatar
            CircleAvatar(
              radius: 22,
              backgroundColor: _border,
              backgroundImage: (u['avatar'] as String?)?.isNotEmpty == true
                  ? CachedNetworkImageProvider(u['avatar'] as String)
                  : null,
              child: (u['avatar'] as String?)?.isNotEmpty != true
                  ? const Icon(Icons.person, color: _textMuted, size: 20)
                  : null,
            ),
            const SizedBox(width: 12),

            // İsim + tarih
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '@${u['username'] ?? 'kullanici'}',
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _textPrimary),
                  ),
                  if ((u['blocked_at'] as String?)?.isNotEmpty == true)
                    Text(
                      _formatDate(u['blocked_at'] as String),
                      style: const TextStyle(fontSize: 11, color: _textMuted),
                    ),
                ],
              ),
            ),

            // Engel kaldır butonu
            isLoading
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child:
                        CircularProgressIndicator(strokeWidth: 2, color: _teal),
                  )
                : OutlinedButton(
                    onPressed: () => onUnblock(uid),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _teal,
                      side: BorderSide(color: _teal.withOpacity(0.4)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                      textStyle: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    child: const Text('Engeli Kaldır'),
                  ),
          ]),
        );
      },
    );
  }

  String _formatDate(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      return '${dt.day}.${dt.month}.${dt.year}\'de engellendi';
    } catch (_) {
      return '';
    }
  }
}

// ── Kullanıcı arama & engelle tab ─────────────────────────────────────────────

class _SearchBlockTab extends StatelessWidget {
  final TextEditingController controller;
  final bool searching;
  final Map<String, dynamic>? foundUser;
  final String? searchError;
  final Set<String> loadingIds;
  final VoidCallback onSearch;
  final VoidCallback onBlock;
  final VoidCallback onClear;

  const _SearchBlockTab({
    required this.controller,
    required this.searching,
    required this.foundUser,
    required this.searchError,
    required this.loadingIds,
    required this.onSearch,
    required this.onBlock,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Bilgi kutusu
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFE07B39).withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Icon(Icons.info_outline_rounded,
                    size: 15, color: Color(0xFFE07B39)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Kullanıcı adını yazarak birini engelleyebilirsin. '
                    'Engellenen kişiler seni göremez, sana mesaj atamaz.',
                    style: TextStyle(
                        fontSize: 12, color: Color(0xFFE07B39), height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Arama alanı
          Row(children: [
            Expanded(
              child: TextField(
                controller: controller,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => onSearch(),
                style: const TextStyle(fontSize: 14, color: _textPrimary),
                decoration: InputDecoration(
                  hintText: 'Kullanıcı adı ara...',
                  hintStyle: const TextStyle(color: _textMuted),
                  prefixIcon:
                      const Icon(Icons.search, color: _textMuted, size: 20),
                  suffixIcon: controller.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close,
                              size: 16, color: _textMuted),
                          onPressed: onClear,
                        )
                      : null,
                  filled: true,
                  fillColor: _cardColor,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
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
            ),
            const SizedBox(width: 10),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: searching ? null : onSearch,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _teal,
                  disabledBackgroundColor: _teal.withOpacity(0.4),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: searching
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2),
                      )
                    : const Text('Ara',
                        style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w600)),
              ),
            ),
          ]),

          // Hata mesajı
          if (searchError != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFD93B3B).withOpacity(0.07),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(children: [
                const Icon(Icons.error_outline,
                    size: 16, color: Color(0xFFD93B3B)),
                const SizedBox(width: 8),
                Text(searchError!,
                    style: const TextStyle(
                        fontSize: 13, color: Color(0xFFD93B3B))),
              ]),
            ),
          ],

          // Bulunan kullanıcı
          if (foundUser != null) ...[
            const SizedBox(height: 16),
            _FoundUserCard(
              user: foundUser!,
              loadingIds: loadingIds,
              onBlock: onBlock,
            ),
          ],
        ],
      ),
    );
  }
}

class _FoundUserCard extends StatelessWidget {
  final Map<String, dynamic> user;
  final Set<String> loadingIds;
  final VoidCallback onBlock;

  const _FoundUserCard({
    required this.user,
    required this.loadingIds,
    required this.onBlock,
  });

  @override
  Widget build(BuildContext context) {
    final userId = (user['user_id'] ?? user['id']) as String? ?? '';
    final nick = user['nick_name'] as String? ?? 'kullanici';
    final pfp = user['pfp_image_url'] as String?;
    final bio = user['biography'] as String?;
    final isLoading = loadingIds.contains(userId);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        children: [
          Row(children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: _border,
              backgroundImage: pfp?.isNotEmpty == true
                  ? CachedNetworkImageProvider(pfp!)
                  : null,
              child: pfp?.isNotEmpty != true
                  ? const Icon(Icons.person, color: _textMuted, size: 24)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '@$nick',
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _textPrimary),
                  ),
                  if (bio?.isNotEmpty == true)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        bio!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: _textMuted),
                      ),
                    ),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 12),
          const Divider(height: 1, color: _border),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isLoading ? null : onBlock,
              icon: isLoading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2),
                    )
                  : const Icon(Icons.block_rounded,
                      size: 16, color: Colors.white),
              label: Text(
                isLoading ? 'Engelleniyor...' : '@$nick Kullanıcısını Engelle',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD93B3B),
                disabledBackgroundColor:
                    const Color(0xFFD93B3B).withOpacity(0.4),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// DESTEK MESAJI SHEET
// ═════════════════════════════════════════════════════════════════════════════

class SupportMessageSheet extends StatefulWidget {
  const SupportMessageSheet({super.key});

  @override
  State<SupportMessageSheet> createState() => _SupportMessageSheetState();
}

class _SupportMessageSheetState extends State<SupportMessageSheet> {
  final _api = ApiProvider();
  final _msgCtrl = TextEditingController();
  String _category = 'general';
  bool _submitting = false;
  bool _submitted = false;

  static const _categories = [
    ('general', '💬', 'Genel'),
    ('bug', '🐛', 'Hata Bildirimi'),
    ('account', '👤', 'Hesap Sorunu'),
    ('other', '📋', 'Diğer'),
  ];

  static const _maxLen = 5000;

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final msg = _msgCtrl.text.trim();
    if (msg.isEmpty) {
      _snack('Mesaj boş bırakılamaz');
      return;
    }
    if (msg.length > _maxLen) {
      _snack('Mesaj çok uzun');
      return;
    }

    setState(() => _submitting = true);

    final ok =
        await _api.submitSupportMessage(message: msg, category: _category);

    if (!mounted) return;
    setState(() => _submitting = false);

    if (ok) {
      setState(() => _submitted = true);
    } else {
      _snack('Gönderilemedi, tekrar deneyin 😞');
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      backgroundColor: _textPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: _bgColor,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
          20, 16, 20, MediaQuery.of(context).viewInsets.bottom + 32),
      child: _submitted ? _buildSuccess() : _buildForm(),
    );
  }

  // ── Başarı ekranı ──────────────────────────────────────────────────────────

  Widget _buildSuccess() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Handle(),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _teal.withOpacity(0.10),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.check_circle_outline_rounded,
              color: _teal, size: 52),
        ),
        const SizedBox(height: 16),
        const Text(
          'Mesajın Alındı!',
          style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: _textPrimary,
              letterSpacing: -0.3),
        ),
        const SizedBox(height: 8),
        const Text(
          'En kısa sürede geri döneceğiz.\nBizi tercih ettiğin için teşekkürler.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: _textMuted, height: 1.5),
        ),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: _teal,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            child: const Text('Tamam',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700)),
          ),
        ),
      ],
    );
  }

  // ── Form ───────────────────────────────────────────────────────────────────

  Widget _buildForm() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Handle + başlık
        _Handle(),
        Row(children: [
          const Text(
            '📩  Bize Ulaşın',
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: _textPrimary,
                letterSpacing: -0.3),
          ),
          const Spacer(),
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration:
                  const BoxDecoration(color: _border, shape: BoxShape.circle),
              child: const Icon(Icons.close, size: 16, color: _textMuted),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        const Text(
          'Hata bildir, öneri yaz veya hesap sorunlarını ilet.',
          style: TextStyle(fontSize: 13, color: _textMuted, height: 1.4),
        ),
        const SizedBox(height: 20),

        // Kategori seçici
        const Text(
          'Konu',
          style: TextStyle(
              fontSize: 13, fontWeight: FontWeight.w700, color: _textPrimary),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final (val, emoji, label) = _categories[i];
              final selected = _category == val;
              return GestureDetector(
                onTap: () => setState(() => _category = val),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: selected ? _teal : _cardColor,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: selected ? _teal : _border.withOpacity(0.8)),
                  ),
                  child: Text(
                    '$emoji  $label',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : _textPrimary,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 16),

        // Mesaj alanı
        const Text(
          'Mesajın',
          style: TextStyle(
              fontSize: 13, fontWeight: FontWeight.w700, color: _textPrimary),
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _msgCtrl,
          builder: (_, value, __) {
            final len = value.text.length;
            final near = len > _maxLen * 0.85;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                TextField(
                  controller: _msgCtrl,
                  maxLines: 5,
                  maxLength: _maxLen,
                  buildCounter: (_,
                          {required currentLength,
                          required isFocused,
                          maxLength}) =>
                      null, // gizle, kendimiz göstereceğiz
                  style: const TextStyle(
                      fontSize: 14, color: _textPrimary, height: 1.5),
                  decoration: InputDecoration(
                    hintText: 'Yaşadığın sorunu veya önerini buraya yaz...',
                    hintStyle: const TextStyle(color: _textMuted, fontSize: 13),
                    filled: true,
                    fillColor: _cardColor,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: _border)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: _border)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: _teal)),
                    contentPadding: const EdgeInsets.all(14),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$len / $_maxLen',
                  style: TextStyle(
                      fontSize: 11,
                      color: near ? const Color(0xFFE07B39) : _textMuted),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),

        // Gönder butonu
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _submitting ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: _teal,
              disabledBackgroundColor: _teal.withOpacity(0.4),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            child: _submitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2),
                  )
                : const Text(
                    'Gönder',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700),
                  ),
          ),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// YARDIMCI
// ═════════════════════════════════════════════════════════════════════════════

class _Handle extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 40,
          height: 4,
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
              color: _border, borderRadius: BorderRadius.circular(2)),
        ),
      );
}
