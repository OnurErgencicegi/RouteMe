import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/flask_request/notification_model.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';
import 'package:routeappyeni/social/funciton/activity_detail_page.dart';
import 'package:routeappyeni/social/suggested_users_widget.dart';
import 'package:routeappyeni/globals.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFF3EC9B4);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF4F6F8);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);
const _red = Color(0xFFE53935);

// ─────────────────────────────────────────────────────────────────────────────

/// Zildeki okunmamış bildirim sayısı. Panel açılıp bildirimler görülünce
/// sıfırlanır; başlık bunu dinler.
final ValueNotifier<int> unreadNotificationCount = ValueNotifier<int>(0);

Future<void> _refreshUnreadCount() async {
  try {
    unreadNotificationCount.value =
        await ApiProvider().getUnreadNotificationCount();
  } catch (e) {
    debugPrint('❌ [HEADER] Unread count error: $e');
  }
}

/// Bildirimler sayfasını açar (zil ve akıştaki öneri satırı buradan açar).
Future<void> showNotificationPanel(BuildContext context) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (_) => const NotificationPanel(),
  );
  await _refreshUnreadCount();
}

class CustomHeader extends StatefulWidget {
  final String title;

  /// Verilirse başlık yerine, dokununca aramayı açan bir arama çubuğu çizilir.
  final VoidCallback? onSearchTap;

  const CustomHeader({
    Key? key,
    this.title = 'RouteApp',
    this.onSearchTap,
  }) : super(key: key);

  @override
  State<CustomHeader> createState() => _CustomHeaderState();
}

class _CustomHeaderState extends State<CustomHeader> {
  int _unreadCount = unreadNotificationCount.value;

  @override
  void initState() {
    super.initState();
    timeago.setLocaleMessages('tr', timeago.TrMessages());
    unreadNotificationCount.addListener(_onUnreadChanged);
    _refreshUnreadCount();
  }

  @override
  void dispose() {
    unreadNotificationCount.removeListener(_onUnreadChanged);
    super.dispose();
  }

  void _onUnreadChanged() {
    if (mounted) setState(() => _unreadCount = unreadNotificationCount.value);
  }

  @override
  Widget build(BuildContext context) {
    final search = widget.onSearchTap;
    // Beyaz zeminde saat ve durum simgeleri koyu çizilsin.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: _buildBar(search),
    );
  }

  Widget _buildBar(VoidCallback? search) {
    return Container(
      color: _cardColor,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, 8, 14, search != null ? 6 : 10),
          child: Row(
            children: [
              if (search != null) ...[
                Expanded(child: _buildSearchField(search)),
              ] else ...[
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
              const SizedBox(width: 10),
              _buildNotificationButton(),
            ],
          ),
        ),
      ),
    );
  }

  /// Yazı alanı gibi görünür ama dokununca arama sayfasını açar.
  Widget _buildSearchField(VoidCallback onTap) {
    return Semantics(
      button: true,
      label: 'Ara',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F3F5),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            children: [
              Icon(Icons.search_rounded, size: 20, color: Color(0xFF7A7A7A)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Kullanıcı, mekân, rota ara',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14.5, color: Color(0xFF7A7A7A)),
                ),
              ),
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
              borderRadius: BorderRadius.circular(19),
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

  void _showNotifications() => showNotificationPanel(context);
}

// ─────────────────────────────────────────────────────────────────────────────
// Notification Panel — değişmedi
// ─────────────────────────────────────────────────────────────────────────────

class NotificationPanel extends StatefulWidget {
  const NotificationPanel({Key? key}) : super(key: key);

  @override
  State<NotificationPanel> createState() => _NotificationPanelState();
}

class _NotificationPanelState extends State<NotificationPanel> {
  final ApiProvider _apiProvider = ApiProvider();
  List<NotificationModel> _notifications = [];
  List<Map<String, dynamic>> _suggested = [];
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

  Future<void> _fetchNotifications() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final suggestedFuture =
          _apiProvider.fetchSuggestedUsers(cityId: globalCityId);
      final response = await _apiProvider.getNotifications(limit: 100);
      final suggested = await suggestedFuture;
      if (!mounted) return;
      setState(() {
        if (response != null) {
          _notifications = response.notifications;
          _unreadCount = response.unreadCount;
        }
        _suggested = suggested;
        _isLoading = false;
      });
      _groupNotifications();
      // Görüldü: zil rozeti söner. Bu açılışta yeniler "Yeni" başlığı
      // altında kalır; bir sonraki açılışta "Daha önce"ye iner.
      if (response != null && response.unreadCount > 0) {
        unreadNotificationCount.value = 0;
        await _apiProvider.markAllNotificationsAsRead();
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

  void _removeLocally(String notifId) {
    if (!mounted) return;
    setState(() {
      _notifications.removeWhere((n) => n.id == notifId);
      _unreadCount = _notifications.where((n) => !n.isRead).length;
    });
    _groupNotifications();
  }

  void _markReadLocally(String notifId) {
    if (!mounted) return;
    final idx = _notifications.indexWhere((n) => n.id == notifId);
    if (idx == -1) return;
    _notifications[idx] = _notifications[idx].copyWith(isRead: true);
    setState(() {
      _unreadCount = _notifications.where((n) => !n.isRead).length;
    });
    _groupNotifications();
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
      case 'wishlist_add':
        if (n.activityId != null) {
          Navigator.pop(context);
          Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) =>
                      ActivityDetailPage(activityId: n.activityId!)));
        }
        break;
      case 'follow_accepted':
      case 'follow_request':
      case 'follow':
      case 'wish_visited':
      case 'route_completed':
        Navigator.pop(context);
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) =>
                    VisitProfileScreen(nickName: n.sender.nickName)));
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
            builder: (_) => VisitProfileScreen(nickName: n.sender.nickName)));
  }

  Future<void> _acceptFollow(NotificationModel n) async {
    if (_processingIds.contains(n.id)) return;
    setState(() => _processingIds.add(n.id));
    _removeLocally(n.id);
    try {
      await _apiProvider.acceptFollowRequest(n.sender.userId);
      await _apiProvider.deleteNotification(n.id);
    } catch (_) {}
    if (mounted) {
      setState(() => _processingIds.remove(n.id));
      _snack('${n.sender.nickName} artık seni takip ediyor 🎉', color: _teal);
    }
  }

  /// "Sen de takip et": takip bildirimindeki kişiyi geri takip eder.
  Future<void> _followBack(NotificationModel n) async {
    if (_processingIds.contains(n.id)) return;
    setState(() => _processingIds.add(n.id));
    final result = await _apiProvider.sendFollowRequest(n.sender.userId);
    if (!mounted) return;
    setState(() {
      _processingIds.remove(n.id);
      if (result != null) {
        final idx = _notifications.indexWhere((x) => x.id == n.id);
        if (idx != -1) {
          _notifications[idx] =
              _notifications[idx].copyWith(followingBack: true);
        }
      }
    });
    if (result == null) {
      _snack('Takip edilemedi, tekrar dene');
    } else if (result['status'] == 'pending') {
      _snack('${n.sender.nickName} için takip isteği gönderildi');
    } else {
      _snack('${n.sender.nickName} takip ediliyor', color: _teal);
    }
  }

  Future<void> _rejectFollow(NotificationModel n) async {
    if (_processingIds.contains(n.id)) return;
    setState(() => _processingIds.add(n.id));
    _removeLocally(n.id);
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
      case 'follow':
        return 'Takipler';
      case 'wishlist_add':
        return 'Listeye Ekleyenler';
      case 'wish_visited':
        return 'Listendeki Yerler';
      case 'route_completed':
        return 'Rotalar';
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
      case 'Takipler':
        return Icons.person_add_rounded;
      case 'Listeye Ekleyenler':
        return Icons.bookmark_added_rounded;
      case 'Listendeki Yerler':
        return Icons.location_on_rounded;
      case 'Rotalar':
        return Icons.route_rounded;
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
      case 'Takipler':
      case 'Listeye Ekleyenler':
      case 'Rotalar':
        return _teal;
      case 'Listendeki Yerler':
        return const Color(0xFFD4845A);
      default:
        return _textMuted;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: const BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 36,
            height: 4,
            decoration: BoxDecoration(
                color: _border, borderRadius: BorderRadius.circular(2)),
          ),
          Container(
            color: _cardColor,
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
            child: Row(
              children: [
                const Text(
                  'Bildirimler',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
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
                    child: Text('$_unreadCount',
                        style: const TextStyle(
                            color: _teal,
                            fontWeight: FontWeight.w700,
                            fontSize: 12)),
                  ),
                ],
              ],
            ),
          ),
          Container(height: 1, color: _border),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: _teal))
                : _notifications.isEmpty && _suggested.isEmpty
                    ? _buildEmptyState()
                    : RefreshIndicator(
                        onRefresh: _fetchNotifications,
                        color: _teal,
                        child: ListView(
                          padding: const EdgeInsets.only(bottom: 24),
                          children: [
                            if (_notifications.isEmpty)
                              _buildEmptyNote()
                            else
                              ..._buildSections(),
                            SuggestedPeopleList(
                              users: _suggested,
                              separated: _notifications.isNotEmpty,
                            ),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  /// Bildirim yok ama öneri var: boş ekran yerine küçük bir not.
  Widget _buildEmptyNote() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _bgColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Row(
        children: [
          Icon(Icons.notifications_off_outlined, size: 22, color: _teal),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Henüz bildirim yok',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _textPrimary)),
                SizedBox(height: 2),
                Text('Beğeni, yorum ve takip istekleri burada görünür',
                    style: TextStyle(fontSize: 12, color: _textMuted)),
              ],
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
          const Text('Henüz bildirim yok',
              style: TextStyle(
                  fontSize: 18,
                  color: _textPrimary,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          const Text('Beğeni, yorum ve takip istekleri burada görünür',
              style: TextStyle(fontSize: 14, color: _textMuted)),
        ],
      ),
    );
  }

  /// Düz, zamana göre sıralı liste: önce takip istekleri, sonra okunmamışlar,
  /// sonra eskiler. Hiçbir şey kapalı bir başlığın arkasında kalmaz.
  List<Widget> _buildSections() {
    final all = [..._notifications]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final requests = all.where((n) => n.type == 'follow_request').toList();
    final rest = all.where((n) => n.type != 'follow_request').toList();
    final fresh = rest.where((n) => !n.isRead).toList();
    final older = rest.where((n) => n.isRead).toList();

    Widget label(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
          child: Text(text,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _textMuted)),
        );

    return [
      if (requests.isNotEmpty) ...[
        label('Takip istekleri'),
        ...requests.map(_buildSwipeableItem),
      ],
      if (fresh.isNotEmpty) ...[
        label('Yeni'),
        ...fresh.map(_buildSwipeableItem),
      ],
      if (older.isNotEmpty) ...[
        label(fresh.isEmpty && requests.isEmpty ? 'Tümü' : 'Daha önce'),
        ...older.map(_buildSwipeableItem),
      ],
    ];
  }

  Widget _buildSwipeableItem(NotificationModel n) {
    return Dismissible(
      key: ValueKey(n.id),
      direction: DismissDirection.endToStart,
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
        return true;
      },
      onDismissed: (_) => _deleteNotification(n),
      child: _buildNotificationItem(n),
    );
  }

  Widget _buildNotificationItem(NotificationModel n) {
    final isProcessing = _processingIds.contains(n.id);
    final isFollowRequest = n.type == 'follow_request';
    final canFollowBack = n.type == 'follow' && !n.followingBack;
    final timeAgo = timeago.format(n.createdAt, locale: 'tr');

    return InkWell(
      onTap: isFollowRequest ? null : () => _handleContentTap(n),
      child: Container(
        decoration: BoxDecoration(
          color: n.isRead ? _cardColor : _tealPale.withOpacity(0.45),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: () => _handleAvatarTap(n),
              child: Stack(clipBehavior: Clip.none, children: [
                _buildAvatars(n),
                Positioned(
                  right: -3,
                  bottom: -3,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: _catColor(_catName(n.type)),
                      shape: BoxShape.circle,
                      border: Border.all(color: _cardColor, width: 2),
                    ),
                    child: Icon(_catIcon(_catName(n.type)),
                        size: 10, color: Colors.white),
                  ),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n.getMessage(),
                    style: TextStyle(
                      fontWeight: n.isRead ? FontWeight.w400 : FontWeight.w600,
                      fontSize: 14,
                      color: _textPrimary,
                      height: 1.35,
                    ),
                  ),
                  if (n.text != null && !n.textInMessage) ...[
                    const SizedBox(height: 4),
                    Text(n.text!,
                        style: const TextStyle(
                            color: _textMuted, fontSize: 13, height: 1.4),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                  ],
                  const SizedBox(height: 3),
                  Text(timeAgo,
                      style: const TextStyle(fontSize: 12, color: _textMuted)),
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
                                        strokeWidth: 2, color: Colors.white))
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
            if (n.activityImage.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Image.network(
                    n.activityImage,
                    width: 42,
                    height: 42,
                    fit: BoxFit.cover,
                    cacheWidth: 126,
                    errorBuilder: (_, __, ___) =>
                        const SizedBox(width: 42, height: 42),
                  ),
                ),
              ),
            if (canFollowBack)
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Material(
                  color: _teal,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: isProcessing ? null : () => _followBack(n),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 11, vertical: 8),
                      child: isProcessing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Text('Sen de takip et',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white)),
                    ),
                  ),
                ),
              ),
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
          radius: 24, backgroundImage: NetworkImage(n.sender.pfpImageUrl!));
    }
    return CircleAvatar(
      radius: 24,
      backgroundColor: color.withOpacity(0.12),
      child: Icon(_catIcon(_catName(n.type)), color: color, size: 22),
    );
  }
}
