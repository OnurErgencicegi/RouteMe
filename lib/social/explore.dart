// lib/social/explore_optimized.dart

import 'package:flutter/material.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/map+directions/map/map.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/activity_card_optimized.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _bgColor = Color(0xFFF7F5F2);

// ─────────────────────────────────────────────────────────────────────────────

class ExploreOptimized extends StatefulWidget {
  const ExploreOptimized({Key? key}) : super(key: key);

  @override
  State<ExploreOptimized> createState() => _ExploreOptimizedState();
}

class _ExploreOptimizedState extends State<ExploreOptimized> {
  final ScrollController _scrollController = ScrollController();
  final List<ActivityModel> _activities = [];

  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMore = true;

  int _currentPage = 0;
  static const int _pageSize = 20;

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

  Future<void> _loadInitialData() async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
      _currentPage = 0;
      _hasMore = true;
    });

    try {
      final data = await ApiProvider().fetchExploreFeed(
        limit: _pageSize,
        offset: 0,
      );

      if (mounted) {
        setState(() {
          _activities.clear();
          _activities.addAll(data);
          _currentPage = 1;
          _hasMore = data.length >= _pageSize;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("❌ EXPLORE initial load error: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMoreData() async {
    if (_isLoadingMore || !_hasMore || _isLoading) return;

    setState(() => _isLoadingMore = true);

    try {
      final offset = _currentPage * _pageSize;
      final data = await ApiProvider().fetchExploreFeed(
        limit: _pageSize,
        offset: offset,
      );

      if (mounted) {
        setState(() {
          _activities.addAll(data);
          _currentPage++;
          _hasMore = data.length >= _pageSize;
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      debugPrint("❌ EXPLORE load more error: $e");
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadMoreData();
    }
  }

  Future<void> _handleRefresh() async => _loadInitialData();

  void _navigateToUserProfile(String nickName) {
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

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _bgColor,
      child: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading && _activities.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: _teal));
    }

    if (!_isLoading && _activities.isEmpty) {
      return _buildEmptyState();
    }

    return RefreshIndicator(
      onRefresh: _handleRefresh,
      color: _teal,
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _activities.length + (_hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == _activities.length) {
            return _buildLoadingIndicator();
          }

          final activity = _activities[index];

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: ActivityCardOptimized(
              activity: activity,
              onUserTap: () {
                if (activity.nickName.isNotEmpty &&
                    activity.nickName != 'Unknown') {
                  _navigateToUserProfile(activity.nickName);
                }
              },
              onCommentUserTap: (String nickName) {
                if (nickName.isNotEmpty && nickName != 'Unknown') {
                  _navigateToUserProfile(nickName);
                }
              },
              onPlaceTap: _navigateToPlace,
              onDeleted: () {
                // ← YENİ
                setState(() {
                  _activities.remove(activity);
                });
              },
            ),
          );
        },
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
              color: const Color(0xFFEAF7F5),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFC2EDE7), width: 1.5),
            ),
            child: const Icon(Icons.explore_off, size: 40, color: _teal),
          ),
          const SizedBox(height: 20),
          const Text(
            'Henüz aktivite yok',
            style: TextStyle(
              fontSize: 18,
              color: Color(0xFF1C1C1C),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'İlk aktiviteyi paylaşan siz olun!',
            style:
                TextStyle(fontSize: 14, color: Color(0xFF9B9B9B), height: 1.5),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _handleRefresh,
            icon: const Icon(Icons.refresh),
            label: const Text('Yenile'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _teal,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 13),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingIndicator() {
    if (!_isLoadingMore) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      alignment: Alignment.center,
      child: const CircularProgressIndicator(color: _teal),
    );
  }
}
