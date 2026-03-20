// lib/map+directions/slider.dart
//
// HIZLANDIRMA DEĞİŞİKLİKLERİ:
// 1. postFrameCallback kaldırıldı → _loadImage + _loadInitialData initState'te anında başlar
// 2. Spinner yerine teal shimmer skeleton → boş ekran yok, UX akıcı
// 3. _ImageLoader: widget.imageUrl doluysa CachedNetworkImage anında render eder
// 4. didUpdateWidget: coordId değişince reset + anında yeniden fetch

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/activity_card_optimized.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';
import 'package:routeappyeni/map+directions/map/fetch_coords.dart'
    as fetchcoords;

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
const _wishlistRed = Color(0xFFFF4757);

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
  int _currentPage = 0;
  static const int _pageSize = 20;

  // ── Image ──────────────────────────────────────────────────────────────────
  // null  = henüz fetch yapılmadı / yapılıyor (shimmer göster)
  // ''    = fetch tamamlandı, resim yok (gradient fallback)
  // '...' = URL hazır, CachedNetworkImage render edebilir
  String? _resolvedImageUrl;
  int? _lastImageCoordId;

  // ── Wishlist ───────────────────────────────────────────────────────────────
  bool _isWishlisted = false;
  bool _isWishlistLoading = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    if (widget.isOpen) {
      // [DEĞİŞİKLİK] postFrameCallback yok — anında başlat
      _loadImage();
      _loadInitialData();
      _initWishlistState();
    }
  }

  @override
  void didUpdateWidget(covariant SliderWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final coordChanged = widget.coordId != oldWidget.coordId;
    final justOpened = widget.isOpen && !oldWidget.isOpen;

    if (justOpened || coordChanged) {
      // [DEĞİŞİKLİK] coordId değişince önce shimmer'a döndür, sonra fetch
      if (coordChanged) {
        setState(() {
          _resolvedImageUrl = null;
          _lastImageCoordId = null;
        });
      }
      _loadImage();
      _loadInitialData();
      _initWishlistState();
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

    // Aynı coord için zaten URL var — tekrar fetch yapma
    if (_lastImageCoordId == widget.coordId && _resolvedImageUrl != null) {
      return;
    }

    // [DEĞİŞİKLİK] imageUrl dolu geliyorsa → anında set et, fetch YOK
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

    // shimmer: _resolvedImageUrl = null (zaten null, setState gereksiz)
    _lastImageCoordId = widget.coordId;

    final data = await fetchcoords.fetchCoordImageUrl(
      coordId: widget.coordId,
      getToken: _apiProvider.getToken,
    );

    if (!mounted) return;
    // Aradan coord değiştiyse sonucu atla
    if (_lastImageCoordId != widget.coordId) return;

    setState(() {
      _resolvedImageUrl = data?['imageUrl'] as String? ?? '';
    });
  }

  // ── Activities ─────────────────────────────────────────────────────────────

  Future<void> _loadInitialData() async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _currentPage = 0;
      _hasMore = true;
    });

    try {
      final data = await _apiProvider.fetchActivitiesByLocation(
        coordId: widget.coordId,
        limit: _pageSize,
        offset: 0,
      );
      if (mounted) {
        setState(() {
          _activities
            ..clear()
            ..addAll(data);
          _currentPage = 1;
          _hasMore = data.length >= _pageSize;
          _isLoading = false;
        });
        if (_scrollController.hasClients) _scrollController.jumpTo(0);
      }
    } catch (e) {
      debugPrint('❌ [SLIDER] Initial load error: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMoreData() async {
    if (_isLoadingMore || !_hasMore || _isLoading) return;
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

  // ─── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final sw = MediaQuery.of(context).size.width;
    final sh = MediaQuery.of(context).size.height;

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
                  _buildHeader(sh),
                  _buildBody(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─── Header ──────────────────────────────────────────────────────────────────

  Widget _buildHeader(double sh) {
    return SizedBox(
      height: sh * 0.32,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // [DEĞİŞİKLİK] Shimmer placeholder veya gerçek resim
          _buildHeroImage(),

          // Scrim (resim yüklendikten sonra da göster — gradient sabit)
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

          // Close button
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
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
                  ],
                ),
              ),
            ),
          ),

          // Title + badges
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

  // [DEĞİŞİKLİK] Shimmer → URL gelince CachedNetworkImage ile replace
  Widget _buildHeroImage() {
    // null: URL henüz belli değil → shimmer
    if (_resolvedImageUrl == null) {
      return const _ShimmerBox();
    }

    // Dolu URL: gerçek resim
    if (_resolvedImageUrl!.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: _resolvedImageUrl!,
        fit: BoxFit.cover,
        memCacheHeight: 600,
        // [DEĞİŞİKLİK] placeholder olarak shimmer — siyah flash yok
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

    // Boş URL: teal gradient fallback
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

  // ─── Body ────────────────────────────────────────────────────────────────────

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

    if (!_isLoading && _activities.isEmpty) {
      return Expanded(child: _buildEmptyState());
    }

    return Expanded(
      child: RefreshIndicator(
        onRefresh: _loadInitialData,
        color: _teal,
        child: ListView.builder(
          controller: _scrollController,
          padding: const EdgeInsets.symmetric(vertical: 12),
          itemCount: _activities.length + (_hasMore ? 1 : 0),
          itemBuilder: (_, index) {
            if (index == _activities.length) {
              return _isLoadingMore
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                          child: CircularProgressIndicator(color: _teal)),
                    )
                  : const SizedBox.shrink();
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
            child:
                const Icon(Icons.explore_off_rounded, size: 40, color: _teal),
          ),
          const SizedBox(height: 20),
          const Text(
            'Henüz aktivite yok',
            style: TextStyle(
              fontSize: 18,
              color: _textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Bu konuma henüz kimse\npaylaşım yapmamış.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: _textMuted, height: 1.5),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _loadInitialData,
            icon: const Icon(Icons.refresh_rounded),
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
}

// ─────────────────────────────────────────────────────────────────────────────
// [YENİ] Teal shimmer widget — harici paket gerektirmez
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
        // Shimmer: soldan sağa akan ışık efekti
        final highlight = _anim.value;
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-1.5 + highlight * 3, 0),
              end: Alignment(-0.5 + highlight * 3, 0),
              colors: const [
                Color(0xFFC2EDE7), // _tealMid
                Color(0xFFEAF7F5), // _tealPale (parlak nokta)
                Color(0xFFC2EDE7), // _tealMid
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

// ─── Wishlist Button ──────────────────────────────────────────────────────────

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
