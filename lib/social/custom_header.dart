import 'package:flutter/material.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/flask_request/notification_model.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';
import 'package:routeappyeni/social/funciton/activity_detail_page.dart';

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
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.blue.shade600,
            Colors.blue.shade800,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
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
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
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
                const SizedBox(height: 12),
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
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(
        Icons.route,
        color: Colors.white,
        size: 24,
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      height: 45,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(25),
      ),
      child: TextField(
        controller: _searchController,
        autofocus: true,
        onChanged: widget.onSearch,
        decoration: InputDecoration(
          hintText: 'Rotalar, kullanıcılar ara...',
          hintStyle: TextStyle(color: Colors.grey.shade400),
          prefixIcon: Icon(Icons.search, color: Colors.grey.shade600),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildCompactSearchBar() {
    return GestureDetector(
      onTap: _toggleSearch,
      child: Container(
        height: 45,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.9),
          borderRadius: BorderRadius.circular(25),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            const SizedBox(width: 16),
            Icon(Icons.search, color: Colors.grey.shade600, size: 20),
            const SizedBox(width: 12),
            Text(
              'Rotalar, kullanıcılar ara...',
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 15,
              ),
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
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            color: Colors.white,
            size: 22,
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationButton() {
    return Stack(
      children: [
        GestureDetector(
          onTap: () {
            debugPrint("🔔 [NOTIFICATION] Button CLICKED!");
            _showNotifications();
          },
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.notifications_outlined,
              color: Colors.white,
              size: 22,
            ),
          ),
        ),
        if (_unreadCount > 0)
          Positioned(
            right: 8,
            top: 8,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.red.shade500,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              constraints: const BoxConstraints(
                minWidth: 18,
                minHeight: 18,
              ),
              child: Text(
                _unreadCount > 99 ? '99+' : _unreadCount.toString(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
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

  // Gruplandırılmış bildirimler
  Map<String, List<NotificationModel>> _groupedNotifications = {};

  // ❌ ARTIK GEREKMEZ: _followRequestStates local state'i kaldırıldı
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
        return Icons.favorite;
      case 'Yorumlar':
        return Icons.comment;
      case 'Yanıtlar':
        return Icons.reply;
      case 'Takip İstekleri':
        return Icons.person_add;
      case 'Kabul Edilen Takipler':
        return Icons.check_circle;
      default:
        return Icons.notifications;
    }
  }

  Color _getCategoryColor(String categoryName) {
    switch (categoryName) {
      case 'Beğeniler':
        return Colors.pink;
      case 'Yorumlar':
        return Colors.blue;
      case 'Yanıtlar':
        return Colors.green;
      case 'Takip İstekleri':
        return Colors.orange;
      case 'Kabul Edilen Takipler':
        return Colors.teal;
      default:
        return Colors.grey;
    }
  }

  Future<void> _markAllAsRead() async {
    if (_unreadCount == 0) return;

    final success = await _apiProvider.markAllNotificationsAsRead();

    if (success && mounted) {
      await _fetchNotifications();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tüm bildirimler okundu işaretlendi')),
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

  // ✅ DÜZELTİLDİ: Kabul edilen bildirimi SİL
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
        // ✅ YENİ: Kabul edilen bildirimi SİL (tekrar görünmemesi için)
        final deleteSuccess =
            await _apiProvider.deleteNotification(notification.id);

        if (deleteSuccess) {
          debugPrint("✅ [NOTIFICATION] Follow request notification deleted");

          // ✅ Listeyi güncelle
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
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        setState(() {
          _processingNotifications.remove(notification.id);
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('İstek kabul edilemedi'),
              backgroundColor: Colors.red,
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
            backgroundColor: Colors.red,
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
            const SnackBar(
              content: Text('İstek reddedildi'),
              backgroundColor: Colors.grey,
            ),
          );
        }
      } else {
        setState(() {
          _processingNotifications.remove(notification.id);
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('İstek reddedilemedi'),
              backgroundColor: Colors.red,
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
            backgroundColor: Colors.red,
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
        color: Color(0xFFF9FAFB),
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(25),
          topRight: Radius.circular(25),
        ),
      ),
      child: Column(
        children: [
          // Handle bar
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Header
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Text(
                      'Bildirimler',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (_unreadCount > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade100,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _unreadCount.toString(),
                          style: TextStyle(
                            color: Colors.blue.shade700,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (_unreadCount > 0)
                  TextButton(
                    onPressed: _markAllAsRead,
                    child: const Text('Tümünü Oku'),
                  ),
              ],
            ),
          ),

          // Bildirim listesi (Gruplandırılmış)
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _notifications.isEmpty
                    ? _buildEmptyState()
                    : RefreshIndicator(
                        onRefresh: _onRefresh,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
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

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: ExpansionTile(
        initiallyExpanded: categoryName == 'Takip İstekleri',
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(
          categoryName,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${notifications.length}',
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.expand_more),
          ],
        ),
        children: notifications.map((notification) {
          return _buildNotificationItem(notification);
        }).toList(),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.notifications_off_outlined,
            size: 64,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 16),
          Text(
            'Henüz bildiriminiz yok',
            style: TextStyle(
              fontSize: 18,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationItem(NotificationModel notification) {
    final timeAgo = timeago.format(
      notification.createdAt,
      locale: 'tr',
    );

    final isProcessing = _processingNotifications.contains(notification.id);
    final isFollowRequest = notification.type == 'follow_request';

    return InkWell(
      onTap: () => _handleNotificationContentTap(notification),
      child: Container(
        decoration: BoxDecoration(
          color: notification.isRead ? Colors.white : Colors.blue.shade50,
          border: Border(
            bottom: BorderSide(color: Colors.grey.shade100),
          ),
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
                        fontSize: 15,
                      ),
                    ),

                    if (notification.text != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        notification.text!,
                        style: TextStyle(
                          color: Colors.grey.shade700,
                          fontSize: 14,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],

                    const SizedBox(height: 4),
                    Text(
                      timeAgo,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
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
                                backgroundColor: Colors.blue,
                                foregroundColor: Colors.white,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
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
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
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
                                foregroundColor: Colors.grey.shade700,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                side: BorderSide(
                                    color: Colors.grey.shade400, width: 1),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: const Text(
                                'Reddet',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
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
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(top: 4, left: 8),
                  decoration: const BoxDecoration(
                    color: Colors.blue,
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
    // Like bildirimleri için birden fazla avatar göster
    if (notification.type == 'like' && notification.likeCount > 1) {
      return SizedBox(
        width: 48,
        height: 48,
        child: Stack(
          children: [
            // Ana avatar
            Positioned(
              left: 0,
              top: 0,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: CircleAvatar(
                  radius: 16,
                  backgroundImage: notification.sender.pfpImageUrl != null
                      ? NetworkImage(notification.sender.pfpImageUrl!)
                      : null,
                  backgroundColor: Colors.blue.shade100,
                  child: notification.sender.pfpImageUrl == null
                      ? const Icon(Icons.person, size: 16)
                      : null,
                ),
              ),
            ),
            // İkinci avatar (varsa)
            if (notification.otherLikers.isNotEmpty)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: CircleAvatar(
                    radius: 16,
                    backgroundImage: notification.otherLikers[0].pfpImageUrl !=
                            null
                        ? NetworkImage(notification.otherLikers[0].pfpImageUrl!)
                        : null,
                    backgroundColor: Colors.pink.shade100,
                    child: notification.otherLikers[0].pfpImageUrl == null
                        ? const Icon(Icons.person, size: 16)
                        : null,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    // Tek avatar (normal)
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

    IconData iconData;
    Color backgroundColor;
    Color iconColor;

    switch (notification.type) {
      case 'like':
        iconData = Icons.favorite;
        backgroundColor = Colors.pink.shade100;
        iconColor = Colors.pink.shade700;
        break;
      case 'comment':
        iconData = Icons.comment;
        backgroundColor = Colors.blue.shade100;
        iconColor = Colors.blue.shade700;
        break;
      case 'reply':
        iconData = Icons.reply;
        backgroundColor = Colors.green.shade100;
        iconColor = Colors.green.shade700;
        break;
      case 'follow_request':
        iconData = Icons.person_add;
        backgroundColor = Colors.orange.shade100;
        iconColor = Colors.orange.shade700;
        break;
      case 'follow_accepted':
        iconData = Icons.check_circle;
        backgroundColor = Colors.teal.shade100;
        iconColor = Colors.teal.shade700;
        break;
      default:
        iconData = Icons.notifications;
        backgroundColor = Colors.grey.shade100;
        iconColor = Colors.grey.shade700;
    }

    return CircleAvatar(
      radius: 24,
      backgroundColor: backgroundColor,
      child: Icon(iconData, color: iconColor, size: 24),
    );
  }
}
