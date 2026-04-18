import 'package:flutter/material.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/flask_request/notification_model.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';
import 'package:routeappyeni/social/funciton/activity_detail_page.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFF3EC9B4);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF7F5F2);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);
const _red = Color(0xFFE53935);

// ─────────────────────────────────────────────────────────────────────────────

class CustomHeader extends StatefulWidget {
  final String title;
  final VoidCallback? onNotificationTap;
  final Function(String)? onSearch;

  const CustomHeader({
    Key? key,
    this.title = 'RouteApp',
    this.onNotificationTap,
    this.onSearch,
  }) : super(key: key);

  @override
  State<CustomHeader> createState() => _CustomHeaderState();
}

class _CustomHeaderState extends State<CustomHeader>
    with SingleTickerProviderStateMixin {
  bool _isSearchExpanded = false;
  final TextEditingController _searchController = TextEditingController();
  late AnimationController _animationController;
  late Animation<double> _animation;

  int _unreadCount = 0;
  final ApiProvider _apiProvider = ApiProvider();

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _animation =
        CurvedAnimation(parent: _animationController, curve: Curves.easeInOut);
    timeago.setLocaleMessages('tr', timeago.TrMessages());
    _fetchUnreadCount();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _fetchUnreadCount() async {
    try {
      final count = await _apiProvider.getUnreadNotificationCount();
      if (mounted) setState(() => _unreadCount = count);
    } catch (e) {
      debugPrint('❌ [HEADER] Unread count error: $e');
    }
  }

  void _toggleSearch() {
    setState(() {
      _isSearchExpanded = !_isSearchExpanded;
      if (_isSearchExpanded) {
        _animationController.forward();
      } else {
        _animationController.reverse();
        _searchController.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _cardColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  if (!_isSearchExpanded) ...[
                    _buildLogo(),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        widget.title,
                        style: const TextStyle(
                          color: _textPrimary,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                  ],
                  if (_isSearchExpanded)
                    Expanded(
                      child: FadeTransition(
                          opacity: _animation, child: _buildSearchBar()),
                    ),
                  Row(
                    children: [
                      _buildIconButton(
                        icon: _isSearchExpanded ? Icons.close : Icons.search,
                        onTap: _toggleSearch,
                      ),
                      const SizedBox(width: 8),
                      _buildNotificationButton(),
                    ],
                  ),
                ],
              ),
              if (!_isSearchExpanded) ...[
                const SizedBox(height: 10),
                _buildCompactSearchBar(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLogo() {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_teal, _tealLight],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(11),
      ),
      child: const Icon(Icons.route_rounded, color: Colors.white, size: 20),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: _bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _tealMid),
      ),
      child: TextField(
        controller: _searchController,
        autofocus: true,
        onChanged: widget.onSearch,
        style: const TextStyle(
            fontSize: 14, color: _textPrimary, fontWeight: FontWeight.w500),
        decoration: const InputDecoration(
          hintText: 'Rotalar, kullanıcılar ara...',
          hintStyle: TextStyle(color: _textMuted, fontSize: 14),
          prefixIcon: Icon(Icons.search_rounded, color: _teal, size: 18),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        ),
      ),
    );
  }

  Widget _buildCompactSearchBar() {
    return GestureDetector(
      onTap: _toggleSearch,
      child: Container(
        height: 42,
        decoration: BoxDecoration(
          color: _bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: const Row(
          children: [
            SizedBox(width: 14),
            Icon(Icons.search_rounded, color: _textMuted, size: 17),
            SizedBox(width: 10),
            Text('Rotalar, kullanıcılar ara...',
                style: TextStyle(color: _textMuted, fontSize: 14)),
          ],
        ),
      ),
    );
  }

  Widget _buildIconButton(
      {required IconData icon, required VoidCallback onTap}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: _tealPale,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: _tealMid, width: 1),
          ),
          child: Icon(icon, color: _teal, size: 18),
        ),
      ),
    );
  }

  Widget _buildNotificationButton() {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: _showNotifications,
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: _unreadCount > 0 ? _tealPale : _bgColor,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: _unreadCount > 0 ? _tealMid : _border,
                width: 1,
              ),
            ),
            child: Icon(
              _unreadCount > 0
                  ? Icons.notifications_rounded
                  : Icons.notifications_outlined,
              color: _unreadCount > 0 ? _teal : _textMuted,
              size: 18,
            ),
          ),
        ),
        if (_unreadCount > 0)
          Positioned(
            right: -4,
            top: -4,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: _red,
                shape: BoxShape.circle,
                border: Border.all(color: _cardColor, width: 2),
              ),
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              child: Text(
                _unreadCount > 99 ? '99+' : _unreadCount.toString(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }

  void _showNotifications() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      builder: (_) => const NotificationPanel(),
    );
    _fetchUnreadCount();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Notification Panel
// ─────────────────────────────────────────────────────────────────────────────

class NotificationPanel extends StatefulWidget {
  const NotificationPanel({Key? key}) : super(key: key);

  @override
  State<NotificationPanel> createState() => _NotificationPanelState();
}

class _NotificationPanelState extends State<NotificationPanel> {
  final ApiProvider _apiProvider = ApiProvider();
  List<NotificationModel> _notifications = [];
  bool _isLoading = true;
  int _unreadCount = 0;

  Map<String, List<NotificationModel>> _groupedNotifications = {};
  final Set<String> _processingIds = {};

  @override
  void initState() {
    super.initState();
    timeago.setLocaleMessages('tr', timeago.TrMessages());
    _fetchNotifications();
  }

  // ─── Fetch ──────────────────────────────────────────────────────────────

  Future<void> _fetchNotifications() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final response = await _apiProvider.getNotifications(limit: 100);
      if (response != null && mounted) {
        setState(() {
          _notifications = response.notifications;
          _unreadCount = response.unreadCount;
          _isLoading = false;
        });
        _groupNotifications();
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _groupNotifications() {
    final temp = <String, List<NotificationModel>>{};
    for (final n in _notifications) {
      final cat = _catName(n.type);
      temp.putIfAbsent(cat, () => []).add(n);
    }
    if (mounted) setState(() => _groupedNotifications = temp);
  }

  // ─── Optimistic helpers ──────────────────────────────────────────────────

  /// Bildirimi local listeden hemen kaldır, sonra sunucuya gönder.
  void _removeLocally(String notifId) {
    if (!mounted) return;
    setState(() {
      _notifications.removeWhere((n) => n.id == notifId);
      _unreadCount = _notifications.where((n) => !n.isRead).length;
    });
    _groupNotifications();
  }

  /// Bildirimi okundu olarak local'de işaretle.
  void _markReadLocally(String notifId) {
    if (!mounted) return;
    final idx = _notifications.indexWhere((n) => n.id == notifId);
    if (idx == -1) return;
    final old = _notifications[idx];
    _notifications[idx] = NotificationModel(
      id: old.id,
      type: old.type,
      activityId: old.activityId,
      commentId: old.commentId,
      text: old.text,
      isRead: true,
      createdAt: old.createdAt,
      sender: old.sender,
      likeCount: old.likeCount,
      otherLikers: old.otherLikers,
    );
    setState(() {
      _unreadCount = _notifications.where((n) => !n.isRead).length;
    });
    _groupNotifications();
  }

  // ─── Actions ────────────────────────────────────────────────────────────

  Future<void> _markAllAsRead() async {
    if (_unreadCount == 0) return;
    setState(() {
      _notifications = _notifications
          .map((n) => NotificationModel(
                id: n.id,
                type: n.type,
                activityId: n.activityId,
                commentId: n.commentId,
                text: n.text,
                isRead: true,
                createdAt: n.createdAt,
                sender: n.sender,
                likeCount: n.likeCount,
                otherLikers: n.otherLikers,
              ))
          .toList();
      _unreadCount = 0;
    });
    _groupNotifications();
    await _apiProvider.markAllNotificationsAsRead();
  }

  Future<void> _deleteNotification(NotificationModel n) async {
    _removeLocally(n.id);
    await _apiProvider.deleteNotification(n.id);
  }

  void _handleContentTap(NotificationModel n) {
    _markReadLocally(n.id);
    _apiProvider.markNotificationsAsRead([n.id]);

    switch (n.type) {
      case 'like':
      case 'comment':
      case 'reply':
        if (n.activityId != null) {
          Navigator.pop(context);
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ActivityDetailPage(activityId: n.activityId!),
            ),
          );
        }
        break;
      case 'follow_accepted':
      case 'follow_request':
        Navigator.pop(context);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => VisitProfileScreen(nickName: n.sender.nickName),
          ),
        );
        break;
    }
  }

  void _handleAvatarTap(NotificationModel n) {
    _markReadLocally(n.id);
    _apiProvider.markNotificationsAsRead([n.id]);
    Navigator.pop(context);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VisitProfileScreen(nickName: n.sender.nickName),
      ),
    );
  }

  Future<void> _acceptFollow(NotificationModel n) async {
    if (_processingIds.contains(n.id)) return;
    setState(() => _processingIds.add(n.id));

    // 1. Hemen local'den kaldır
    _removeLocally(n.id);

    // 2. Arka planda sunucuya gönder
    try {
      await _apiProvider.acceptFollowRequest(n.sender.userId);
      await _apiProvider.deleteNotification(n.id);
    } catch (_) {}

    if (mounted) {
      setState(() => _processingIds.remove(n.id));
      _snack('${n.sender.nickName} artık seni takip ediyor 🎉', color: _teal);
    }
  }

  Future<void> _rejectFollow(NotificationModel n) async {
    if (_processingIds.contains(n.id)) return;
    setState(() => _processingIds.add(n.id));

    // 1. Hemen local'den kaldır
    _removeLocally(n.id);

    // 2. Arka planda sunucuya gönder
    try {
      await _apiProvider.deleteNotification(n.id);
    } catch (_) {}

    if (mounted) {
      setState(() => _processingIds.remove(n.id));
      _snack('Takip isteği reddedildi');
    }
  }

  void _snack(String msg, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      backgroundColor: color ?? _textPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }

  // ─── Helpers ────────────────────────────────────────────────────────────

  String _catName(String type) {
    switch (type) {
      case 'like':
        return 'Beğeniler';
      case 'comment':
        return 'Yorumlar';
      case 'reply':
        return 'Yanıtlar';
      case 'follow_request':
        return 'Takip İstekleri';
      case 'follow_accepted':
        return 'Kabul Edilen Takipler';
      default:
        return 'Diğer';
    }
  }

  IconData _catIcon(String cat) {
    switch (cat) {
      case 'Beğeniler':
        return Icons.favorite_rounded;
      case 'Yorumlar':
        return Icons.comment_rounded;
      case 'Yanıtlar':
        return Icons.reply_rounded;
      case 'Takip İstekleri':
        return Icons.person_add_rounded;
      case 'Kabul Edilen Takipler':
        return Icons.check_circle_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  Color _catColor(String cat) {
    switch (cat) {
      case 'Beğeniler':
        return _red;
      case 'Yorumlar':
        return const Color(0xFF4A9CC8);
      case 'Yanıtlar':
        return const Color(0xFF5BA85A);
      case 'Takip İstekleri':
        return const Color(0xFFD4845A);
      case 'Kabul Edilen Takipler':
        return _teal;
      default:
        return _textMuted;
    }
  }

  // ─── Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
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
                const Text(
                  'Bildirimler',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: _textPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
                if (_unreadCount > 0) ...[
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
                      '$_unreadCount',
                      style: const TextStyle(
                          color: _teal,
                          fontWeight: FontWeight.w700,
                          fontSize: 12),
                    ),
                  ),
                ],
                const Spacer(),
                if (_unreadCount > 0)
                  GestureDetector(
                    onTap: _markAllAsRead,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: _teal,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'Tümünü Oku',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700),
                      ),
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
                : _notifications.isEmpty
                    ? _buildEmptyState()
                    : RefreshIndicator(
                        onRefresh: _fetchNotifications,
                        color: _teal,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          children: _groupedNotifications.entries
                              .map((e) => _buildCategoryGroup(e.key, e.value))
                              .toList(),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: _tealPale,
              shape: BoxShape.circle,
              border: Border.all(color: _tealMid, width: 1.5),
            ),
            child: const Icon(Icons.notifications_off_outlined,
                size: 40, color: _teal),
          ),
          const SizedBox(height: 20),
          const Text('Henüz bildiriminiz yok',
              style: TextStyle(
                  fontSize: 18,
                  color: _textPrimary,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          const Text('Yeni aktiviteler burada görünecek',
              style: TextStyle(fontSize: 14, color: _textMuted)),
        ],
      ),
    );
  }

  Widget _buildCategoryGroup(String cat, List<NotificationModel> items) {
    final icon = _catIcon(cat);
    final color = _catColor(cat);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 3))
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: ExpansionTile(
          initiallyExpanded: cat == 'Takip İstekleri',
          leading: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withOpacity(0.10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: color.withOpacity(0.22), width: 1),
            ),
            child: Icon(icon, color: color, size: 17),
          ),
          title: Text(
            cat,
            style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: _textPrimary,
                letterSpacing: -0.3),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: color.withOpacity(0.22), width: 1),
                ),
                child: Text(
                  '${items.length}',
                  style: TextStyle(
                      color: color, fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.keyboard_arrow_down_rounded,
                  color: _textMuted, size: 20),
            ],
          ),
          children: items.map((n) => _buildSwipeableItem(n)).toList(),
        ),
      ),
    );
  }

  // ─── Swipeable item ───────────────────────────────────────────────────────

  Widget _buildSwipeableItem(NotificationModel n) {
    return Dismissible(
      key: ValueKey(n.id),
      direction: DismissDirection.endToStart,
      // Kırmızı sil arka planı
      background: Container(
        color: _red.withOpacity(0.12),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.delete_outline_rounded, color: _red, size: 22),
            SizedBox(height: 4),
            Text('Sil',
                style: TextStyle(
                    fontSize: 11, color: _red, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
      confirmDismiss: (_) async {
        // İstek bildirimleri için onay iste
        if (n.type == 'follow_request') {
          return await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              title: const Text('İsteği Sil',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              content:
                  const Text('Takip isteği bildirimini silmek istiyor musun?'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Vazgeç',
                        style: TextStyle(color: _textMuted))),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: _red,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10))),
                  child:
                      const Text('Sil', style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
          );
        }
        return true; // Diğerleri direkt silinsin
      },
      onDismissed: (_) => _deleteNotification(n),
      child: _buildNotificationItem(n),
    );
  }

  // ─── Notification item ────────────────────────────────────────────────────

  Widget _buildNotificationItem(NotificationModel n) {
    final isProcessing = _processingIds.contains(n.id);
    final isFollowRequest = n.type == 'follow_request';
    final timeAgo = timeago.format(n.createdAt, locale: 'tr');

    return InkWell(
      onTap: isFollowRequest ? null : () => _handleContentTap(n),
      child: Container(
        decoration: BoxDecoration(
          color: n.isRead ? _cardColor : _tealPale.withOpacity(0.55),
          border: const Border(bottom: BorderSide(color: _border)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Avatar
            GestureDetector(
              onTap: () => _handleAvatarTap(n),
              child: _buildAvatars(n),
            ),
            const SizedBox(width: 12),

            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n.getMessage(),
                    style: TextStyle(
                      fontWeight:
                          n.isRead ? FontWeight.normal : FontWeight.bold,
                      fontSize: 14,
                      color: _textPrimary,
                      height: 1.35,
                    ),
                  ),
                  if (n.text != null) ...[
                    const SizedBox(height: 4),
                    Text(n.text!,
                        style: const TextStyle(
                            color: _textMuted, fontSize: 13, height: 1.4),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                  ],
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      const Icon(Icons.access_time_rounded,
                          size: 11, color: _textMuted),
                      const SizedBox(width: 4),
                      Text(timeAgo,
                          style:
                              const TextStyle(fontSize: 11, color: _textMuted)),
                    ],
                  ),

                  // Takip isteği butonları
                  if (isFollowRequest) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed:
                                isProcessing ? null : () => _acceptFollow(n),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _teal,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            child: isProcessing
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white),
                                  )
                                : const Text('Kabul Et',
                                    style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed:
                                isProcessing ? null : () => _rejectFollow(n),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _textMuted,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              side: const BorderSide(color: _border, width: 1),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            child: const Text('Reddet',
                                style: TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            // Okunmamış nokta
            if (!n.isRead && !isFollowRequest)
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 5, left: 6),
                decoration:
                    const BoxDecoration(color: _teal, shape: BoxShape.circle),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatars(NotificationModel n) {
    if (n.type == 'like' && n.likeCount > 1) {
      return SizedBox(
        width: 48,
        height: 48,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              child: Container(
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: _cardColor, width: 2)),
                child: CircleAvatar(
                  radius: 16,
                  backgroundImage: n.sender.pfpImageUrl != null
                      ? NetworkImage(n.sender.pfpImageUrl!)
                      : null,
                  backgroundColor: _tealPale,
                  child: n.sender.pfpImageUrl == null
                      ? const Icon(Icons.person, size: 16, color: _teal)
                      : null,
                ),
              ),
            ),
            if (n.otherLikers.isNotEmpty)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: _cardColor, width: 2)),
                  child: CircleAvatar(
                    radius: 16,
                    backgroundImage: n.otherLikers[0].pfpImageUrl != null
                        ? NetworkImage(n.otherLikers[0].pfpImageUrl!)
                        : null,
                    backgroundColor: const Color(0xFFFFEBEE),
                    child: n.otherLikers[0].pfpImageUrl == null
                        ? const Icon(Icons.person, size: 16, color: _red)
                        : null,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    final color = _catColor(_catName(n.type));
    if (n.sender.pfpImageUrl != null && n.sender.pfpImageUrl!.isNotEmpty) {
      return CircleAvatar(
        radius: 24,
        backgroundImage: NetworkImage(n.sender.pfpImageUrl!),
      );
    }
    return CircleAvatar(
      radius: 24,
      backgroundColor: color.withOpacity(0.12),
      child: Icon(_catIcon(_catName(n.type)), color: color, size: 22),
    );
  }
}
