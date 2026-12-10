// lib/social/home_feed_page.dart

import 'package:flutter/material.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/map+directions/map/map.dart';
import 'package:routeappyeni/social/funciton/activity_card_optimized.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';
import 'package:routeappyeni/social/suggested_users_widget.dart';

// ─── Design Tokens ─────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _bgColor = Color(0xFFF4F6F8);
const _scrollTriggerOffset = 300.0;
const _pageSize = 20;
const _maxKeptItems = 100; // AutomaticKeepAlive bellek sınırı

// ───────────────────────────────────────────────────────────────────────────────

class HomeFeedPage extends StatefulWidget {
  const HomeFeedPage({Key? key}) : super(key: key);

  @override
  State<HomeFeedPage> createState() => _HomeFeedPageState();
}

class _HomeFeedPageState extends State<HomeFeedPage>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _scrollController = ScrollController();

  // ── Home feed state ──────────────────────────────────────────────────────────
  final List<ActivityModel> _homeActivities = [];
  bool _homeLoading = false;
  bool _homeHasMore = true;
  int _homeOffset = 0;

  // ── Explore feed state ───────────────────────────────────────────────────────
  final List<ActivityModel> _exploreActivities = [];
  bool _exploreLoading = false;
  bool _exploreHasMore = true;
  int _exploreOffset = 0;

  // ── UI state ─────────────────────────────────────────────────────────────────
  bool _initialLoading = true;
  String? _errorMessage;

  // ── Duplicate guard ──────────────────────────────────────────────────────────
  final Set<dynamic> _seenIds = {};

  @override
  bool get wantKeepAlive => true;

  // ── Lifecycle ────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _loadInitialData();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  // ── Data Loading ─────────────────────────────────────────────────────────────

  Future<void> _loadInitialData() async {
    if (_homeLoading) return;

    setState(() {
      _initialLoading = true;
      _homeLoading = true;
      _errorMessage = null;
      _homeOffset = 0;
      _homeHasMore = true;
      _exploreOffset = 0;
      _exploreHasMore = true;
      _homeActivities.clear();
      _exploreActivities.clear();
      _seenIds.clear();
    });

    try {
      final data = await ApiProvider().fetchHomeFeed(
        limit: _pageSize,
        offset: 0,
      );

      if (!mounted) return;

      final unique = _filterUnique(data);
      setState(() {
        _homeActivities.addAll(unique);
        _homeOffset = data.length; // ✅ gerçek alınan kadar ilerle
        _homeHasMore = data.length >= _pageSize;
        _homeLoading = false;
        _initialLoading = false;
      });

      if (data.isEmpty) await _loadMoreExplore();
    } catch (e) {
      debugPrint("❌ HomeFeed initial load error: $e");
      if (!mounted) return;
      setState(() {
        _homeLoading = false;
        _initialLoading = false;
        _errorMessage = 'Feed yüklenirken bir hata oluştu.';
      });
      // Hata olsa bile explore'u dene
      await _loadMoreExplore();
    }
  }

  Future<void> _loadMoreHome() async {
    if (_homeLoading || !_homeHasMore) return;

    setState(() => _homeLoading = true);

    try {
      final data = await ApiProvider().fetchHomeFeed(
        limit: _pageSize,
        offset: _homeOffset,
      );

      if (!mounted) return;

      final unique = _filterUnique(data);
      setState(() {
        _homeActivities.addAll(unique);
        _homeOffset += data.length; // ✅ gerçek alınan kadar ilerle
        _homeHasMore = data.length >= _pageSize;
        _homeLoading = false;
      });

      if (!_homeHasMore) await _loadMoreExplore();
    } catch (e) {
      debugPrint("❌ HomeFeed load more error: $e");
      if (mounted) setState(() => _homeLoading = false);
    }
  }

  Future<void> _loadMoreExplore() async {
    if (_exploreLoading || !_exploreHasMore) return;

    setState(() => _exploreLoading = true);

    try {
      final data = await ApiProvider().fetchExploreFeed(
        limit: _pageSize,
        offset: _exploreOffset,
      );

      if (!mounted) return;

      final unique = _filterUnique(data);
      setState(() {
        _exploreActivities.addAll(unique);
        _exploreOffset +=
            data.length; // ✅ offset page*pageSize yerine data.length
        _exploreHasMore = data.length >= _pageSize;
        _exploreLoading = false;
      });
    } catch (e) {
      debugPrint("❌ Explore fallback load error: $e");
      if (mounted) setState(() => _exploreLoading = false);
    }
  }

  /// Home ve explore arasında duplicate engelleyen filtre.
  List<ActivityModel> _filterUnique(List<ActivityModel> items) {
    final result = <ActivityModel>[];
    for (final item in items) {
      if (item.postImage.trim().isEmpty)
        continue; // ✅ postImage olmayanları atla
      final id = item.coordId ?? item.hashCode;
      if (_seenIds.add(id)) result.add(item);
    }
    // Bellek sınırı: toplam liste _maxKeptItems'ı geçmesin
    final total =
        _homeActivities.length + _exploreActivities.length + result.length;
    if (total > _maxKeptItems) {
      return result
          .take(_maxKeptItems -
              _homeActivities.length -
              _exploreActivities.length)
          .toList();
    }
    return result;
  }

  void _onScroll() {
    final pos = _scrollController.position;
    if (pos.pixels < pos.maxScrollExtent - _scrollTriggerOffset) return;
    if (_homeLoading || _exploreLoading) return; // ✅ race condition engeli
    _homeHasMore ? _loadMoreHome() : _loadMoreExplore();
  }

  // ── Navigation ────────────────────────────────────────────────────────────────

  void _navigateToUserProfile(String nickName) {
    if (nickName.isEmpty || nickName == 'Unknown') return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VisitProfileScreen(nickName: nickName),
      ),
    );
  }

  void _navigateToPlace(ActivityModel activity) {
    final coordId = activity.coordId ?? 0;
    if (coordId == 0 ||
        activity.latitude == null ||
        activity.longitude == null) {
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MapScreen(
          singleCoordData: {
            'id': coordId,
            'name': activity.placeName,
            'latitude': activity.latitude!,
            'longitude': activity.longitude!,
            'imageUrl': activity.placeImageUrl,
            'type_id': activity.typeId,
          },
        ),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (_initialLoading) {
      return const Center(child: CircularProgressIndicator(color: _teal));
    }

    // Hata var ama explore da boşsa tam hata ekranı göster
    final totalItems = _homeActivities.length + _exploreActivities.length;
    if (totalItems == 0 && _errorMessage != null) {
      return _buildErrorState();
    }

    // Feed tamamen boşsa
    if (totalItems == 0) {
      return _buildEmptyState();
    }

    final isLoadingMore = _homeLoading || _exploreLoading;

    // ── Sanal index düzeni ────────────────────────────────────────────────────
    // 0          → SuggestedUsersWidget
    // 1..n       → home feed
    // n+1        → (opsiyonel) Keşfet divider
    // n+2..m     → explore feed
    // m+1        → (opsiyonel) loading indicator

    const homeStart = 1;
    final homeEnd = homeStart + _homeActivities.length;
    final hasDivider = _exploreActivities.isNotEmpty;
    final dividerSlot = hasDivider ? homeEnd : -1;
    final exploreStart = hasDivider ? homeEnd + 1 : homeEnd;
    final exploreEnd = exploreStart + _exploreActivities.length;
    final itemCount = exploreEnd + (isLoadingMore ? 1 : 0);

    return RefreshIndicator(
      onRefresh: _loadInitialData,
      color: _teal,
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        itemCount: itemCount,
        itemBuilder: (context, index) {
          // 0: Suggested section
          if (index == 0) return _buildSuggestedSection();

          // Loading indicator (son slot)
          if (isLoadingMore && index == exploreEnd) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator(color: _teal)),
            );
          }

          // Explore divider
          if (hasDivider && index == dividerSlot) {
            // Arkadaş paylaşımı yoksa akış doğrudan Keşfet'e düşer; nedeni
            // ayracın hemen üstünde söylenir.
            if (_homeActivities.isEmpty && !_homeLoading) {
              return Column(
                children: [_buildNoFriendsNote(), _buildExploreDivider()],
              );
            }
            return _buildExploreDivider();
          }

          // Home feed kartı
          if (index >= homeStart && index < homeEnd) {
            return _buildActivityCard(_homeActivities[index - homeStart]);
          }

          // Explore feed kartı
          if (index >= exploreStart && index < exploreEnd) {
            return _buildActivityCard(_exploreActivities[index - exploreStart]);
          }

          return const SizedBox.shrink();
        },
      ),
    );
  }

  // ── Sub-widgets ───────────────────────────────────────────────────────────────

  Widget _buildSuggestedSection() {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SuggestedUsersWidget(),
        SizedBox(height: 10),
      ],
    );
  }

  Widget _buildNoFriendsNote() {
    return const Padding(
      padding: EdgeInsets.fromLTRB(24, 18, 24, 14),
      child: Column(
        children: [
          Text('😔', style: TextStyle(fontSize: 64, height: 1.1)),
          SizedBox(height: 8),
          Text(
            'Gördüğünüz gibi arkadaşlar,\nhiçbir arkadaşım yok',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Color(0xFF12201E),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExploreDivider() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(child: Divider(color: Colors.grey.shade300, thickness: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(Icons.explore_rounded,
                    size: 15, color: Colors.grey.shade500),
                const SizedBox(width: 6),
                Text(
                  'Keşfet',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade500,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: Divider(color: Colors.grey.shade300, thickness: 1)),
        ],
      ),
    );
  }

  Widget _buildActivityCard(ActivityModel activity) {
    return ActivityCardOptimized(
      activity: activity,
      onUserTap: () => _navigateToUserProfile(activity.nickName),
      onCommentUserTap: _navigateToUserProfile,
      onPlaceTap: _navigateToPlace,
      onDeleted: () {
        // ← YENİ
        setState(() {
          _homeActivities.remove(activity);
          _exploreActivities.remove(activity);
          _seenIds.remove(activity.coordId ?? activity.hashCode);
        });
      },
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildNoFriendsNote(),
          Text(
            'Birini takip etmeye başla veya\nbir yer keşfet.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade400),
          ),
          const SizedBox(height: 24),
          TextButton.icon(
            onPressed: _loadInitialData,
            icon: const Icon(Icons.refresh_rounded, color: _teal),
            label: const Text('Yenile', style: TextStyle(color: _teal)),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.wifi_off_rounded, size: 52, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            _errorMessage ?? 'Bir hata oluştu',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _loadInitialData,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Tekrar Dene'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _teal,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
