// 📁 lib/map+directions/slider.dart

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/activity_card_optimized.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';
import 'package:routeappyeni/map+directions/map/fetch_coords.dart'
    as fetchcoords;
import 'package:routeappyeni/map+directions/slider_menu.dart';
import 'package:routeappyeni/map+directions/coord_detail_page.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFF3EC9B4);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _tealDark = Color(0xFF1F8B7C);
const _bgColor = Color(0xFFF7F5F2);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);
const _wishlistRed = Color(0xFFFF4757);
const _indigo = Color(0xFF5C6BC0);
const _indigoPale = Color(0xFFE8EAF6);

// ─── Sort Type ────────────────────────────────────────────────────────────────

enum _SortType { newest, oldest, mostLiked }

// ─────────────────────────────────────────────────────────────────────────────

class SliderWidget extends StatefulWidget {
  final bool isOpen;
  final int coordId;
  final String title;
  final String imageUrl;
  final VoidCallback onClose;
  final Future<void> Function()? onShareActivity;
  final bool? initialIsWishlisted;

  const SliderWidget({
    Key? key,
    required this.isOpen,
    required this.coordId,
    required this.title,
    required this.imageUrl,
    required this.onClose,
    this.onShareActivity,
    this.initialIsWishlisted,
  }) : super(key: key);

  @override
  _SliderWidgetState createState() => _SliderWidgetState();
}

class _SliderWidgetState extends State<SliderWidget> {
  final ScrollController _scrollController = ScrollController();
  final ApiProvider _apiProvider = ApiProvider();
  final List<ActivityModel> _activities = [];

  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  bool _hasError = false;
  int _currentPage = 0;
  static const int _pageSize = 20;
  int _loadGeneration = 0;

  // ── Sort ───────────────────────────────────────────────────────────────────
  _SortType _sortType = _SortType.newest;

  // ── Image ──────────────────────────────────────────────────────────────────
  String? _resolvedImageUrl;
  int? _lastImageCoordId;

  // ── Wishlist ───────────────────────────────────────────────────────────────
  bool _isWishlisted = false;
  bool _isWishlistLoading = false;

  // ── Coord Status + Info ────────────────────────────────────────────────────
  CoordStatus? _coordStatus;
  Map<String, dynamic>? _coordInfo;
  bool _loadingCoordInfo = false;

  // ── Computed sorted list ───────────────────────────────────────────────────
  List<ActivityModel> get _sortedActivities {
    final list = List<ActivityModel>.from(_activities);
    switch (_sortType) {
      case _SortType.mostLiked:
        list.sort((a, b) => b.likesCount.compareTo(a.likesCount));
        break;
      case _SortType.oldest:
        list.sort((a, b) {
          final da = DateTime.tryParse(a.createdAt) ?? DateTime(0);
          final db = DateTime.tryParse(b.createdAt) ?? DateTime(0);
          return da.compareTo(db);
        });
        break;
      case _SortType.newest:
        list.sort((a, b) {
          final da = DateTime.tryParse(a.createdAt) ?? DateTime(0);
          final db = DateTime.tryParse(b.createdAt) ?? DateTime(0);
          return db.compareTo(da);
        });
        break;
    }
    return list;
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    if (widget.isOpen) {
      _loadImage();
      _loadInitialData();
      _initWishlistState();
      _loadCoordStatus();
    }
  }

  @override
  void didUpdateWidget(covariant SliderWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final coordChanged = widget.coordId != oldWidget.coordId;
    final justOpened = widget.isOpen && !oldWidget.isOpen;

    if (justOpened || coordChanged) {
      if (coordChanged) {
        setState(() {
          _resolvedImageUrl = null;
          _lastImageCoordId = null;
          _coordStatus = null;
          _coordInfo = null;
          _loadingCoordInfo = false;
          _hasError = false;
          _sortType = _SortType.newest;
          _isLoading = false;
          _activities.clear();
        });
      }
      _loadImage();
      _loadInitialData();
      _initWishlistState();
      _loadCoordStatus();
    } else if (widget.initialIsWishlisted != null &&
        widget.initialIsWishlisted != oldWidget.initialIsWishlisted) {
      setState(() => _isWishlisted = widget.initialIsWishlisted!);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  // ── Coord Status + Info ────────────────────────────────────────────────────

  Future<void> _loadCoordStatus() async {
    if (widget.coordId <= 0) return;
    final data = await _apiProvider.getCoordStatus(widget.coordId);
    if (!mounted || data == null) return;
    final status = CoordStatus.fromJson(data);
    setState(() => _coordStatus = status);
    if (status.hasApprovedInfo) _loadCoordInfo();
  }

  Future<void> _loadCoordInfo() async {
    if (widget.coordId <= 0) return;
    if (mounted) setState(() => _loadingCoordInfo = true);
    try {
      final res = await _apiProvider.getCoordInfo(widget.coordId);
      if (mounted) {
        setState(() => _coordInfo = res?['info'] as Map<String, dynamic>?);
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingCoordInfo = false);
    }
  }

  // ── Wishlist ───────────────────────────────────────────────────────────────

  void _initWishlistState() {
    if (widget.initialIsWishlisted != null) {
      setState(() => _isWishlisted = widget.initialIsWishlisted!);
    } else {
      _checkWishlistStatus();
    }
  }

  Future<void> _checkWishlistStatus() async {
    if (widget.coordId <= 0) return;
    final result = await _apiProvider.checkWishlist(widget.coordId);
    if (mounted) setState(() => _isWishlisted = result);
  }

  Future<void> _toggleWishlist() async {
    if (_isWishlistLoading || widget.coordId <= 0) return;
    setState(() => _isWishlistLoading = true);
    final result = await _apiProvider.toggleWishlist(widget.coordId);
    if (mounted) {
      setState(() {
        if (result != null) _isWishlisted = result;
        _isWishlistLoading = false;
      });
    }
  }

  // ── Image fetch ────────────────────────────────────────────────────────────

  Future<void> _loadImage() async {
    if (!mounted) return;
    if (_lastImageCoordId == widget.coordId && _resolvedImageUrl != null) {
      return;
    }

    if (widget.imageUrl.isNotEmpty) {
      setState(() {
        _resolvedImageUrl = widget.imageUrl;
        _lastImageCoordId = widget.coordId;
      });
      return;
    }

    if (widget.coordId <= 0) {
      setState(() {
        _resolvedImageUrl = '';
        _lastImageCoordId = widget.coordId;
      });
      return;
    }

    _lastImageCoordId = widget.coordId;

    final data = await fetchcoords.fetchCoordImageUrl(
      coordId: widget.coordId,
      getToken: _apiProvider.getToken,
    );

    if (!mounted) return;
    if (_lastImageCoordId != widget.coordId) return;

    setState(() {
      _resolvedImageUrl = data?['imageUrl'] as String? ?? '';
    });
  }

  // ── Activities ─────────────────────────────────────────────────────────────

  Future<void> _loadInitialData() async {
    if (_isLoading) return;
    if (widget.coordId <= 0) return;

    final generation = ++_loadGeneration;

    setState(() {
      _isLoading = true;
      _hasError = false;
      _currentPage = 0;
      _hasMore = true;
    });

    try {
      final data = await _apiProvider.fetchActivitiesByLocation(
        coordId: widget.coordId,
        limit: _pageSize,
        offset: 0,
      );

      if (!mounted || generation != _loadGeneration) return;

      setState(() {
        _activities
          ..clear()
          ..addAll(data);
        _currentPage = 1;
        _hasMore = data.length >= _pageSize;
        _isLoading = false;
        _hasError = false;
      });
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
    } catch (e) {
      debugPrint('❌ [SLIDER] Initial load error: $e');
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _isLoading = false;
        _hasError = true;
      });
    }
  }

  Future<void> _loadMoreData() async {
    if (_isLoadingMore || !_hasMore || _isLoading) return;
    if (widget.coordId <= 0) return;
    if (_sortType == _SortType.mostLiked) return;
    setState(() => _isLoadingMore = true);
    try {
      final data = await _apiProvider.fetchActivitiesByLocation(
        coordId: widget.coordId,
        limit: _pageSize,
        offset: _currentPage * _pageSize,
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
      debugPrint('❌ [SLIDER] Load more error: $e');
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadMoreData();
    }
  }

  void _navigateToUserProfile(String nickName) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => VisitProfileScreen(nickName: nickName)),
    );
  }

  void _openCoordDetail() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CoordDetailPage(
          coordId: widget.coordId,
          coordName: widget.title,
          isBusinessClaimed: _coordStatus?.isBusinessClaimed ?? false,
          hasApprovedInfo: true,
        ),
      ),
    );
  }

  // ─── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final sw = MediaQuery.of(context).size.width;

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeInOutCubic,
      top: 0,
      bottom: 0,
      left: widget.isOpen ? sw * 0.14 : sw,
      child: SizedBox(
        width: sw * 0.86,
        child: Material(
          color: Colors.transparent,
          child: Container(
            decoration: BoxDecoration(
              color: _bgColor,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(28),
                bottomLeft: Radius.circular(28),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.18),
                  blurRadius: 32,
                  offset: const Offset(-6, 0),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(28),
                bottomLeft: Radius.circular(28),
              ),
              child: Column(
                children: [
                  _buildHeader(MediaQuery.of(context).size.height),
                  _buildBody(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─── Header ────────────────────────────────────────────────────────────────

  Widget _buildHeader(double sh) {
    return SizedBox(
      height: sh * 0.32,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _buildHeroImage(),

          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withOpacity(0.55),
                  Colors.transparent,
                  Colors.black.withOpacity(0.65),
                ],
                stops: const [0.0, 0.45, 1.0],
              ),
            ),
          ),

          // ── Top bar ────────────────────────────────────────────────────────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Geri butonu
                    GestureDetector(
                      onTap: widget.onClose,
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.38),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.arrow_back_rounded,
                            color: Colors.white, size: 20),
                      ),
                    ),

                    // Sağ üst: sadece 3 nokta menü
                    _buildTopRightControls(),
                  ],
                ),
              ),
            ),
          ),

          // ── Başlık + rozetler (alt) ────────────────────────────────────────
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.6,
                      height: 1.1,
                      shadows: [
                        Shadow(
                          offset: Offset(0, 2),
                          blurRadius: 6,
                          color: Colors.black54,
                        )
                      ],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (!_isLoading && _activities.isNotEmpty)
                        _HeaderBadge(
                          icon: Icons.photo_camera_rounded,
                          label: '${_activities.length} paylaşım',
                        ),
                      if (!_isLoading &&
                          _activities.isNotEmpty &&
                          widget.onShareActivity != null)
                        const SizedBox(width: 8),
                      if (widget.onShareActivity != null)
                        _ShareButton(
                          onTap: () async => await widget.onShareActivity!(),
                        ),
                      const SizedBox(width: 8),
                      _WishlistButton(
                        isWishlisted: _isWishlisted,
                        isLoading: _isWishlistLoading,
                        onTap: _toggleWishlist,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Sağ üst kontrol: sadece 3 nokta menü ─────────────────────────────────

  Widget _buildTopRightControls() {
    return SliderMenuButton(
      coordId: widget.coordId,
      coordName: widget.title,
    );
  }

  // ── Hero Image ─────────────────────────────────────────────────────────────

  Widget _buildHeroImage() {
    if (_resolvedImageUrl == null) return const _ShimmerBox();
    if (_resolvedImageUrl!.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: _resolvedImageUrl!,
        fit: BoxFit.cover,
        memCacheHeight: 600,
        placeholder: (_, __) => const _ShimmerBox(),
        errorWidget: (_, __, ___) => Container(
          color: _tealPale,
          child: const Icon(Icons.image_not_supported_outlined,
              size: 48, color: _teal),
        ),
        fadeInDuration: const Duration(milliseconds: 250),
        fadeOutDuration: Duration.zero,
      );
    }
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [_teal, _tealLight],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: const Icon(Icons.location_on_rounded,
          size: 56, color: Colors.white54),
    );
  }

  // ─── Body ──────────────────────────────────────────────────────────────────

  Widget _buildBody() {
    if (_isLoading && _activities.isEmpty) {
      return const Expanded(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: _teal),
              SizedBox(height: 16),
              Text(
                'Aktiviteler yükleniyor...',
                style: TextStyle(color: _textMuted, fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    if (_hasError && _activities.isEmpty) {
      return Expanded(child: _buildErrorState());
    }

    if (!_isLoading && _activities.isEmpty) {
      return Expanded(child: _buildEmptyState());
    }

    final sorted = _sortedActivities;
    final showFilter = _activities.length >= 3;
    final hasInfo = _coordStatus?.hasApprovedInfo == true;
    int bannerOffset = hasInfo ? 1 : 0;

    return Expanded(
      child: Column(
        children: [
          if (showFilter) _buildFilterBar(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadInitialData,
              color: _teal,
              child: ListView.builder(
                controller: _scrollController,
                padding: EdgeInsets.only(
                  top: hasInfo ? 0 : 12,
                  bottom: 12,
                ),
                itemCount: sorted.length +
                    bannerOffset +
                    (_hasMore && _sortType == _SortType.newest ? 1 : 0),
                itemBuilder: (_, index) {
                  if (hasInfo && index == 0) {
                    return _CoordInfoListBanner(
                      coordInfo: _coordInfo,
                      isLoading: _loadingCoordInfo,
                      photoCount: (_coordInfo?['photos'] as List?)?.length ?? 0,
                      onTap: _openCoordDetail,
                    );
                  }

                  final actIndex = index - bannerOffset;

                  if (actIndex == sorted.length) {
                    return _isLoadingMore
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(
                                child: CircularProgressIndicator(color: _teal)),
                          )
                        : const SizedBox.shrink();
                  }

                  final activity = sorted[actIndex];
                  return Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: ActivityCardOptimized(
                      activity: activity,
                      onUserTap: () {
                        if (activity.nickName.isNotEmpty &&
                            activity.nickName != 'Unknown') {
                          _navigateToUserProfile(activity.nickName);
                        }
                      },
                      onCommentUserTap: (nickName) {
                        if (nickName.isNotEmpty && nickName != 'Unknown') {
                          _navigateToUserProfile(nickName);
                        }
                      },
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Filter Bar ────────────────────────────────────────────────────────────

  void _applySortType(_SortType type) {
    if (_sortType == type) return;
    setState(() => _sortType = type);
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  Widget _buildFilterBar() {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: _bgColor,
        border: Border(bottom: BorderSide(color: _border, width: 1)),
      ),
      child: Row(
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.sort_rounded, size: 14, color: _textMuted),
                SizedBox(width: 5),
                Text(
                  'Sırala',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  _SortChip(
                    label: 'En Yeni',
                    icon: Icons.arrow_downward_rounded,
                    isActive: _sortType == _SortType.newest,
                    onTap: () => _applySortType(_SortType.newest),
                  ),
                  const SizedBox(width: 6),
                  _SortChip(
                    label: 'Geçmişten Bugüne',
                    icon: Icons.arrow_upward_rounded,
                    isActive: _sortType == _SortType.oldest,
                    onTap: () => _applySortType(_SortType.oldest),
                  ),
                  const SizedBox(width: 6),
                  _SortChip(
                    label: 'En Çok Beğeni',
                    icon: Icons.favorite_rounded,
                    isActive: _sortType == _SortType.mostLiked,
                    onTap: () => _applySortType(_SortType.mostLiked),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(
              '${_activities.length} paylaşım',
              style: const TextStyle(
                fontSize: 11,
                color: _textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Error State ────────────────────────────────────────────────────────────

  Widget _buildErrorState() {
    return RefreshIndicator(
      onRefresh: _loadInitialData,
      color: _teal,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: SizedBox(
          height: 300,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF0F0),
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: const Color(0xFFFFCDD2), width: 1.5),
                    ),
                    child: const Icon(Icons.wifi_off_rounded,
                        color: Color(0xFFE53935), size: 28),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Aktiviteler yüklenemedi',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Bağlantını kontrol et ve\naşağı çekerek yenile.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: _textMuted,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 20),
                  GestureDetector(
                    onTap: _loadInitialData,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 10),
                      decoration: BoxDecoration(
                        color: _teal,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: _teal.withOpacity(0.35),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.refresh_rounded,
                              color: Colors.white, size: 16),
                          SizedBox(width: 6),
                          Text(
                            'Tekrar Dene',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Empty State ────────────────────────────────────────────────────────────

  Widget _buildEmptyState() {
    return _EmptyActivationState(
      coordId: widget.coordId,
      coordTitle: widget.title,
      onShareActivity: widget.onShareActivity,
      coordStatus: _coordStatus ?? const CoordStatus(),
      coordInfo: _coordInfo,
      loadingCoordInfo: _loadingCoordInfo,
      onMenuTap: () {
        showModalBottomSheet(
          context: context,
          backgroundColor: Colors.transparent,
          isScrollControlled: true,
          builder: (_) => SliderMenuSheet(
            coordId: widget.coordId,
            coordName: widget.title,
            status: _coordStatus ?? const CoordStatus(),
          ),
        );
      },
      onDetailTap:
          _coordStatus?.hasApprovedInfo == true ? _openCoordDetail : null,
      onRefresh: _loadInitialData,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _DetailPhotoFallback
// ─────────────────────────────────────────────────────────────────────────────

class _DetailPhotoFallback extends StatelessWidget {
  const _DetailPhotoFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.18),
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Icon(
        Icons.photo_library_rounded,
        color: Colors.white70,
        size: 14,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _InlineMenuButton
// ─────────────────────────────────────────────────────────────────────────────

class _InlineMenuButton extends StatefulWidget {
  final int coordId;
  final String coordName;
  const _InlineMenuButton({required this.coordId, required this.coordName});

  @override
  State<_InlineMenuButton> createState() => _InlineMenuButtonState();
}

class _InlineMenuButtonState extends State<_InlineMenuButton> {
  bool _loading = false;

  Future<void> _onTap() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final data = await ApiProvider().getCoordStatus(widget.coordId);
      if (!mounted) return;
      final status =
          data != null ? CoordStatus.fromJson(data) : const CoordStatus();
      showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (_) => SliderMenuSheet(
          coordId: widget.coordId,
          coordName: widget.coordName,
          status: status,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Menü yüklenemedi, tekrar dene')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _onTap,
      child: SizedBox(
        width: 38,
        height: 38,
        child: Center(
          child: _loading
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2),
                )
              : const Icon(Icons.more_vert_rounded,
                  color: Colors.white, size: 18),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _CoordInfoListBanner
// ─────────────────────────────────────────────────────────────────────────────

class _CoordInfoListBanner extends StatelessWidget {
  final Map<String, dynamic>? coordInfo;
  final bool isLoading;
  final int photoCount;
  final VoidCallback onTap;

  const _CoordInfoListBanner({
    required this.coordInfo,
    required this.isLoading,
    required this.photoCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Container(
        margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        height: 88,
        decoration: BoxDecoration(
          color: _tealPale,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _tealMid),
        ),
        child: const Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(color: _teal, strokeWidth: 2),
          ),
        ),
      );
    }

    final description = coordInfo?['description'] as String? ?? '';
    final photos = List<Map<String, dynamic>>.from(coordInfo?['photos'] ?? []);
    final contributor = coordInfo?['contributor'] as Map<String, dynamic>?;
    final nick = contributor?['nick_name'] as String? ?? '';
    final pfp = contributor?['pfp_image_url'] as String?;
    final firstPhotoUrl =
        photos.isNotEmpty ? photos.first['photo_url'] as String? : null;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [_tealDark, _teal],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: _teal.withOpacity(0.32),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            children: [
              if (firstPhotoUrl != null)
                Positioned.fill(
                  child: Opacity(
                    opacity: 0.18,
                    child: Image.network(firstPhotoUrl, fit: BoxFit.cover),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (firstPhotoUrl != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          firstPhotoUrl,
                          width: 62,
                          height: 62,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => _fallbackIcon(),
                        ),
                      )
                    else
                      _fallbackIcon(),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.22),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.verified_rounded,
                                        size: 10, color: Colors.white),
                                    SizedBox(width: 4),
                                    Text(
                                      'Topluluk Bilgisi',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (photoCount > 0) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.photo_library_rounded,
                                          size: 10, color: Colors.white),
                                      const SizedBox(width: 3),
                                      Text(
                                        '$photoCount fotoğraf',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (description.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white.withOpacity(0.92),
                                height: 1.4,
                              ),
                            ),
                          ],
                          if (nick.isNotEmpty) ...[
                            const SizedBox(height: 7),
                            Row(
                              children: [
                                if (pfp != null)
                                  CircleAvatar(
                                    radius: 8,
                                    backgroundImage: NetworkImage(pfp),
                                  )
                                else
                                  CircleAvatar(
                                    radius: 8,
                                    backgroundColor:
                                        Colors.white.withOpacity(0.3),
                                    child: Text(
                                      nick[0].toUpperCase(),
                                      style: const TextStyle(
                                          fontSize: 8,
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                const SizedBox(width: 5),
                                Text(
                                  '@$nick tarafından yazıldı',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Colors.white.withOpacity(0.75),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.arrow_forward_ios_rounded,
                          color: Colors.white, size: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fallbackIcon() {
    return Container(
      width: 62,
      height: 62,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.2),
        borderRadius: BorderRadius.circular(12),
      ),
      child:
          const Icon(Icons.description_rounded, color: Colors.white, size: 26),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SortChip
// ─────────────────────────────────────────────────────────────────────────────

class _SortChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  const _SortChip({
    required this.label,
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isActive ? _teal : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isActive ? _teal : _border,
            width: 1.2,
          ),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: _teal.withOpacity(0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  )
                ]
              : [],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: isActive ? Colors.white : _textMuted),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: isActive ? Colors.white : _textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Shimmer
// ─────────────────────────────────────────────────────────────────────────────

class _ShimmerBox extends StatefulWidget {
  const _ShimmerBox();

  @override
  State<_ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<_ShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) {
        final h = _anim.value;
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-1.5 + h * 3, 0),
              end: Alignment(-0.5 + h * 3, 0),
              colors: const [
                Color(0xFFC2EDE7),
                Color(0xFFEAF7F5),
                Color(0xFFC2EDE7),
              ],
              stops: const [0.0, 0.5, 1.0],
            ),
          ),
        );
      },
    );
  }
}

// ─── Header Badge ─────────────────────────────────────────────────────────────

class _HeaderBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  const _HeaderBadge({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.90),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: _teal),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: _teal,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Share Button ─────────────────────────────────────────────────────────────

class _ShareButton extends StatelessWidget {
  final VoidCallback onTap;
  const _ShareButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        decoration: BoxDecoration(
          color: _teal,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: _teal.withOpacity(0.40),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_a_photo_rounded, size: 13, color: Colors.white),
            SizedBox(width: 6),
            Text(
              'Paylaşım Yap',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Wishlist Button ───────────────────────────────────────────────────────────

class _WishlistButton extends StatelessWidget {
  final bool isWishlisted;
  final bool isLoading;
  final VoidCallback onTap;

  const _WishlistButton({
    required this.isWishlisted,
    required this.isLoading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        decoration: BoxDecoration(
          color: isWishlisted ? _wishlistRed : Colors.white.withOpacity(0.90),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: (isWishlisted ? _wishlistRed : Colors.black)
                  .withOpacity(0.22),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: isLoading
            ? SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: isWishlisted ? Colors.white : _teal,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isWishlisted
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    size: 13,
                    color: isWishlisted ? Colors.white : _teal,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isWishlisted ? 'Listede' : 'Listeye Ekle',
                    style: TextStyle(
                      color: isWishlisted ? Colors.white : _teal,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// _EmptyActivationState
// ═════════════════════════════════════════════════════════════════════════════

class _EmptyActivationState extends StatefulWidget {
  final int coordId;
  final String coordTitle;
  final Future<void> Function()? onShareActivity;
  final VoidCallback onMenuTap;
  final VoidCallback? onDetailTap;
  final Future<void> Function() onRefresh;
  final CoordStatus coordStatus;
  final Map<String, dynamic>? coordInfo;
  final bool loadingCoordInfo;

  const _EmptyActivationState({
    required this.coordId,
    required this.coordTitle,
    required this.onShareActivity,
    required this.onMenuTap,
    required this.onRefresh,
    required this.coordStatus,
    this.onDetailTap,
    this.coordInfo,
    this.loadingCoordInfo = false,
  });

  @override
  State<_EmptyActivationState> createState() => _EmptyActivationStateState();
}

class _EmptyActivationStateState extends State<_EmptyActivationState>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;
  final PageController _cardPageCtrl = PageController(viewportFraction: 0.88);
  int _cardIndex = 0;

  static const List<_ActionCardData> _cardsNoInfo = [
    _ActionCardData(
      gradient: [Color(0xFF5C6BC0), Color(0xFF3F51B5)],
      icon: Icons.edit_note_rounded,
      badge: '✍️ İlk bilgi',
      title: 'Bu yeri anlat,\nadın kalsın',
      subtitle:
          'Tarihini, özelliğini, ipucunu yaz. Onaylandıktan sonra adın burada kalıcı olarak görünür.',
      cta: 'Bilgi Ekle',
      ctaType: _CtaType.info,
    ),
    _ActionCardData(
      gradient: [Color(0xFF2BAE9A), Color(0xFF1A8A78)],
      icon: Icons.add_a_photo_rounded,
      badge: '📸 İlk fotoğraf',
      title: 'Bu mekânın\nilk karesini çek',
      subtitle:
          'Fotoğrafın burayı ziyaret eden herkese gösterilir. Profilinde "Fotoğraf: @sen" etiketi sonsuza kalır.',
      cta: 'Fotoğraf Ekle',
      ctaType: _CtaType.photo,
    ),
    _ActionCardData(
      gradient: [Color(0xFFE8532A), Color(0xFFC0392B)],
      icon: Icons.explore_rounded,
      badge: '🗺️ İlk aktivite',
      title: 'Buradaysın —\nbunu kanıtla',
      subtitle:
          'Arkadaşların bu mekâna geldiğinde senin paylaşımını görecek. Kalabalık gelmeden önce yerini al.',
      cta: 'Aktivite Paylaş',
      ctaType: _CtaType.activity,
    ),
  ];

  static const List<_ActionCardData> _cardsHasInfo = [
    _ActionCardData(
      gradient: [Color(0xFFE8532A), Color(0xFFC0392B)],
      icon: Icons.explore_rounded,
      badge: '🗺️ İlk aktivite',
      title: 'Buradaysın —\nbunu kanıtla',
      subtitle: 'Arkadaşların bu mekâna geldiğinde senin paylaşımını görecek.',
      cta: 'Aktivite Paylaş',
      ctaType: _CtaType.activity,
    ),
    _ActionCardData(
      gradient: [Color(0xFF2BAE9A), Color(0xFF1A8A78)],
      icon: Icons.add_a_photo_rounded,
      badge: '📸 Fotoğraf ekle',
      title: 'Daha fazla\nfotoğraf ekle',
      subtitle: 'Çektiğin fotoğraf onaylanınca detay sayfasında görünecek.',
      cta: 'Fotoğraf Ekle',
      ctaType: _CtaType.photo,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _cardPageCtrl.dispose();
    super.dispose();
  }

  bool get _hasInfo => widget.coordStatus.hasApprovedInfo;
  List<_ActionCardData> get _activeCards =>
      _hasInfo ? _cardsHasInfo : _cardsNoInfo;

  void _handleCta(_CtaType type) {
    switch (type) {
      case _CtaType.activity:
        widget.onShareActivity?.call();
        break;
      case _CtaType.info:
      case _CtaType.photo:
        widget.onMenuTap();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      color: _teal,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: _hasInfo ? _buildWithInfoLayout() : _buildNoInfoLayout(),
      ),
    );
  }

  Widget _buildWithInfoLayout() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildCoordInfoHero(),
        _buildSectionDivider(),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3CD),
                      borderRadius: BorderRadius.circular(20),
                      border:
                          Border.all(color: const Color(0xFFFFD700), width: 1),
                    ),
                    child: const Text(
                      '📸 Henüz hiç paylaşım yok',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF856404),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'İlk paylaşımı yapan\nburada iz bırakır',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: _textPrimary,
                  height: 1.15,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Bu mekân hakkında bilgi var — şimdi sıra\nfotoğraf ve aktivitelerde.',
                style: TextStyle(fontSize: 13, color: _textMuted, height: 1.55),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _buildCardSectionHeader(),
        const SizedBox(height: 12),
        _buildCardSlider(),
        const SizedBox(height: 24),
        _buildBottomHint(hasInfo: true),
        const SizedBox(height: 32),
      ],
    );
  }

  Widget _buildNoInfoLayout() {
    return Column(
      children: [
        const SizedBox(height: 28),
        _buildVanillaHero(),
        const SizedBox(height: 28),
        _buildCardSectionHeader(),
        const SizedBox(height: 12),
        _buildCardSlider(),
        const SizedBox(height: 24),
        _buildBottomHint(hasInfo: false),
        const SizedBox(height: 32),
      ],
    );
  }

  Widget _buildCoordInfoHero() {
    if (widget.loadingCoordInfo) {
      return Container(
        height: 200,
        color: _tealPale,
        child: const Center(
          child: CircularProgressIndicator(color: _teal, strokeWidth: 2),
        ),
      );
    }

    final info = widget.coordInfo;
    final description = info?['description'] as String? ?? '';
    final photos = List<Map<String, dynamic>>.from(info?['photos'] ?? []);
    final contributor = info?['contributor'] as Map<String, dynamic>?;
    final nick = contributor?['nick_name'] as String? ?? '';
    final pfp = contributor?['pfp_image_url'] as String?;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (photos.isNotEmpty) _buildPhotoStrip(photos),
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    'Hakkında',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: _tealPale,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.verified_rounded, color: _teal, size: 11),
                        SizedBox(width: 4),
                        Text(
                          'Topluluk onaylı',
                          style: TextStyle(
                            fontSize: 10,
                            color: _teal,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  description,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 14, color: _textPrimary, height: 1.65),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  if (nick.isNotEmpty) ...[
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: _tealPale,
                      backgroundImage: pfp != null ? NetworkImage(pfp) : null,
                      child: pfp == null
                          ? Text(
                              nick[0].toUpperCase(),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _teal,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '@$nick',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _teal,
                          ),
                        ),
                        const Text(
                          'Bu bilgiyi yazdı',
                          style: TextStyle(fontSize: 10, color: _textMuted),
                        ),
                      ],
                    ),
                  ],
                  const Spacer(),
                  if (widget.onDetailTap != null)
                    GestureDetector(
                      onTap: widget.onDetailTap,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [_teal, _tealDark],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: _teal.withOpacity(0.35),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Tümünü Gör',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            SizedBox(width: 5),
                            Icon(Icons.arrow_forward_rounded,
                                size: 13, color: Colors.white),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPhotoStrip(List<Map<String, dynamic>> photos) {
    return SizedBox(
      height: 170,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        itemCount: photos.length,
        itemBuilder: (_, i) {
          final url = photos[i]['photo_url'] as String? ?? '';
          return GestureDetector(
            onTap: widget.onDetailTap,
            child: Container(
              width: 140,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.network(
                      url,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: _tealPale,
                        child: const Icon(Icons.broken_image_rounded,
                            color: _teal, size: 24),
                      ),
                    ),
                    if (i == photos.length - 1 && photos.length > 1)
                      Positioned(
                        bottom: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.6),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${photos.length} fotoğraf',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSectionDivider() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Row(
        children: [
          Expanded(child: Container(height: 1, color: _border)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _bgColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _border),
              ),
              child: const Text(
                'Paylaşımlar',
                style: TextStyle(
                    fontSize: 11,
                    color: _textMuted,
                    fontWeight: FontWeight.w600),
              ),
            ),
          ),
          Expanded(child: Container(height: 1, color: _border)),
        ],
      ),
    );
  }

  Widget _buildVanillaHero() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          ScaleTransition(
            scale: _pulseAnim,
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [_tealLight, _teal],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _teal.withOpacity(0.35),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: const Icon(Icons.location_on_rounded,
                  color: Colors.white, size: 34),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF3CD),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFFFD700), width: 1),
            ),
            child: const Text(
              '🏆 Henüz kimse sahiplenmedi',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Color(0xFF856404),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Bu mekân seni bekliyor',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: _textPrimary,
              height: 1.1,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Bilgi yazan, fotoğraf çeken ya da\naktivite paylaşan adını burada bırakır.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: _textMuted, height: 1.55),
          ),
        ],
      ),
    );
  }

  Widget _buildCardSectionHeader() {
    final cards = _activeCards;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Text(
            _hasInfo ? 'İlk sen paylaş' : 'Ne yapabilirsin?',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: _textPrimary,
              letterSpacing: 0.2,
            ),
          ),
          const Spacer(),
          Row(
            children: List.generate(
              cards.length,
              (i) => AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: i == _cardIndex ? 16 : 5,
                height: 5,
                margin: const EdgeInsets.only(left: 4),
                decoration: BoxDecoration(
                  color: i == _cardIndex ? _teal : _border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardSlider() {
    final cards = _activeCards;
    return SizedBox(
      height: 230,
      child: PageView.builder(
        controller: _cardPageCtrl,
        itemCount: cards.length,
        onPageChanged: (i) => setState(() => _cardIndex = i),
        itemBuilder: (_, i) => _ActionCard(
          data: cards[i],
          isActive: i == _cardIndex,
          onTap: () => _handleCta(cards[i].ctaType),
        ),
      ),
    );
  }

  Widget _buildBottomHint({required bool hasInfo}) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: _tealPale,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _tealMid),
      ),
      child: Row(
        children: [
          Text(hasInfo ? '💬' : '💡', style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              hasInfo
                  ? 'Bu mekânda bilgi zaten var — ilk aktiviteyi paylaşarak izini bırak.'
                  : 'Eklediğin içerikler onaylandıktan sonra adın bu mekânda kalıcı olarak görünür.',
              style: const TextStyle(
                fontSize: 12,
                color: _teal,
                fontWeight: FontWeight.w600,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// _ActionCardData  &  _CtaType
// ═════════════════════════════════════════════════════════════════════════════

enum _CtaType { photo, info, activity }

class _ActionCardData {
  final List<Color> gradient;
  final IconData icon;
  final String badge;
  final String title;
  final String subtitle;
  final String cta;
  final _CtaType ctaType;

  const _ActionCardData({
    required this.gradient,
    required this.icon,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.cta,
    required this.ctaType,
  });
}

// ═════════════════════════════════════════════════════════════════════════════
// _ActionCard
// ═════════════════════════════════════════════════════════════════════════════

class _ActionCard extends StatefulWidget {
  final _ActionCardData data;
  final bool isActive;
  final VoidCallback onTap;

  const _ActionCard({
    required this.data,
    required this.isActive,
    required this.onTap,
  });

  @override
  State<_ActionCard> createState() => _ActionCardState();
}

class _ActionCardState extends State<_ActionCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scaleCtrl;
  late final Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _scaleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      value: widget.isActive ? 1.0 : 0.93,
    );
    _scaleAnim = CurvedAnimation(parent: _scaleCtrl, curve: Curves.easeOut);
  }

  @override
  void didUpdateWidget(covariant _ActionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive != oldWidget.isActive) {
      widget.isActive ? _scaleCtrl.forward() : _scaleCtrl.reverse();
    }
  }

  @override
  void dispose() {
    _scaleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scaleAnim,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: widget.data.gradient,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
            boxShadow: widget.isActive
                ? [
                    BoxShadow(
                      color: widget.data.gradient.first.withOpacity(0.45),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : [],
          ),
          child: Stack(
            children: [
              Positioned(
                right: -20,
                top: -20,
                child: Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.07),
                  ),
                ),
              ),
              Positioned(
                right: 20,
                bottom: -30,
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.05),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.18),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Icon(widget.data.icon,
                              color: Colors.white, size: 22),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            widget.data.badge,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      widget.data.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.15,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.data.subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.white.withOpacity(0.82),
                        height: 1.5,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 9),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.data.cta,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: widget.data.gradient.first,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 13,
                            color: widget.data.gradient.first,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
