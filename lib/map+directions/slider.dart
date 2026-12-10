// 📁 lib/map+directions/slider.dart

import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:routeappyeni/map+directions/map/current_location_layer.dart';
import 'package:routeappyeni/map+directions/wiki_info_card.dart';
import 'package:routeappyeni/widgets/heart_rise.dart';
import 'package:routeappyeni/auth/guest.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/activity_card_optimized.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';
import 'package:routeappyeni/map+directions/map/fetch_coords.dart'
    as fetchcoords;
import 'package:routeappyeni/map+directions/slider_menu.dart';
import 'package:routeappyeni/map+directions/coord_detail_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFF3EC9B4);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _tealDark = Color(0xFF1F8B7C);
const _bgColor = Color(0xFFF4F6F8);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);
const _wishlistRed = Color(0xFFFF4757);
const _indigo = Color(0xFF5C6BC0);
const _indigoPale = Color(0xFFE8EAF6);

// ─────────────────────────────────────────────────────────────────────────────

class SliderWidget extends StatefulWidget {
  final bool isOpen;
  final int coordId;
  final String title;
  final String imageUrl;
  final VoidCallback onClose;
  final Future<void> Function()? onShareActivity;
  final bool? initialIsWishlisted;

  /// Koordinatı oluşturan kullanıcının ID'si.
  /// map.dart'tan _selectedLocation['created_by'] olarak geçilir.
  /// null ise sil butonu gösterilmez.
  final String? createdBy;

  /// Koordinatın ait olduğu şehir ID'si — sil sonrası cache temizliği için.
  final int cityId;

  /// Kullanıcı şu an bu mekânın menzilinde mi? Harita kendi menzil
  /// dinleyicisinden cevaplar; verilmezse "uzakta" sayılır.
  final bool Function()? isInRange;

  /// Mekânın konumu — "2,0 km uzakta" etiketi için.
  final double? latitude;
  final double? longitude;

  /// Bir listenin içinden açıldıysa: "2 / 10" göstergesi ve komşu yerler.
  final String? pageLabel;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  /// Sıradaki yer ({'name', 'imageUrl'}); null ise alttaki kart çıkmaz.
  final Map<String, dynamic>? nextPlace;

  const SliderWidget({
    Key? key,
    required this.isOpen,
    required this.coordId,
    required this.title,
    required this.imageUrl,
    required this.onClose,
    this.onShareActivity,
    this.initialIsWishlisted,
    this.createdBy,
    this.cityId = 34,
    this.isInRange,
    this.latitude,
    this.longitude,
    this.pageLabel,
    this.onPrev,
    this.onNext,
    this.nextPlace,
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

  // ── Mekânda mı? ────────────────────────────────────────────────────────────
  Timer? _presenceTimer;
  bool _inRange = false;
  double? _distanceM;

  // Kaydırınca kapağın yerine geçen ince başlığın görünürlüğü (0–1).
  final ValueNotifier<double> _barOpacity = ValueNotifier(0);
  final GlobalKey _wikiKey = GlobalKey();
  final GlobalKey _wishKey = GlobalKey();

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

  // ── Ownership ──────────────────────────────────────────────────────────────
  bool get _isOwner {
    if (widget.createdBy == null || widget.createdBy!.isEmpty) return false;
    final currentUid = Supabase.instance.client.auth.currentUser?.id ?? '';
    return currentUid == widget.createdBy;
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _readPresence();
    _presenceTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) return;
      final wasIn = _inRange;
      final wasD = _distanceM;
      _readPresence();
      final moved = (wasD == null) != (_distanceM == null) ||
          (wasD != null && (wasD - _distanceM!).abs() > 15);
      if (wasIn != _inRange || moved) setState(() {});
    });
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
      _readPresence();
      _barOpacity.value = 0;
      if (coordChanged) {
        setState(() {
          _resolvedImageUrl = null;
          _lastImageCoordId = null;
          _coordStatus = null;
          _coordInfo = null;
          _loadingCoordInfo = false;
          _hasError = false;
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
    _presenceTimer?.cancel();
    _barOpacity.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _readPresence() {
    _inRange = widget.isInRange?.call() ?? false;
    final pos = CurrentLocationLayer.lastPosition;
    final lat = widget.latitude, lng = widget.longitude;
    _distanceM = (pos != null && lat != null && lng != null)
        ? Geolocator.distanceBetween(pos.latitude, pos.longitude, lat, lng)
        : null;
  }

  String? get _presenceLabel {
    if (_inRange) return 'BURADASIN';
    final d = _distanceM;
    if (d == null) return null;
    if (d < 1000) return '${(d / 10).round() * 10} M UZAKTA';
    final km = d / 1000;
    final text = km < 100
        ? km.toStringAsFixed(1).replaceAll('.', ',')
        : km.round().toString();
    return '$text KM UZAKTA';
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
    if (!requireAccount(context)) return;
    if (_isWishlistLoading || widget.coordId <= 0) return;
    final before = _isWishlisted;
    if (!before) {
      final box = _wishKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        showHeartRise(context,
            from: box.localToGlobal(Offset.zero) & box.size);
      }
    }
    // Tuş hemen değişir; sunucu aksini söylerse geri alınır.
    setState(() {
      _isWishlisted = !before;
      _isWishlistLoading = true;
    });
    final result = await _apiProvider.toggleWishlist(widget.coordId);
    if (mounted) {
      setState(() {
        _isWishlisted = result ?? before;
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

      // En beğenilen en üstte. Sıralama yalnızca yüklenen ilk sayfa içindedir;
      // sonraki sayfalar sunucunun verdiği sırayla alta eklenir.
      final sorted = List<ActivityModel>.from(data)
        ..sort((a, b) => b.likesCount.compareTo(a.likesCount));

      setState(() {
        _activities
          ..clear()
          ..addAll(sorted);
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
    final sh = MediaQuery.sizeOf(context).height;
    final px = _scrollController.position.pixels;
    _barOpacity.value = ((px - (sh * _heroFraction - 96)) / 48).clamp(0.0, 1.0);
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

  static const double _heroFraction = 0.34;
  static const double _ctaHeight = 54;

  @override
  Widget build(BuildContext context) {
    final sw = MediaQuery.of(context).size.width;
    final sh = MediaQuery.of(context).size.height;
    final wiki = WikiInfoCard(
        key: _wikiKey, coordId: widget.coordId, headerImageUrl: widget.imageUrl);

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeInOutCubic,
      top: 0,
      bottom: 0,
      left: widget.isOpen ? 0 : sw,
      child: SizedBox(
        width: sw,
        child: Material(
          color: Colors.transparent,
          child: Container(
            // Panel ekranı kaplar: kenarda yuvarlak köşe ya da gölge yok.
            color: _bgColor,
            child: ClipRect(
              // Paylaşım varsa her şey birlikte kayar ve kapak ince bir
              // başlığa döner; yoksa (yükleniyor / hata / boş) kapak sabittir.
              child: Stack(
                children: [
                  Positioned.fill(
                    child: _activities.isEmpty
                        ? Column(
                            children: [
                              _buildHeader(sh),
                              wiki,
                              _buildBody(),
                            ],
                          )
                        : _buildScrollingBody(sh, wiki),
                  ),
                  if (widget.nextPlace != null)
                    Positioned(
                      left: 14,
                      right: 14,
                      bottom: 12 + MediaQuery.paddingOf(context).bottom,
                      child: _NextPlaceCard(
                        place: widget.nextPlace!,
                        onTap: widget.onNext,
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

  Widget _buildScrollingBody(double sh, Widget wiki) {
    final hasInfo = _coordStatus?.hasApprovedInfo == true;
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _loadInitialData,
          color: _teal,
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: _buildHeader(sh)),
              SliverToBoxAdapter(child: wiki),
              if (hasInfo)
                SliverToBoxAdapter(
                  child: _CoordInfoListBanner(
                    coordInfo: _coordInfo,
                    isLoading: _loadingCoordInfo,
                    photoCount: (_coordInfo?['photos'] as List?)?.length ?? 0,
                    onTap: _openCoordDetail,
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, index) {
                      final activity = _activities[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: ActivityCardOptimized(
                          key: ValueKey(activity.id),
                          immersive: true,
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
                          onDeleted: () {
                            setState(() => _activities.remove(activity));
                          },
                        ),
                      );
                    },
                    childCount: _activities.length,
                  ),
                ),
              ),
              if (_isLoadingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child:
                        Center(child: CircularProgressIndicator(color: _teal)),
                  ),
                ),
              SliverToBoxAdapter(
                child:
                    SizedBox(
                        height: 12 +
                            MediaQuery.paddingOf(context).bottom +
                            (widget.nextPlace != null ? 84 : 0)),
              ),
            ],
          ),
        ),
        _buildCompactBar(),
      ],
    );
  }

  // Kaydırınca kapağın yerini alan ince başlık.
  Widget _buildCompactBar() {
    final top = MediaQuery.paddingOf(context).top;
    return ValueListenableBuilder<double>(
      valueListenable: _barOpacity,
      builder: (_, o, child) => IgnorePointer(
        ignoring: o < 0.6,
        child: Opacity(opacity: o, child: child),
      ),
      child: Container(
        padding: EdgeInsets.fromLTRB(12, top + 8, 16, 10),
        decoration: BoxDecoration(
          color: _bgColor,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            GestureDetector(
              onTap: widget.onClose,
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.10),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(Icons.arrow_back_rounded,
                    color: _textPrimary, size: 20),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              _countLabel,
              style: const TextStyle(color: _textMuted, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }

  String get _countLabel =>
      '${_activities.length}${_hasMore ? '+' : ''} paylaşım';

  // ─── Header ────────────────────────────────────────────────────────────────

  Widget _buildHeader(double sh) {
    final heroH = sh * _heroFraction;
    final label = _presenceLabel;
    const overlap = _ctaHeight / 2;
    return SizedBox(
      height: heroH + overlap,
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: heroH,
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
                        Colors.black.withOpacity(0.50),
                        Colors.transparent,
                        const Color(0xFF061C19).withOpacity(0.86),
                      ],
                      stops: const [0.0, 0.38, 1.0],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Tuşların alt yarısının oturduğu gövde şeridi (düz kenar).
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: _ctaHeight / 2,
            child: const ColoredBox(color: _bgColor),
          ),

          // ── Top bar ────────────────────────────────────────────────────────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    GestureDetector(
                      onTap: widget.onClose,
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.20),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: Colors.white.withOpacity(0.35)),
                        ),
                        child: const Icon(Icons.arrow_back_rounded,
                            color: Colors.white, size: 20),
                      ),
                    ),
                    if (widget.pageLabel != null)
                      _PagerChip(
                        label: widget.pageLabel!,
                        onPrev: widget.onPrev,
                        onNext: widget.onNext,
                      ),
                    _buildTopRightControls(),
                  ],
                ),
              ),
            ),
          ),

          // ── Etiket + isim + sayı ───────────────────────────────────────────
          Positioned(
            left: 20,
            right: 20,
            bottom: _ctaHeight + 14,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (label != null) ...[
                  _PresenceChip(label: label, here: _inRange),
                  const SizedBox(height: 8),
                ],
                Text(
                  widget.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.0,
                    height: 1.05,
                    shadows: [
                      Shadow(
                        offset: Offset(0, 2),
                        blurRadius: 8,
                        color: Colors.black45,
                      )
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (!_isLoading && _activities.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    _countLabel,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.80),
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),

          // ── Tuşlar ─────────────────────────────────────────────────────────
          Positioned(
            left: 16,
            right: 16,
            bottom: 0,
            height: _ctaHeight,
            child: _buildCta(),
          ),
        ],
      ),
    );
  }

  // Mekândaysan büyük tuş "Fotoğraf paylaş", yanında küçük kalp.
  // Uzaktaysan tersi: büyük tuş "Keşke orada olsam", yanında sönük kamera.
  Widget _buildCta() {
    final canShare = widget.onShareActivity != null;
    final wished = _isWishlisted;

    if (canShare && _inRange) {
      return Row(
        children: [
          Expanded(
            child: _BigButton(
              icon: Icons.photo_camera_outlined,
              label: 'Fotoğraf paylaş',
              gradient: const [
                Color(0xFF34D1B6),
                Color(0xFF1E9C8A),
                Color(0xFF157567),
              ],
              foreground: Colors.white,
              glow: const Color(0xFF1E9C8A),
              onTap: () => widget.onShareActivity!(),
            ),
          ),
          const SizedBox(width: 10),
          _SquareButton(
            key: _wishKey,
            icon: wished
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            color: _wishlistRed,
            onTap: _isWishlistLoading ? null : _toggleWishlist,
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: _BigButton(
            key: _wishKey,
            icon: wished
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            label: 'Keşke orada olsam',
            gradient: wished
                ? const [
                    Color(0xFFFF7A8F),
                    Color(0xFFFF4D6A),
                    Color(0xFFE8315A),
                  ]
                : const [Colors.white, Colors.white, Colors.white],
            foreground: wished ? Colors.white : _textPrimary,
            iconColor: wished ? Colors.white : _wishlistRed,
            glow: wished ? const Color(0xFFFF4D6A) : Colors.black,
            glowOpacity: wished ? 0.45 : 0.14,
            onTap: _isWishlistLoading ? null : _toggleWishlist,
          ),
        ),
        // Küçük kamera uzaktayken hep durur ve neden basılamadığını söyler.
        // Mekândayken buradan paylaşılamıyorsa (rota modu) hiç gösterilmez.
        if (!_inRange) ...[
          const SizedBox(width: 10),
          _SquareButton(
            icon: Icons.photo_camera_outlined,
            color: const Color(0xFFA9B3AF),
            onTap: () {
              ScaffoldMessenger.maybeOf(context)
                ?..hideCurrentSnackBar()
                ..showSnackBar(const SnackBar(
                  behavior: SnackBarBehavior.floating,
                  duration: Duration(seconds: 2),
                  content: Text('Fotoğraf paylaşmak için mekânda olmalısın'),
                ));
            },
          ),
        ],
      ],
    );
  }

  // ── Sağ üst kontrol: 3 nokta menü — isOwner ve cityId geçilir ─────────────

  Widget _buildTopRightControls() {
    return SliderMenuButton(
      coordId: widget.coordId,
      coordName: widget.title,
      isOwner: _isOwner,
      cityId: widget.cityId,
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

    // Paylaşım varsa liste _buildScrollingBody içinde çizilir.
    return const SizedBox.shrink();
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
      bottomInset: widget.nextPlace != null ? 96 : 0,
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
          useRootNavigator: true, // ← ekle

          builder: (_) => SliderMenuSheet(
            coordId: widget.coordId,
            coordName: widget.title,
            status: _coordStatus ?? const CoordStatus(),
            isOwner: _isOwner,
            cityId: widget.cityId,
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
// _InlineMenuButton
// ─────────────────────────────────────────────────────────────────────────────

// ─── Yerler arası geçiş ───────────────────────────────────────────────────────

/// Fotoğrafın üstündeki "‹ 2 / 10 ›" göstergesi; oklar dokunulabilir.
class _PagerChip extends StatelessWidget {
  final String label;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  const _PagerChip({required this.label, this.onPrev, this.onNext});

  Widget _arrow(IconData icon, VoidCallback? onTap) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 9),
          child: Icon(icon,
              size: 20,
              color: Colors.white.withOpacity(onTap == null ? 0.30 : 0.95)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.38),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _arrow(Icons.chevron_left_rounded, onPrev),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.3,
            ),
          ),
          _arrow(Icons.chevron_right_rounded, onNext),
        ],
      ),
    );
  }
}

/// Sayfanın altında duran "Sıradaki yer" kartı. Ok hafifçe sağa-sola oynar:
/// sayfanın yana kaydırılabildiğini sezdirir.
class _NextPlaceCard extends StatefulWidget {
  final Map<String, dynamic> place;
  final VoidCallback? onTap;

  const _NextPlaceCard({required this.place, this.onTap});

  @override
  State<_NextPlaceCard> createState() => _NextPlaceCardState();
}

class _NextPlaceCardState extends State<_NextPlaceCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = (widget.place['name'] ?? '').toString();
    final image = (widget.place['imageUrl'] ?? '').toString();
    return Material(
      color: Colors.white,
      elevation: 10,
      shadowColor: Colors.black.withOpacity(0.35),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(9, 9, 12, 9),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: image.isEmpty
                      ? const ColoredBox(
                          color: Color(0xFFEAF7F5),
                          child: Icon(Icons.place_rounded, color: _teal),
                        )
                      : CachedNetworkImage(
                          imageUrl: image,
                          fit: BoxFit.cover,
                          memCacheWidth: 200,
                          placeholder: (_, __) =>
                              const ColoredBox(color: Color(0xFFEAF7F5)),
                          errorWidget: (_, __, ___) => const ColoredBox(
                            color: Color(0xFFEAF7F5),
                            child: Icon(Icons.place_rounded, color: _teal),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'SIRADAKİ YER · KAYDIR',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                        color: Color(0xFF8A9693),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 38,
                height: 38,
                decoration: const BoxDecoration(
                  color: Color(0xFFEAF7F5),
                  shape: BoxShape.circle,
                ),
                child: AnimatedBuilder(
                  animation: _ctrl,
                  builder: (_, child) => Transform.translate(
                    offset: Offset(
                        -3 + 6 * Curves.easeInOut.transform(_ctrl.value), 0),
                    child: child,
                  ),
                  child: const Icon(Icons.arrow_forward_rounded,
                      color: Color(0xFF1E8E7D), size: 20),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineMenuButton extends StatefulWidget {
  final int coordId;
  final String coordName;
  final bool isOwner;
  final int cityId;

  const _InlineMenuButton({
    required this.coordId,
    required this.coordName,
    this.isOwner = false,
    this.cityId = 34,
  });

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
        useRootNavigator: true, // ← ekle

        builder: (_) => SliderMenuSheet(
          coordId: widget.coordId,
          coordName: widget.coordName,
          status: status,
          isOwner: widget.isOwner,
          cityId: widget.cityId,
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
                            GestureDetector(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      VisitProfileScreen(nickName: nick),
                                ),
                              ),
                              child: Row(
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

// ─── Mekânda mısın etiketi ────────────────────────────────────────────────────

class _PresenceChip extends StatelessWidget {
  final String label;
  final bool here;
  const _PresenceChip({required this.label, required this.here});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: here
            ? const Color(0xFF0B3530).withOpacity(0.85)
            : const Color(0xFF061C19).withOpacity(0.55),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: here
              ? const Color(0xFF3EE0C5).withOpacity(0.55)
              : Colors.white.withOpacity(0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: here ? const Color(0xFF3EE0C5) : Colors.white70,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: TextStyle(
              color: here ? const Color(0xFF9FF0E2) : Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Kapağın altındaki tuşlar ─────────────────────────────────────────────────

class _Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  const _Pressable({required this.child, required this.onTap});

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.95 : 1.0,
        duration: Duration(milliseconds: _down ? 70 : 260),
        curve: _down ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final List<Color> gradient;
  final Color foreground;
  final Color? iconColor;
  final Color glow;
  final double glowOpacity;
  final VoidCallback? onTap;

  const _BigButton({
    super.key,
    required this.icon,
    required this.label,
    required this.gradient,
    required this.foreground,
    required this.glow,
    this.iconColor,
    this.glowOpacity = 0.45,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradient,
            stops: const [0.0, 0.6, 1.0],
          ),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: glow.withOpacity(glowOpacity),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: iconColor ?? foreground),
              const SizedBox(width: 10),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  color: foreground,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SquareButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  const _SquareButton({
    super.key,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _Pressable(
      onTap: onTap,
      child: Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.14),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Icon(icon, size: 23, color: color),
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

  /// Altta yüzen "Sıradaki yer" kartının kapladığı pay.
  final double bottomInset;

  const _EmptyActivationState({
    this.bottomInset = 0,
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
      gradient: [Color(0xFF2BAE9A), Color(0xFF1A8A78)],
      icon: Icons.add_a_photo_rounded,
      badge: '📸 İlk fotoğraf',
      title: 'Bu mekânın\nilk karesini çek',
      subtitle:
          'Fotoğrafın burayı ziyaret eden herkese gösterilir. Profilinde "Fotoğraf: @sen" etiketi sonsuza kalır.',
      cta: 'Fotoğraf Ekle',
      ctaType: _CtaType.photo,
    ),
  ];

  static const List<_ActionCardData> _cardsHasInfo = [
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
        padding: EdgeInsets.only(bottom: widget.bottomInset),
        child: _hasInfo ? _buildWithInfoLayout() : _buildNoInfoLayout(),
      ),
    );
  }

  Widget _buildWithInfoLayout() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _CoordInfoListBanner(
          coordInfo: widget.coordInfo,
          isLoading: widget.loadingCoordInfo,
          photoCount: (widget.coordInfo?['photos'] as List?)?.length ?? 0,
          onTap: widget.onDetailTap ?? () {},
        ),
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
    // Büyük yazı tipi ayarında içerik 230 px'e sığmıyordu.
    final double height =
        MediaQuery.textScalerOf(context).scale(230).clamp(230.0, 320.0);
    return SizedBox(
      height: height,
      child: PageView.builder(
        controller: _cardPageCtrl,
        // Tek kart varken kaydıracak bir şey yok: hareketi tutmasın, mekânlar
        // arası kaydırmaya geçsin.
        physics:
            cards.length < 2 ? const NeverScrollableScrollPhysics() : null,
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
