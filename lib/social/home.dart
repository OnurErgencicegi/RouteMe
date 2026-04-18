// lib/social/home_feed_page.dart

import 'package:flutter/material.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/map+directions/map/map.dart';
import 'package:routeappyeni/social/funciton/activity_card_optimized.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';
import 'package:routeappyeni/social/suggested_users_widget.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _bgColor = Color(0xFFF7F5F2);

// ─────────────────────────────────────────────────────────────────────────────

class HomeFeedPage extends StatefulWidget {
  const HomeFeedPage({Key? key}) : super(key: key);

  @override
  State<HomeFeedPage> createState() => _HomeFeedPageState();
}

class _HomeFeedPageState extends State<HomeFeedPage>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _scrollController = ScrollController();

  // Home feed (takip edilenler)
  final List<ActivityModel> _homeActivities = [];
  bool _homeLoading = false;
  bool _homeHasMore = true;
  int _homeOffset = 0;

  // Explore feed (fallback)
  final List<ActivityModel> _exploreActivities = [];
  bool _exploreLoading = false;
  bool _exploreHasMore = true;
  int _explorePage = 0;

  // Genel yüklenme (ilk açılış)
  bool _initialLoading = true;

  static const int _pageSize = 20;

  @override
  bool get wantKeepAlive => true;

  // ── Lifecycle ───────────────────────────────────────────────────────────────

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

  // ── Data Loading ────────────────────────────────────────────────────────────

  Future<void> _loadInitialData() async {
    if (_homeLoading) return;

    setState(() {
      _initialLoading = true;
      _homeLoading = true;
      _homeOffset = 0;
      _homeHasMore = true;
      _homeActivities.clear();
      _exploreActivities.clear();
      _exploreHasMore = true;
      _explorePage = 0;
    });

    try {
      final data = await ApiProvider().fetchHomeFeed(
        limit: _pageSize,
        offset: 0,
      );

      if (mounted) {
        setState(() {
          _homeActivities.addAll(data);
          _homeOffset = _pageSize;
          _homeHasMore = data.length >= _pageSize;
          _homeLoading = false;
          _initialLoading = false;
        });

        // Home feed boşsa hemen explore'u başlat
        if (data.isEmpty) {
          _loadMoreExplore();
        }
      }
    } catch (e) {
      debugPrint("❌ HomeFeed initial load error: $e");
      if (mounted) {
        setState(() {
          _homeLoading = false;
          _initialLoading = false;
        });
        _loadMoreExplore();
      }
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

      if (mounted) {
        setState(() {
          _homeActivities.addAll(data);
          _homeOffset += _pageSize;
          _homeHasMore = data.length >= _pageSize;
          _homeLoading = false;
        });

        // Home feed bittiyse explore'a geç
        if (!_homeHasMore) {
          _loadMoreExplore();
        }
      }
    } catch (e) {
      debugPrint("❌ HomeFeed load more error: $e");
      if (mounted) setState(() => _homeLoading = false);
    }
  }

  Future<void> _loadMoreExplore() async {
    if (_exploreLoading || !_exploreHasMore) return;

    setState(() => _exploreLoading = true);

    try {
      final offset = _explorePage * _pageSize;
      final data = await ApiProvider().fetchExploreFeed(
        limit: _pageSize,
        offset: offset,
      );

      if (mounted) {
        setState(() {
          _exploreActivities.addAll(data);
          _explorePage++;
          _exploreHasMore = data.length >= _pageSize;
          _exploreLoading = false;
        });
      }
    } catch (e) {
      debugPrint("❌ Explore fallback load error: $e");
      if (mounted) setState(() => _exploreLoading = false);
    }
  }

  void _onScroll() {
    final pos = _scrollController.position;
    if (pos.pixels < pos.maxScrollExtent - 200) return;

    if (_homeHasMore) {
      _loadMoreHome();
    } else {
      _loadMoreExplore();
    }
  }

  // ── Navigation ──────────────────────────────────────────────────────────────

  void _navigateToUserProfile(String nickName) {
    if (nickName.isEmpty || nickName == 'Unknown') return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VisitProfileScreen(nickName: nickName),
      ),
    );
  }

  void _navigateToPlace(ActivityModel activity) {
    final coordId = activity.coordId ?? 0;
    if (coordId == 0 || activity.latitude == null || activity.longitude == null)
      return;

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

  // ── Build ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (_initialLoading) {
      return const Center(child: CircularProgressIndicator(color: _teal));
    }

    final isLoadingMore = _homeLoading || _exploreLoading;

    // Sanal index düzeni:
    //  0        → "Tanıyor olabilirsin" + SuggestedUsersWidget
    //  1..n     → home feed aktiviteleri
    //  n+1      → (varsa) "Keşfet" ayracı
    //  n+2..m   → explore feed aktiviteleri
    //  son      → (varsa) loading indicator

    final homeStart = 1;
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
        padding: const EdgeInsets.only(top: 8, bottom: 16),
        itemCount: itemCount,
        itemBuilder: (context, index) {
          // ── 0: Suggested section ───────────────────────────────────────────
          if (index == 0) {
            return _buildSuggestedSection();
          }

          // ── Loading indicator ──────────────────────────────────────────────
          if (isLoadingMore && index == exploreEnd) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator(color: _teal)),
            );
          }

          // ── Explore divider ────────────────────────────────────────────────
          if (hasDivider && index == dividerSlot) {
            return _buildExploreDivider();
          }

          // ── Home feed aktivite kartı ───────────────────────────────────────
          if (index >= homeStart && index < homeEnd) {
            final activity = _homeActivities[index - homeStart];
            return _buildActivityCard(activity);
          }

          // ── Explore feed aktivite kartı ────────────────────────────────────
          if (index >= exploreStart && index < exploreEnd) {
            final activity = _exploreActivities[index - exploreStart];
            return _buildActivityCard(activity);
          }

          return const SizedBox.shrink();
        },
      ),
    );
  }

  // ── Suggested Section ────────────────────────────────────────────────────────

  Widget _buildSuggestedSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
        ),
        const SuggestedUsersWidget(),
        const SizedBox(height: 10),
      ],
    );
  }

  // ── Explore Divider ──────────────────────────────────────────────────────────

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

  // ── Activity Card ────────────────────────────────────────────────────────────

  Widget _buildActivityCard(ActivityModel activity) {
    return ActivityCardOptimized(
      activity: activity,
      onUserTap: () => _navigateToUserProfile(activity.nickName),
      onCommentUserTap: (nickName) => _navigateToUserProfile(nickName),
      onPlaceTap: _navigateToPlace,
    );
  }
}
