import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/activity_card_optimized.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';

class SliderWidget extends StatefulWidget {
  final bool isOpen;
  final int coordId;
  final String title;
  final String imageUrl;
  final VoidCallback onClose;
  final Future<void> Function()? onShareActivity;

  const SliderWidget({
    Key? key,
    required this.isOpen,
    required this.coordId,
    required this.title,
    required this.imageUrl,
    required this.onClose,
    this.onShareActivity,
  }) : super(key: key);

  @override
  _SliderWidgetState createState() => _SliderWidgetState();
}

class _SliderWidgetState extends State<SliderWidget> {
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
    _scrollController.addListener(_onScroll);

    // ✅ DÜZELTİLDİ: HomeFeedPage gibi ilk açılışta veriyi yükle
    if (widget.isOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadInitialData();
      });
    }
  }

  @override
  void didUpdateWidget(covariant SliderWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Slider kapalıyken açıldığında
    if (widget.isOpen && !oldWidget.isOpen) {
      _loadInitialData();
    }
    // Slider açıkken farklı bir location seçildiğinde
    else if (widget.isOpen && widget.coordId != oldWidget.coordId) {
      _loadInitialData();
    }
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
      debugPrint(
          "🎯 [SLIDER] Loading activities for coord_id=${widget.coordId}");

      final data = await ApiProvider().fetchActivitiesByLocation(
        coordId: widget.coordId,
        limit: _pageSize,
        offset: 0,
      );

      if (mounted) {
        debugPrint("✅ [SLIDER] Loaded ${data.length} activities");

        setState(() {
          _activities.clear();
          _activities.addAll(data);
          _currentPage = 1;
          _hasMore = data.length >= _pageSize;
          _isLoading = false;
        });

        if (_scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      }
    } catch (e) {
      debugPrint("❌ [SLIDER] Initial load error: $e");
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Aktiviteler yüklenemedi: $e")),
        );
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

      debugPrint(
          "📥 [SLIDER] Loading more: page $_currentPage, offset $offset");

      final data = await ApiProvider().fetchActivitiesByLocation(
        coordId: widget.coordId,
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
            "✅ [SLIDER] Loaded ${data.length} more. Total: ${_activities.length}");
      }
    } catch (e) {
      debugPrint("❌ [SLIDER] Load more error: $e");
      if (mounted) {
        setState(() => _isLoadingMore = false);
      }
    }
  }

  // ============================================================
  // 🎯 SCROLL LİSTENER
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
    double screenWidth = MediaQuery.of(context).size.width;
    double screenHeight = MediaQuery.of(context).size.height;
    double sliderWidth = screenWidth * 0.85;

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      top: 0,
      bottom: 0,
      left: widget.isOpen ? screenWidth * 0.15 : screenWidth,
      child: Material(
        elevation: 16,
        shadowColor: Colors.black45,
        child: Container(
          width: sliderWidth,
          decoration: BoxDecoration(
            color: Colors.grey.shade50,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(24),
              bottomLeft: Radius.circular(24),
            ),
          ),
          child: Column(
            children: [
              _buildModernHeader(screenHeight),
              _buildBody(),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // 🎨 MODERN HEADER
  // ============================================================

  Widget _buildModernHeader(double screenHeight) {
    return Container(
      height: screenHeight * 0.35,
      child: Stack(
        children: [
          // Hero Image
          Positioned.fill(
            child: widget.imageUrl.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: widget.imageUrl,
                    fit: BoxFit.cover,
                    placeholder: (_, __) => Container(
                      color: Colors.grey.shade300,
                      child: const Center(child: CircularProgressIndicator()),
                    ),
                    errorWidget: (_, __, ___) => Container(
                      color: Colors.grey.shade400,
                      child: const Icon(Icons.image_not_supported, size: 64),
                    ),
                  )
                : Container(
                    color: Colors.grey.shade300,
                    child: const Icon(Icons.location_on, size: 64),
                  ),
          ),

          // Gradient Overlay
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withOpacity(0.6),
                    Colors.transparent,
                    Colors.black.withOpacity(0.7),
                  ],
                  stops: const [0.0, 0.5, 1.0],
                ),
              ),
            ),
          ),

          // Top Bar (Close Button)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.5),
                        shape: BoxShape.circle,
                      ),
                      child: IconButton(
                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                        onPressed: widget.onClose,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Bottom Title + Stats
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      shadows: [
                        Shadow(
                          offset: Offset(0, 2),
                          blurRadius: 4,
                          color: Colors.black54,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (!_isLoading && _activities.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.9),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.photo_camera,
                              size: 16, color: Colors.deepPurple),
                          const SizedBox(width: 6),
                          Text(
                            "${_activities.length} paylaşım",
                            style: const TextStyle(
                              color: Colors.deepPurple,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  if (widget.onShareActivity != null)
                    ElevatedButton.icon(
                      onPressed: () async {
                        await widget.onShareActivity!();
                      },
                      icon: const Icon(Icons.add_a_photo, size: 18),
                      label: const Text("Paylaşım Yap"),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.deepPurple,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                        elevation: 4,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 📋 BODY
  // ============================================================

  Widget _buildBody() {
    if (_isLoading && _activities.isEmpty) {
      return Expanded(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(color: Colors.deepPurple),
              const SizedBox(height: 16),
              Text(
                "Aktiviteler yükleniyor...",
                style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    if (!_isLoading && _activities.isEmpty) {
      return Expanded(child: _buildEmptyState());
    }

    return Expanded(
      child: RefreshIndicator(
        onRefresh: _handleRefresh,
        color: Colors.deepPurple,
        child: ListView.builder(
          controller: _scrollController,
          padding: const EdgeInsets.symmetric(vertical: 12),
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
              ),
            );
          },
        ),
      ),
    );
  }

  // ============================================================
  // 🎨 EMPTY STATE
  // ============================================================

  Widget _buildEmptyState() {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.explore_off,
                size: 64,
                color: Colors.grey.shade400,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Henüz aktivite yok',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Bu konuma henüz kimse paylaşım yapmamış.\nİlk paylaşan sen ol!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade600,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // 🔄 LOADING INDICATOR
  // ============================================================

  Widget _buildLoadingIndicator() {
    if (!_isLoadingMore) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      alignment: Alignment.center,
      child: const CircularProgressIndicator(color: Colors.deepPurple),
    );
  }
}
