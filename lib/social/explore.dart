import 'package:flutter/material.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/activity_card_optimized.dart';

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

  // ============================================================
  // 📥 İLK VERİ YÜKLEME
  // ============================================================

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
        // ✅ DEBUG: Gelen veriyi kontrol et
        debugPrint("📥 EXPLORE DEBUG: Loaded ${data.length} activities");

        if (data.isEmpty) {
          debugPrint("⚠️ EXPLORE DEBUG: Data is EMPTY!");
        } else {
          debugPrint("📊 EXPLORE DEBUG: First 3 activities:");
          for (var i = 0; i < data.length && i < 3; i++) {
            debugPrint("  [$i] ID=${data[i].id}, nickName=${data[i].nickName}");
            debugPrint("  [$i] postImage=${data[i].postImage}");
            debugPrint("  [$i] postImage.isEmpty=${data[i].postImage.isEmpty}");
          }
        }

        setState(() {
          _activities.clear();
          _activities.addAll(data);
          _currentPage = 1;
          _hasMore = data.length >= _pageSize;
          _isLoading = false;
        });

        debugPrint(
            "✅ EXPLORE DEBUG: State updated, _activities.length=${_activities.length}");
      }
    } catch (e) {
      debugPrint("❌ EXPLORE DEBUG: Initial load error: $e");
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // ============================================================
  // 📥 DAHA FAZLA VERİ YÜKLEME (Infinite Scroll)
  // ============================================================

  Future<void> _loadMoreData() async {
    if (_isLoadingMore || !_hasMore || _isLoading) return;

    setState(() => _isLoadingMore = true);

    try {
      final offset = _currentPage * _pageSize;

      debugPrint("📥 Loading more: page $_currentPage, offset $offset");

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

        debugPrint(
            "✅ Loaded ${data.length} more activities. Total: ${_activities.length}");
      }
    } catch (e) {
      debugPrint("❌ Load more error: $e");
      if (mounted) {
        setState(() => _isLoadingMore = false);
      }
    }
  }

  // ============================================================
  // 🎯 SCROLL LİSTENER (Infinite Scroll Trigger)
  // ============================================================

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadMoreData();
    }
  }

  // ============================================================
  // 🔄 PULL TO REFRESH
  // ============================================================

  Future<void> _handleRefresh() async {
    await _loadInitialData();
  }

  // ============================================================
  // 🧭 NAVİGATİON
  // ============================================================

  void _navigateToUserProfile(String nickName) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VisitProfileScreen(nickName: nickName),
      ),
    );
  }

  // ============================================================
  // 🎨 UI BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    debugPrint(
        "🎨 EXPLORE DEBUG: Building UI, _activities.length=${_activities.length}, _isLoading=$_isLoading");

    return Container(
      color: Colors.grey.shade50,
      child: _buildBody(),
    );
  }

  Widget _buildBody() {
    // İlk yükleme
    if (_isLoading && _activities.isEmpty) {
      debugPrint("🔄 EXPLORE DEBUG: Showing loading indicator");
      return const Center(child: CircularProgressIndicator());
    }

    // Hata durumu
    if (!_isLoading && _activities.isEmpty) {
      debugPrint("⚠️ EXPLORE DEBUG: Showing empty state");
      return _buildEmptyState();
    }

    // Liste
    debugPrint(
        "📋 EXPLORE DEBUG: Building ListView with ${_activities.length} items");

    return RefreshIndicator(
      onRefresh: _handleRefresh,
      color: Colors.deepPurple,
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _activities.length + (_hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          // Son öğede loading indicator göster
          if (index == _activities.length) {
            return _buildLoadingIndicator();
          }

          final activity = _activities[index];

          // ✅ DEBUG: Her kart için log
          if (index < 3) {
            debugPrint(
                "🃏 EXPLORE DEBUG: Building card $index, postImage=${activity.postImage}");
          }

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
          Icon(
            Icons.explore_off,
            size: 80,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 16),
          Text(
            'Henüz aktivite yok',
            style: TextStyle(
              fontSize: 18,
              color: Colors.grey.shade600,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'İlk aktiviteyi paylaşan siz olun!',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey.shade500,
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _handleRefresh,
            icon: const Icon(Icons.refresh),
            label: const Text('Yenile'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.deepPurple,
              padding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 12,
              ),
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
      child: const CircularProgressIndicator(
        color: Colors.deepPurple,
      ),
    );
  }
}
