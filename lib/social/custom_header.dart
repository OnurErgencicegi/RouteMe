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

// ─────────────────────────────────────────────────────────────────────────────

/// Modern, özelleştirilebilir header widget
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
    _animation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    );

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
      if (mounted) {
        setState(() {
          _unreadCount = count;
        });
      }
    } catch (e) {
      debugPrint("❌ [HEADER] Unread count error: $e");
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
                        opacity: _animation,
                        child: _buildSearchBar(),
                      ),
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
        child: Row(
          children: [
            const SizedBox(width: 14),
            const Icon(Icons.search_rounded, color: _textMuted, size: 17),
            const SizedBox(width: 10),
            const Text(
              'Rotalar, kullanıcılar ara...',
              style: TextStyle(color: _textMuted, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIconButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          debugPrint("🔔 [HEADER] Button tapped!");
          onTap();
        },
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
          onTap: () {
            debugPrint("🔔 [NOTIFICATION] Button CLICKED!");
            _showNotifications();
          },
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
                color: const Color(0xFFE53935),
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
    debugPrint("📬 [NOTIFICATION] Opening modal...");

    try {
      final result = await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        isDismissible: true,
        enableDrag: true,
        builder: (context) {
          debugPrint("📬 [NOTIFICATION] Modal builder called");
          return const NotificationPanel();
        },
      );

      debugPrint("📬 [NOTIFICATION] Modal closed with result: $result");

      // Modal kapandıktan sonra badge'i güncelle
      _fetchUnreadCount();
    } catch (e) {
      debugPrint("❌ [NOTIFICATION] Modal error: $e");

      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Hata'),
            content: Text('Bildirimler açılamadı: $e'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Tamam'),
              ),
            ],
          ),
        );
      }
    }
  }
}

/// Bildirim paneli widget'ı (GRUPLANDIRILMIş - TABSIZ)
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

  final Set<String> _processingNotifications = {};

  @override
  void initState() {
    super.initState();
    debugPrint("📬 [PANEL] NotificationPanel initState");
    _fetchNotifications();
  }

  Future<void> _fetchNotifications() async {
    debugPrint("📬 [PANEL] Fetching all notifications");

    setState(() {
      _isLoading = true;
    });

    try {
      final response = await _apiProvider.getNotifications(limit: 100);

      debugPrint(
          "📬 [PANEL] Response: ${response?.notifications.length ?? 0} notifications");

      if (response != null && mounted) {
        setState(() {
          _notifications = response.notifications;
          _unreadCount = response.unreadCount;
          _isLoading = false;
        });

        _groupNotifications();
      }
    } catch (e) {
      debugPrint("❌ [NOTIFICATIONS PANEL] Error: $e");
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _groupNotifications() {
    final temp = <String, List<NotificationModel>>{};

    for (final notification in _notifications) {
      String category = _getCategoryName(notification.type);
      temp.putIfAbsent(category, () => []);
      temp[category]!.add(notification);
    }

    setState(() {
      _groupedNotifications = temp;
    });
  }

  String _getCategoryName(String type) {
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

  IconData _getCategoryIcon(String categoryName) {
    switch (categoryName) {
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

  Color _getCategoryColor(String categoryName) {
    switch (categoryName) {
      case 'Beğeniler':
        return const Color(0xFFE53935);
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

  Future<void> _markAllAsRead() async {
    if (_unreadCount == 0) return;

    final success = await _apiProvider.markAllNotificationsAsRead();

    if (success && mounted) {
      await _fetchNotifications();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Tüm bildirimler okundu işaretlendi'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: _textPrimary,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    }
  }

  Future<void> _markAsRead(NotificationModel notification) async {
    if (notification.isRead) return;

    final success =
        await _apiProvider.markNotificationsAsRead([notification.id]);

    if (success && mounted) {
      await _fetchNotifications();
    }
  }

  Future<void> _onRefresh() async {
    await _fetchNotifications();
  }

  void _handleAvatarTap(NotificationModel notification) {
    debugPrint(
        "👤 [NOTIFICATION] Avatar tapped: ${notification.sender.nickName}");
    _markAsRead(notification);
    Navigator.pop(context);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VisitProfileScreen(
          nickName: notification.sender.nickName,
        ),
      ),
    );
  }

  void _handleNotificationContentTap(NotificationModel notification) {
    debugPrint("🔔 [NOTIFICATION] Content tapped: ${notification.type}");
    _markAsRead(notification);

    switch (notification.type) {
      case 'like':
      case 'comment':
      case 'reply':
        if (notification.activityId != null) {
          Navigator.pop(context);
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => ActivityDetailPage(
                activityId: notification.activityId!,
              ),
            ),
          );
        }
        break;

      case 'follow_request':
        debugPrint("⚠️ [NOTIFICATION] Follow request - buttons handle this");
        break;

      case 'follow_accepted':
        Navigator.pop(context);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => VisitProfileScreen(
              nickName: notification.sender.nickName,
            ),
          ),
        );
        break;

      default:
        debugPrint("⚠️ [NOTIFICATION] Unknown type: ${notification.type}");
    }
  }

  Future<void> _handleAcceptFollowRequest(
      NotificationModel notification) async {
    if (_processingNotifications.contains(notification.id)) return;

    setState(() {
      _processingNotifications.add(notification.id);
    });

    debugPrint(
        "✅ [NOTIFICATION] Accepting follow request from: ${notification.sender.userId}");

    try {
      final result =
          await _apiProvider.acceptFollowRequest(notification.sender.userId);

      if (result != null && mounted) {
        final deleteSuccess =
            await _apiProvider.deleteNotification(notification.id);

        if (deleteSuccess) {
          debugPrint("✅ [NOTIFICATION] Follow request notification deleted");
          await _fetchNotifications();
        }

        setState(() {
          _processingNotifications.remove(notification.id);
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                  '${notification.sender.nickName} artık seni takip ediyor'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: _teal,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          );
        }
      } else {
        setState(() {
          _processingNotifications.remove(notification.id);
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('İstek kabul edilemedi'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: _textPrimary,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint("❌ [NOTIFICATION] Accept error: $e");

      setState(() {
        _processingNotifications.remove(notification.id);
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Hata: $e'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: _textPrimary,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    }
  }

  Future<void> _handleRejectFollowRequest(
      NotificationModel notification) async {
    if (_processingNotifications.contains(notification.id)) return;

    setState(() {
      _processingNotifications.add(notification.id);
    });

    debugPrint(
        "❌ [NOTIFICATION] Rejecting follow request from: ${notification.sender.userId}");

    try {
      final success = await _apiProvider.deleteNotification(notification.id);

      if (success && mounted) {
        await _fetchNotifications();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('İstek reddedildi'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: _textMuted,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          );
        }
      } else {
        setState(() {
          _processingNotifications.remove(notification.id);
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('İstek reddedilemedi'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: _textPrimary,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint("❌ [NOTIFICATION] Reject error: $e");

      setState(() {
        _processingNotifications.remove(notification.id);
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Hata: $e'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: _textPrimary,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    debugPrint("📬 [PANEL] Building NotificationPanel");

    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: const BoxDecoration(
        color: _bgColor,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(28),
          topRight: Radius.circular(28),
        ),
      ),
      child: Column(
        children: [
          // Handle bar
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: _border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Header
          Container(
            color: _cardColor,
            padding: const EdgeInsets.fromLTRB(24, 20, 20, 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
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
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: _tealPale,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: _tealMid, width: 1),
                        ),
                        child: Text(
                          _unreadCount.toString(),
                          style: const TextStyle(
                            color: _teal,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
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
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          Container(height: 1, color: _border),

          // Bildirim listesi (Gruplandırılmış)
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: _teal))
                : _notifications.isEmpty
                    ? _buildEmptyState()
                    : RefreshIndicator(
                        onRefresh: _onRefresh,
                        color: _teal,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          children:
                              _groupedNotifications.entries.map((category) {
                            return _buildCategoryGroup(
                              category.key,
                              category.value,
                            );
                          }).toList(),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryGroup(
      String categoryName, List<NotificationModel> notifications) {
    final icon = _getCategoryIcon(categoryName);
    final color = _getCategoryColor(categoryName);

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
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: ExpansionTile(
          initiallyExpanded: categoryName == 'Takip İstekleri',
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
            categoryName,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 15,
              color: _textPrimary,
              letterSpacing: -0.3,
            ),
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
                  '${notifications.length}',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.keyboard_arrow_down_rounded,
                  color: _textMuted, size: 20),
            ],
          ),
          children: notifications.map((notification) {
            return _buildNotificationItem(notification);
          }).toList(),
        ),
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
          const Text(
            'Henüz bildiriminiz yok',
            style: TextStyle(
              fontSize: 18,
              color: _textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Yeni aktiviteler burada görünecek',
            style: TextStyle(fontSize: 14, color: _textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationItem(NotificationModel notification) {
    final timeAgo = timeago.format(notification.createdAt, locale: 'tr');

    final isProcessing = _processingNotifications.contains(notification.id);
    final isFollowRequest = notification.type == 'follow_request';

    return InkWell(
      onTap: () => _handleNotificationContentTap(notification),
      child: Container(
        decoration: BoxDecoration(
          color: notification.isRead ? _cardColor : _tealPale.withOpacity(0.55),
          border: Border(bottom: BorderSide(color: _border)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildNotificationAvatars(notification),
              const SizedBox(width: 12),

              // Content
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notification.getMessage(),
                      style: TextStyle(
                        fontWeight: notification.isRead
                            ? FontWeight.normal
                            : FontWeight.bold,
                        fontSize: 14,
                        color: _textPrimary,
                        height: 1.35,
                      ),
                    ),

                    if (notification.text != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        notification.text!,
                        style: const TextStyle(
                            color: _textMuted, fontSize: 13, height: 1.4),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],

                    const SizedBox(height: 5),
                    Row(
                      children: [
                        const Icon(Icons.access_time_rounded,
                            size: 11, color: _textMuted),
                        const SizedBox(width: 4),
                        Text(
                          timeAgo,
                          style:
                              const TextStyle(fontSize: 11, color: _textMuted),
                        ),
                      ],
                    ),

                    // TAKİP İSTEĞİ BUTONLARI
                    if (isFollowRequest) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              onPressed: isProcessing
                                  ? null
                                  : () =>
                                      _handleAcceptFollowRequest(notification),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _teal,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: isProcessing
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                                Colors.white),
                                      ),
                                    )
                                  : const Text(
                                      'Kabul Et',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: isProcessing
                                  ? null
                                  : () =>
                                      _handleRejectFollowRequest(notification),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _textMuted,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                side:
                                    const BorderSide(color: _border, width: 1),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: const Text(
                                'Reddet',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              if (!notification.isRead && !isFollowRequest)
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(top: 5, left: 6),
                  decoration: const BoxDecoration(
                    color: _teal,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationAvatars(NotificationModel notification) {
    if (notification.type == 'like' && notification.likeCount > 1) {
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
                  border: Border.all(color: _cardColor, width: 2),
                ),
                child: CircleAvatar(
                  radius: 16,
                  backgroundImage: notification.sender.pfpImageUrl != null
                      ? NetworkImage(notification.sender.pfpImageUrl!)
                      : null,
                  backgroundColor: _tealPale,
                  child: notification.sender.pfpImageUrl == null
                      ? const Icon(Icons.person, size: 16, color: _teal)
                      : null,
                ),
              ),
            ),
            if (notification.otherLikers.isNotEmpty)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: _cardColor, width: 2),
                  ),
                  child: CircleAvatar(
                    radius: 16,
                    backgroundImage: notification.otherLikers[0].pfpImageUrl !=
                            null
                        ? NetworkImage(notification.otherLikers[0].pfpImageUrl!)
                        : null,
                    backgroundColor: const Color(0xFFFFEBEE),
                    child: notification.otherLikers[0].pfpImageUrl == null
                        ? const Icon(Icons.person,
                            size: 16, color: Color(0xFFE53935))
                        : null,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return GestureDetector(
      onTap: () => _handleAvatarTap(notification),
      child: _buildSingleAvatar(notification),
    );
  }

  Widget _buildSingleAvatar(NotificationModel notification) {
    if (notification.sender.pfpImageUrl != null &&
        notification.sender.pfpImageUrl!.isNotEmpty) {
      return CircleAvatar(
        radius: 24,
        backgroundImage: NetworkImage(notification.sender.pfpImageUrl!),
      );
    }

    final color = _getCategoryColor(_getCategoryName(notification.type));

    return CircleAvatar(
      radius: 24,
      backgroundColor: color.withOpacity(0.12),
      child: Icon(
        _getCategoryIcon(_getCategoryName(notification.type)),
        color: color,
        size: 22,
      ),
    );
  }
}
