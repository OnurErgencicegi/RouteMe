import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:intl/intl.dart';
import 'package:routeappyeni/profile/profile/wishlist/wishlist_item_model.dart';
import 'package:sliding_up_panel/sliding_up_panel.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'package:routeappyeni/map+directions/map/custom_markers.dart';
import 'package:routeappyeni/map+directions/map/marker_helper.dart';
import 'package:routeappyeni/map+directions/map/micro_marker_painter.dart';
import 'package:routeappyeni/map+directions/map/importance_scorer.dart';
import 'package:routeappyeni/map+directions/slider.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/profile/activities/visited_journal.dart';
import 'package:routeappyeni/profile/activities/wishlist_dreams.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/map+directions/map/routeme_tile_layer.dart';
import 'package:routeappyeni/map+directions/map/current_location_layer.dart';

const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFF3EC9B4);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF4F6F8);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);
const _wishlistRed = Color(0xFFFF6B6B);

const _accents = [
  Color(0xFF2BAE9A),
  Color(0xFF4A9CC8),
  Color(0xFF5BA85A),
  Color(0xFFD4845A),
  Color(0xFF9B7FD4),
  Color(0xFFD4A843),
];

class ActivitiesTab extends StatefulWidget {
  final List<ActivityModel> activities;
  final ActivityModel? pendingOpenActivity;
  final ScrollController? outerScrollController;
  final bool isPrivate;
  final String checkinVisibility;
  final String wishlistVisibility;
  final String? targetUserId;
  final bool isOwnProfile;

  const ActivitiesTab({
    super.key,
    required this.activities,
    this.pendingOpenActivity,
    this.outerScrollController,
    required this.isPrivate,
    this.checkinVisibility = 'only_me',
    this.wishlistVisibility = 'only_me',
    this.isOwnProfile = true,
    this.targetUserId,
  });

  @override
  State<ActivitiesTab> createState() => _ActivitiesTabState();
}

class _ActivitiesTabState extends State<ActivitiesTab>
    with TickerProviderStateMixin {
  final PanelController _panelController = PanelController();
  final MapController _mapController = MapController();
  double _areaHeight = 0; // sekmenin görünen yüksekliği (build'de ölçülür)
  late final TabController _tabController;
  final ApiProvider _apiProvider = ApiProvider();
  final ScrollController _panelListScrollController = ScrollController();

  List<Marker> _visitedMarkers = [];
  Map<String, Map<String, List<ActivityModel>>> _groupedActivities = {};
  Map<int, String> _cityIdToNameMap = {};
  Map<int, String> _countryIdToNameMap = {};
  Map<String, int> _countryNameToIdMap = {};

  List<WishlistItemModel> _wishlistItems = [];
  List<Marker> _wishlistMarkers = [];
  Set<int> _wishlistCoordIds = {};
  bool _wishlistLoaded = false;
  bool _wishlistLoading = false;

  ActivityModel? _selectedActivity;
  WishlistItemModel? _selectedWishlistItem;
  bool _isSliderOpen = false;

  // ── Root-overlay entry — tab bar'ın üstünde görünür ──────────────────────
  // Panel kök gezginde ayrı bir sayfa olarak açılır; böylece içinden açılan
  // pencereler (Vikipedi, profil, menü) panelin üstünde kalır ve geri tuşu
  // paneli kapatır.
  Route<void>? _sliderRoute;
  NavigatorState? _sliderNav;

  late String _checkinVisibility;
  late String _wishlistVisibility;
  bool _isUpdatingVisibility = false;

  static const double _collapsedHeight = 72;

  List<Marker> get _activeMarkers =>
      _tabController.index == 0 ? _visitedMarkers : _wishlistMarkers;

  // ── Outer scroll ──────────────────────────────────────────────────────────

  // Panel açılmaya başlayınca profil sayfası (kapak) bir kez, kendi
  // animasyonuyla yukarı kayar. Eskiden panelin her karesinde sayfa yeniden
  // konumlandırılıyordu; sürüklerken takılmanın kaynağı buydu.
  bool _outerRaised = false;
  bool _refitOnClose = false;

  // Panel açıkken telefonun geri tuşu uygulamadan çıkmaz, paneli kapatır.
  final ValueNotifier<bool> _panelUp = ValueNotifier<bool>(false);

  void _onPanelSlide(double pos) {
    _panelUp.value = pos > 0.03;
    if (pos > 0.03 && !_outerRaised) {
      _outerRaised = true;
      _scrollOuterToMax();
    }
  }

  void _onPanelClosed() {
    _panelUp.value = false;
    if (!_outerRaised) return;
    _outerRaised = false;
    // Mekân paneli açıkken sayfa yukarıda kalır; onu _closeSlider indirir.
    if (_isSliderOpen) {
      _refitOnClose = false;
      return;
    }
    _scrollOuterToZero();
    if (_refitOnClose) {
      _refitOnClose = false;
      // Kapak yerine indikten sonra (300 ms) alan gerçek boyuna döner.
      Future.delayed(const Duration(milliseconds: 380), () {
        if (mounted && !_outerRaised && !_isSliderOpen) {
          _fitBoundsForActiveTab();
        }
      });
    }
  }

  void _openPanel() {
    if (_panelController.isAttached) _panelController.open();
  }

  /// Panelin tam açıkken kaplayabileceği yükseklik: kapak tamamen toplandığında
  /// bu sekmeye kalan alan. Kapak toplandıkça sekmenin alanı aynı miktarda
  /// büyüdüğü için "şu anki alan + kapağın kalan kayma payı" sabittir.
  double _fullPanelHeight(double areaHeight) {
    double h = areaHeight;
    final ctrl = widget.outerScrollController;
    if (ctrl != null && ctrl.hasClients && ctrl.position.hasContentDimensions) {
      h += math.max(0.0, ctrl.position.maxScrollExtent - ctrl.offset);
    }
    // Kapak toplanınca sabit kalan yeşil çubuk (durum çubuğu + araç çubuğu)
    // bu sekmenin en üstünü örter; panel onun altında bitmeli.
    h -= kToolbarHeight + MediaQuery.viewPaddingOf(context).top;
    return math.max(_collapsedHeight + 1, h);
  }

  void _scrollOuterToMax() {
    final ctrl = widget.outerScrollController;
    if (ctrl == null || !ctrl.hasClients) return;
    try {
      final max = ctrl.position.maxScrollExtent;
      if (max <= 0) return;
      ctrl.animateTo(max,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOutCubic);
    } catch (_) {}
  }

  void _scrollOuterToZero() {
    final ctrl = widget.outerScrollController;
    if (ctrl == null || !ctrl.hasClients) return;
    try {
      ctrl.animateTo(0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOutCubic);
    } catch (_) {}
  }

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _checkinVisibility = widget.checkinVisibility;
    _wishlistVisibility = widget.wishlistVisibility;

    _tabController = TabController(length: 2, vsync: this)
      ..addListener(_onTabChanged);
    _prepareDataMaps();
    _groupActivities();
    _initVisitedMarkers();

    // Kapalı şeritte "Burada olsam" sayısı görünsün diye liste baştan yüklenir.
    if (widget.isOwnProfile) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_wishlistLoaded) _loadWishlist();
      });
    }

    if (widget.pendingOpenActivity != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openSliderForActivity(widget.pendingOpenActivity!);
      });
    }
  }

  @override
  void didUpdateWidget(covariant ActivitiesTab oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.checkinVisibility != oldWidget.checkinVisibility) {
      setState(() => _checkinVisibility = widget.checkinVisibility);
    }
    if (widget.wishlistVisibility != oldWidget.wishlistVisibility) {
      setState(() => _wishlistVisibility = widget.wishlistVisibility);
    }

    if (widget.pendingOpenActivity != null &&
        widget.pendingOpenActivity != oldWidget.pendingOpenActivity) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openSliderForActivity(widget.pendingOpenActivity!);
      });
    }
  }

  @override
  void dispose() {
    _removeSliderOverlay();
    _panelUp.dispose();
    _panelListScrollController.dispose();
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    _mapController.dispose();
    super.dispose();
  }

  // ── Tab ───────────────────────────────────────────────────────────────────

  void _onTabChanged() {
    if (!_tabController.indexIsChanging) return;
    _closeSlider();
    if (_tabController.index == 1 && !_wishlistLoaded) {
      _loadWishlist();
    } else {
      setState(() {});
      _fitBoundsForActiveTab();
    }
  }

  // ── Visibility helpers ────────────────────────────────────────────────────

  static String _visibilityLabel(String v) => switch (v) {
        'only_me' => 'Sadece Ben',
        'followers' => 'Arkadaşlar',
        _ => 'Herkes',
      };

  static IconData _visibilityIcon(String v) => switch (v) {
        'only_me' => Icons.lock_rounded,
        'followers' => Icons.people_rounded,
        _ => Icons.public_rounded,
      };

  Future<void> _showVisibilitySheet({required bool isWishlist}) async {
    final current = isWishlist ? _wishlistVisibility : _checkinVisibility;
    final color = isWishlist ? _wishlistRed : _teal;

    final options = widget.isPrivate
        ? ['only_me', 'followers']
        : ['only_me', 'followers', 'everyone'];

    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _cardColor,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: _border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                isWishlist ? '"Burada olsam" görünürlüğü' : '"Buradaydım" görünürlüğü',
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary),
              ),
              const SizedBox(height: 6),
              Text(
                isWishlist
                    ? 'Olmak istediğin yerleri kimler görebilir?'
                    : 'Uğradığın yerleri kimler görebilir?',
                style: const TextStyle(fontSize: 13, color: _textMuted),
              ),
              const SizedBox(height: 16),
              ...options.map((opt) {
                final isSelected = opt == current;
                return GestureDetector(
                  onTap: () => Navigator.pop(context, opt),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: isSelected ? color.withOpacity(0.10) : _bgColor,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected ? color.withOpacity(0.40) : _border,
                        width: isSelected ? 1.5 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? color.withOpacity(0.12)
                                : _cardColor,
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: isSelected
                                    ? color.withOpacity(0.30)
                                    : _border),
                          ),
                          child: Icon(
                            _visibilityIcon(opt),
                            size: 18,
                            color: isSelected ? color : _textMuted,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            _visibilityLabel(opt),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: isSelected ? color : _textPrimary,
                            ),
                          ),
                        ),
                        if (isSelected)
                          Icon(Icons.check_circle_rounded,
                              color: color, size: 20),
                      ],
                    ),
                  ),
                );
              }),
              if (widget.isPrivate) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.info_outline_rounded,
                        size: 13, color: _textMuted),
                    const SizedBox(width: 6),
                    const Flexible(
                      child: Text(
                        'Gizli hesaplarda "Herkes" seçeneği kullanılamaz.',
                        style: TextStyle(fontSize: 11, color: _textMuted),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );

    if (selected == null || selected == current || _isUpdatingVisibility)
      return;

    setState(() => _isUpdatingVisibility = true);
    final result = await _apiProvider.updateVisibilitySettings(
      checkinVisibility: isWishlist ? null : selected,
      wishlistVisibility: isWishlist ? selected : null,
    );
    if (mounted) {
      if (result != null) {
        setState(() {
          if (isWishlist) {
            _wishlistVisibility =
                result['wishlist_visibility'] as String? ?? selected;
          } else {
            _checkinVisibility =
                result['checkin_visibility'] as String? ?? selected;
          }
        });
      }
      setState(() => _isUpdatingVisibility = false);
    }
  }

  Widget _buildVisibilityChip({required bool isWishlist}) {
    final vis = isWishlist ? _wishlistVisibility : _checkinVisibility;
    final color = isWishlist ? _wishlistRed : _teal;

    if (_isUpdatingVisibility) {
      return SizedBox(
        width: 16,
        height: 16,
        child: CircularProgressIndicator(strokeWidth: 2, color: color),
      );
    }

    return GestureDetector(
      onTap: () => _showVisibilitySheet(isWishlist: isWishlist),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withOpacity(0.28), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_visibilityIcon(vis), size: 12, color: color),
            const SizedBox(width: 5),
            Text(
              _visibilityLabel(vis),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(width: 3),
            Icon(Icons.keyboard_arrow_down_rounded, size: 13, color: color),
          ],
        ),
      ),
    );
  }

  // ── Mekân paneli — kök gezginde, tab bar dahil her şeyin üstünde ─────────

  void _showSliderOverlay() {
    _removeSliderOverlay();

    final sliderCoordId =
        _selectedActivity?.coordId ?? _selectedWishlistItem?.coordId ?? 0;
    final sliderTitle =
        _selectedActivity?.placeName ?? _selectedWishlistItem?.name ?? '';
    final sliderImageUrl = _selectedActivity?.placeImageUrl ??
        _selectedWishlistItem?.imageUrl ??
        '';
    final sliderCreatedBy = _selectedActivity?.coordCreatedBy;
    final sliderCityId =
        _selectedActivity?.cityId ?? _selectedWishlistItem?.cityId ?? 34;

    if (sliderCoordId <= 0) return;

    final nav = Navigator.of(context, rootNavigator: true);
    final route = PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, __, ___) => Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            SliderWidget(
              isOpen: true,
              coordId: sliderCoordId,
              title: sliderTitle,
              imageUrl: sliderImageUrl,
              createdBy: sliderCreatedBy,
              cityId: sliderCityId,
              onClose: _closeSlider,
            ),
          ],
        ),
      ),
      transitionsBuilder: (_, anim, __, child) => SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero)
            .animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
        child: child,
      ),
    );
    _sliderRoute = route;
    _sliderNav = nav;
    nav.push(route).whenComplete(() {
      // Geri tuşuyla kapandıysa seçimi de temizle.
      if (_sliderRoute != route) return;
      _sliderRoute = null;
      _sliderNav = null;
      if (mounted) {
        setState(() {
          _isSliderOpen = false;
          _selectedActivity = null;
          _selectedWishlistItem = null;
        });
      }
    });
  }

  void _removeSliderOverlay() {
    final route = _sliderRoute;
    final nav = _sliderNav;
    _sliderRoute = null;
    _sliderNav = null;
    if (route != null && nav != null && nav.mounted && route.isActive) {
      nav.removeRoute(route);
    }
  }

  // ── Markers ───────────────────────────────────────────────────────────────

  Future<void> _initVisitedMarkers() async {
    if (widget.activities.isEmpty) return;
    await CustomMarkers.loadIcons();
    if (!mounted) return;
    await _rebuildVisitedMarkers();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fitBoundsForActiveTab();
    });
  }

  Future<void> _rebuildVisitedMarkers() async {
    if (!mounted) return;
    final markers = await MarkerHelper.createMarkersFromActivities(
      widget.activities,
      setState,
      wishlistIds: _wishlistCoordIds,
      onMarkerTap: (activity) {
        _closeSlider();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            _selectedActivity = activity;
            _selectedWishlistItem = null;
            _isSliderOpen = true;
          });
          _scrollOuterToMax();
          _showSliderOverlay();
        });
      },
    );
    if (!mounted) return;
    setState(() => _visitedMarkers = markers);
  }

  // ── Wishlist ──────────────────────────────────────────────────────────────

  Future<void> _loadWishlist() async {
    if (_wishlistLoading) return;
    setState(() => _wishlistLoading = true);
    try {
      final raw = widget.isOwnProfile
          ? await _apiProvider.fetchMyWishlist(limit: 200)
          : await _apiProvider.fetchUserWishlist(widget.targetUserId!,
              limit: 200);
      if (!mounted) return;
      final items = raw
          .map((j) => WishlistItemModel.fromJson(j))
          .where((w) => w.hasCoords)
          .toList();
      final coordIds = items.map((w) => w.coordId).toSet();
      await CustomMarkers.loadIcons();
      if (!mounted) return;
      final markers = _buildWishlistMarkers(items);
      setState(() {
        _wishlistItems = items;
        _wishlistMarkers = markers;
        _wishlistCoordIds = coordIds;
        _wishlistLoaded = true;
        _wishlistLoading = false;
      });
      await _rebuildVisitedMarkers();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fitBoundsForActiveTab();
      });
    } catch (e) {
      debugPrint('❌ [WISHLIST TAB] load error: $e');
      if (mounted) setState(() => _wishlistLoading = false);
    }
  }

  List<Marker> _buildWishlistMarkers(List<WishlistItemModel> items) {
    return items.map((item) {
      return Marker(
        point: LatLng(item.latitude!, item.longitude!),
        width: 100,
        height: 100,
        alignment: Alignment.center,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            _closeSlider();
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              setState(() {
                _selectedWishlistItem = item;
                _selectedActivity = null;
                _isSliderOpen = true;
              });
              _scrollOuterToMax();
              _showSliderOverlay();
            });
          },
          child: MicroMarkerPainter.get(
            CoordStatus.wishlist,
            MarkerTier.hero,
            typeId: item.typeId ?? 1,
            score: 100,
          ),
        ),
      );
    }).toList();
  }

  // ── Fit bounds ────────────────────────────────────────────────────────────

  void _fitBoundsForActiveTab() {
    if (_tabController.index == 0) {
      _fitBoundsVisited();
    } else {
      _fitBoundsWishlist();
    }
  }

  List<LatLng> _visitedPoints() => widget.activities
      .where((a) => a.latitude != null && a.longitude != null)
      .map((a) => LatLng(a.latitude!, a.longitude!))
      .toList();

  List<LatLng> _wishlistPoints() => _wishlistItems
      .where((w) => w.hasCoords)
      .map((w) => LatLng(w.latitude!, w.longitude!))
      .toList();

  // Pin yokken gösterilecek alan: Türkiye.
  static const List<LatLng> _turkeyBounds = [
    LatLng(35.8, 25.9),
    LatLng(42.1, 44.8),
  ];

  void _fitBoundsVisited() => _fitToPoints(_visitedPoints());

  void _fitBoundsWishlist() => _fitToPoints(_wishlistPoints());

  /// Noktaları görünen alana tam sığdıran kamera ayarı.
  /// sliding_up_panel haritayı tam ekran boyunda çizer; ekranda görünen kısım
  /// haritanın üstünden katlanmış panelin (Visited/Wishlist) üstüne kadardır.
  /// Altta kalan kısım boşluk olarak verilir.
  CameraFit? _cameraFitFor(List<LatLng> points) {
    if (points.isEmpty || _areaHeight <= 0) return null;
    final double mapH = MediaQuery.sizeOf(context).height;
    final double visibleH = _areaHeight - _collapsedHeight;
    // Yarım pin + boşluk: kenardaki pin ve rozetler kesilmesin.
    final double m = math.max(8.0, math.min(44.0, (visibleH - 40) / 2));
    return CameraFit.coordinates(
      coordinates: points,
      padding: EdgeInsets.fromLTRB(m, m, m, (mapH - visibleH) + m),
      maxZoom: points.length == 1 ? 12 : 15,
    );
  }

  /// Tüm pinler görünen alana tam sığacak şekilde yakınlaştırır.
  void _fitToPoints(List<LatLng> points) {
    if (!mounted) return;
    // Panel açıkken görünen alan ölçüsü geçici olarak büyüktür; o sırada
    // yapılan ortalama, panel kapanınca yeniden yapılır.
    if (_outerRaised) _refitOnClose = true;
    final fit = _cameraFitFor(points);
    if (fit == null) return;
    try {
      _mapController.fitCamera(fit);
    } catch (e) {
      debugPrint('⚠️ ActivitiesTab fitCamera: $e');
    }
  }

  /// Harita açılırken kullanılacak kamera: etkin sekmenin pinleri,
  /// pin yoksa Türkiye. Böylece ilk karede yanlış yer (ör. Ukrayna) görünmez.
  CameraFit? _initialFit() {
    final pts =
        _tabController.index == 0 ? _visitedPoints() : _wishlistPoints();
    return _cameraFitFor(pts.isNotEmpty ? pts : _turkeyBounds);
  }

  // ── Slider ────────────────────────────────────────────────────────────────

  void _openSliderForActivity(ActivityModel activity) {
    _closeSlider();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _selectedActivity = activity;
        _selectedWishlistItem = null;
        _isSliderOpen = true;
      });
      _scrollOuterToMax();
      _showSliderOverlay();
    });
  }

  void _closeSlider() {
    _removeSliderOverlay();
    if (mounted) {
      setState(() {
        _isSliderOpen = false;
        _selectedActivity = null;
        _selectedWishlistItem = null;
      });
    }
    // Gezilenler paneli açıkken kapak yukarıda kalmalı (ör. panelin içinde
    // sekme değiştirince); onu panel kapanınca _onPanelClosed indirir.
    if (!_outerRaised) _scrollOuterToZero();
  }

  // ── Data helpers ──────────────────────────────────────────────────────────

  void _prepareDataMaps() {
    _cityIdToNameMap = cityNameToId.map((k, v) => MapEntry(v, _cap(k)));
    _countryNameToIdMap = countryNameToId.map((k, v) => MapEntry(_cap(k), v));
    _countryIdToNameMap = countryNameToId.map((k, v) => MapEntry(v, _cap(k)));
  }

  String _cap(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1).toLowerCase()}';

  void _groupActivities() {
    final temp = <String, Map<String, List<ActivityModel>>>{};
    for (final a in widget.activities) {
      final country = _countryIdToNameMap[a.countryId ?? 0];
      final city = _cityIdToNameMap[a.cityId ?? 0];
      if (country == null || city == null) continue;
      temp.putIfAbsent(country, () => {});
      temp[country]!.putIfAbsent(city, () => []);
      temp[country]![city]!.add(a);
    }
    setState(() => _groupedActivities = temp);
  }

  String _formatDate(String d) {
    try {
      return DateFormat('dd MMM yyyy').format(DateTime.parse(d));
    } catch (_) {
      return d;
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // ✅ Artık lokal Overlay wrapper YOK.
    //    Slider doğrudan root overlay'e gidiyor (_showSliderOverlay içinde
    //    Overlay.of(context, rootOverlay: true) kullanılıyor).
    return ValueListenableBuilder<bool>(
      valueListenable: _panelUp,
      child: _buildContent(context),
      builder: (_, up, child) => PopScope(
        canPop: !up,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _panelController.isAttached) _panelController.close();
        },
        child: child!,
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      body: LayoutBuilder(builder: (context, constraints) {
        _areaHeight = constraints.maxHeight;
        final panelMaxHeight = _fullPanelHeight(constraints.maxHeight);
        return SlidingUpPanel(
          controller: _panelController,
          minHeight: _collapsedHeight,
          maxHeight: panelMaxHeight,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          parallaxEnabled: true,
          parallaxOffset: 0.25,
          color: _cardColor,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 24,
              offset: const Offset(0, -6),
            ),
          ],
          onPanelSlide: _onPanelSlide,
          onPanelClosed: _onPanelClosed,
          body: FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: const LatLng(39.0, 35.0),
              initialZoom: 5,
              initialCameraFit: _initialFit(),
              backgroundColor: kMapBackgroundColor,
            ),
            children: [
              const RouteMeTileLayer(),
              const CurrentLocationLayer(),
              if (_activeMarkers.isNotEmpty)
                MarkerLayer(markers: _activeMarkers),
            ],
          ),
          collapsed: _collapsedHeader(),
          panel: _panelContent(),
        );
      }),
    );
  }

  Widget _collapsedHeader() {
    // Şeride dokununca panel kendiliğinden tam açılır.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _openPanel,
      child: Container(
        height: _collapsedHeight,
        decoration: const BoxDecoration(
          color: _cardColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: _border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            _MiniTabBar(
              controller: _tabController,
              onOpen: _openPanel,
              isOwnProfile: widget.isOwnProfile,
              visitedCount: widget.activities.length,
              wishlistCount: _wishlistLoaded ? _openWishlistCount : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _panelContent() {
    final headerLabel = widget.isOwnProfile ? 'MEKÂNLARIM' : 'MEKÂNLAR';
    // Başkasının profilinde başlık da seçili sekmeyi izler.

    return Column(
      children: [
        // ── Başlık ───────────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 3,
                    height: 44,
                    margin: const EdgeInsets.only(top: 4),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [_teal, _tealLight],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        headerLabel,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 3.2,
                          color: _teal.withOpacity(0.7),
                        ),
                      ),
                      const SizedBox(height: 4),
                      AnimatedBuilder(
                        animation: _tabController,
                        builder: (_, __) => Text(
                          // Kendi profilinde başlık seçili sekmenin adıdır.
                          widget.isOwnProfile
                              ? (_tabController.index == 0
                                  ? 'Buradaydım'
                                  : 'Burada olsam')
                              : (_tabController.index == 0 ? 'Gittikleri' : 'İstedikleri'),
                          style: const TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w900,
                            color: _textPrimary,
                            letterSpacing: -1.0,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const Spacer(),
              AnimatedBuilder(
                animation: _tabController,
                builder: (_, __) {
                  final count = _tabController.index == 0
                      ? widget.activities.length
                      : _openWishlistCount;
                  final isWishlistTab = _tabController.index == 1;
                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isWishlistTab
                          ? _wishlistRed.withOpacity(0.10)
                          : _tealPale,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isWishlistTab
                            ? _wishlistRed.withOpacity(0.28)
                            : _tealMid,
                        width: 1,
                      ),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isWishlistTab ? _wishlistRed : _teal,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 12),
              // Paneli kapatır; aşağı çekmeyi bilmeyen de haritaya dönebilsin.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (_panelController.isAttached) _panelController.close();
                },
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(
                    color: _bgColor,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.keyboard_arrow_down_rounded,
                      size: 24, color: _textPrimary),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // ── Tab bar ───────────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _FullTabBar(
            controller: _tabController,
            isOwnProfile: widget.isOwnProfile,
          ),
        ),

        // ── Visibility satırı ─────────────────────────────────────────────────
        if (widget.isOwnProfile)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: AnimatedBuilder(
              animation: _tabController,
              builder: (_, __) {
                final isWishlistTab = _tabController.index == 1;
                return Row(
                  children: [
                    Icon(Icons.visibility_outlined,
                        size: 13, color: _textMuted),
                    const SizedBox(width: 6),
                    const Text(
                      'Görünürlük',
                      style: TextStyle(
                        fontSize: 12,
                        color: _textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
                    _buildVisibilityChip(isWishlist: isWishlistTab),
                  ],
                );
              },
            ),
          ),

        // ── Gradient divider ──────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
          child: Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [_tealMid, _tealMid.withOpacity(0.0)],
              ),
            ),
          ),
        ),

        Expanded(
          child: TabBarView(
            controller: _tabController,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _buildVisitedList(),
              _buildWishlistContent(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVisitedList() {
    if (widget.activities.isEmpty) {
      return _EmptyState(
        icon: Icons.explore_off_rounded,
        title: widget.isOwnProfile
            ? 'Henüz bir yere uğramadın'
            : 'Henüz uğradığı bir yer yok',
        subtitle: widget.isOwnProfile
            ? 'Keşfe çık; uğradığın yerler\nburada görünecek.'
            : 'Bu kullanıcı henüz\nhiçbir yere uğramamış.',
        color: _teal,
      );
    }
    return VisitedJournal(
      controller: _panelListScrollController,
      activities: _deletedIds.isEmpty
          ? widget.activities
          : widget.activities
              .where((a) => !_deletedIds.contains(a.id))
              .toList(),
      cityNameOf: (id) => _cityIdToNameMap[id ?? 0] ?? '',
      onPlaceTap: (a) {
        _panelController.close();
        if (a.latitude != null && a.longitude != null) {
          _mapController.move(LatLng(a.latitude!, a.longitude!), 16);
        }
        _openSliderForActivity(a);
      },
      onPlaceDelete: widget.isOwnProfile ? _deleteVisited : null,
    );
  }

  final Set<int> _deletedIds = {};

  Future<void> _deleteVisited(ActivityModel a) async {
    try {
      final ok = await ApiProvider().deleteActivity(activityId: a.id);
      if (!ok || !mounted) return;
      setState(() {
        _deletedIds.add(a.id);
        for (final cities in _groupedActivities.values) {
          for (final list in cities.values) {
            list.remove(a);
          }
        }
        _groupedActivities.removeWhere((_, cities) {
          cities.removeWhere((_, list) => list.isEmpty);
          return cities.isEmpty;
        });
      });
      await _rebuildVisitedMarkers();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Silinemedi: $e')),
        );
      }
    }
  }

  // Eski görünüm (ülke → şehir kutuları); şimdilik kodda duruyor.
  // ignore: unused_element

  List<Widget> _buildCountryGroups() {
    final entries = _groupedActivities.entries.toList();
    return List.generate(entries.length, (ci) {
      final country = entries[ci];
      final countryId = _countryNameToIdMap[country.key];
      final accent = _accents[ci % _accents.length];
      return _CountrySection(
        countryName: country.key,
        countryId: countryId,
        accent: accent,
        cities: country.value,
        formatDate: _formatDate,
        onPlaceTap: (a) {
          _panelController.close();
          _mapController.move(LatLng(a.latitude!, a.longitude!), 16);
          _openSliderForActivity(a);
        },
        onPlaceDeleted: (a) async {
          // ← YENİ
          try {
            final ok = await ApiProvider().deleteActivity(activityId: a.id);
            if (!ok || !mounted) return;
            setState(() {
              for (final cities in _groupedActivities.values) {
                for (final list in cities.values) {
                  list.remove(a);
                }
              }
              // Boş şehir/ülke temizle
              _groupedActivities.removeWhere((_, cities) {
                cities.removeWhere((_, list) => list.isEmpty);
                return cities.isEmpty;
              });
            });
            await _rebuildVisitedMarkers();
          } catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Silinemedi: $e')),
              );
            }
          }
        },
      );
    });
  }

  Widget _buildWishlistContent() {
    if (_wishlistLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: _wishlistRed),
            SizedBox(height: 16),
            Text('Yükleniyor...',
                style: TextStyle(color: _textMuted, fontSize: 14)),
          ],
        ),
      );
    }
    if (_wishlistLoaded && _wishlistItems.isEmpty) {
      return _EmptyState(
        icon: Icons.favorite_border_rounded,
        title:
            widget.isOwnProfile ? 'Henüz kaydettiğin yer yok' : 'Henüz kaydettiği yer yok',
        subtitle: widget.isOwnProfile
            ? 'Bir mekânda "Keşke orada olsam"a\ndokun, burada görünsün.'
            : 'Bu kullanıcı henüz\nhiçbir yer kaydetmemiş.',
        color: _wishlistRed,
      );
    }
    if (!_wishlistLoaded) return const SizedBox.shrink();

    return WishlistDreams(
      controller: _panelListScrollController,
      items: _wishlistItems,
      visitedCoordIds: _visitedCoordIds,
      cityNameOf: (id) => _cityIdToNameMap[id ?? 0] ?? '',
      isOwnProfile: widget.isOwnProfile,
      onTap: (item) {
        _panelController.close();
        if (item.hasCoords) {
          _mapController.move(LatLng(item.latitude!, item.longitude!), 16);
        }
        setState(() {
          _selectedWishlistItem = item;
          _selectedActivity = null;
          _isSliderOpen = true;
        });
        _scrollOuterToMax();
        _showSliderOverlay();
      },
    );
  }

  /// Uğranan yerlerin coord id'leri: "Burada olsam" listesinden düşenler.
  Set<int> get _visitedCoordIds => {
        for (final a in widget.activities)
          if (a.coordId != null && !_deletedIds.contains(a.id)) a.coordId!,
      };

  /// Henüz uğranmamış "Burada olsam" yerlerinin sayısı.
  int get _openWishlistCount {
    final v = _visitedCoordIds;
    return _wishlistItems.where((w) => !v.contains(w.coordId)).length;
  }
}

// ─── Mini Tab Bar ─────────────────────────────────────────────────────────────

class _MiniTabBar extends StatelessWidget {
  final TabController controller;
  final VoidCallback onOpen;
  final bool isOwnProfile;
  final int visitedCount;
  final int? wishlistCount; // yüklenmeden önce bilinmez
  const _MiniTabBar({
    required this.controller,
    required this.onOpen,
    required this.isOwnProfile,
    required this.visitedCount,
    required this.wishlistCount,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (_, __) {
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _MiniTab(
              label: isOwnProfile ? 'Buradaydım' : 'Gittikleri',
              count: visitedCount,
              icon: Icons.place_rounded,
              selected: controller.index == 0,
              color: _teal,
              onTap: () {
                controller.animateTo(0);
                onOpen();
              },
            ),
            const SizedBox(width: 6),
            _MiniTab(
              label: isOwnProfile ? 'Burada olsam' : 'İstedikleri',
              count: wishlistCount,
              icon: Icons.favorite_rounded,
              selected: controller.index == 1,
              color: _wishlistRed,
              onTap: () {
                controller.animateTo(1);
                onOpen();
              },
            ),
            const SizedBox(width: 6),
            // Şeridin açıldığını gösteren ok; dokununca panel açılır.
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onOpen,
              child: Container(
                width: 28,
                height: 28,
                decoration: const BoxDecoration(
                  color: _bgColor,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.keyboard_arrow_up_rounded,
                    size: 20, color: _textMuted),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MiniTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  final int? count;

  const _MiniTab({
    this.count,
    required this.label,
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? color.withOpacity(0.30) : _border,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: selected ? color : _textMuted),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? color : _textMuted,
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: selected ? color : _border,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : _textMuted,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Full Tab Bar ─────────────────────────────────────────────────────────────

class _FullTabBar extends StatelessWidget {
  final TabController controller;
  final bool isOwnProfile;
  const _FullTabBar({required this.controller, required this.isOwnProfile});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (_, __) {
        return Container(
          height: 42,
          decoration: BoxDecoration(
            color: _bgColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _border, width: 1),
          ),
          child: TabBar(
            controller: controller,
            indicator: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: const LinearGradient(colors: [_teal, _tealLight]),
              boxShadow: [
                BoxShadow(
                  color: _teal.withOpacity(0.30),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            indicatorSize: TabBarIndicatorSize.tab,
            dividerColor: Colors.transparent,
            labelPadding: EdgeInsets.zero,
            tabs: [
              _TabItem(
                label: isOwnProfile ? 'Buradaydım' : 'Gittikleri',
                icon: Icons.place_rounded,
                isSelected: controller.index == 0,
              ),
              _TabItem(
                label: isOwnProfile ? 'Burada olsam' : 'İstedikleri',
                icon: Icons.favorite_rounded,
                isSelected: controller.index == 1,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TabItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;

  const _TabItem({
    required this.label,
    required this.icon,
    required this.isSelected,
  });

  @override
  Widget build(BuildContext context) {
    final color = isSelected ? Colors.white : _textMuted;
    return Tab(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Wishlist Row ─────────────────────────────────────────────────────────────

class _WishlistRow extends StatefulWidget {
  final WishlistItemModel item;
  final String Function(String) formatDate;
  final VoidCallback onTap;

  const _WishlistRow({
    required this.item,
    required this.formatDate,
    required this.onTap,
  });

  @override
  State<_WishlistRow> createState() => _WishlistRowState();
}

class _WishlistRowState extends State<_WishlistRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _press;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _press = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 130));
    _scale = Tween(begin: 1.0, end: 0.97)
        .animate(CurvedAnimation(parent: _press, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  Widget _thumbnail() {
    final url = widget.item.imageUrl.trim();
    if (url.isEmpty) {
      return Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: _wishlistRed.withOpacity(0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _wishlistRed.withOpacity(0.20), width: 1),
        ),
        child:
            const Icon(Icons.favorite_rounded, color: _wishlistRed, size: 22),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: CachedNetworkImage(
        imageUrl: url,
        width: 52,
        height: 52,
        fit: BoxFit.cover,
        placeholder: (_, __) => Container(
          width: 52,
          height: 52,
          color: _wishlistRed.withOpacity(0.08),
          child: const Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: _wishlistRed),
            ),
          ),
        ),
        errorWidget: (_, __, ___) => Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: _wishlistRed.withOpacity(0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child:
              const Icon(Icons.favorite_rounded, color: _wishlistRed, size: 22),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _press.forward(),
      onTapUp: (_) {
        _press.reverse();
        widget.onTap();
      },
      onTapCancel: () => _press.reverse(),
      child: AnimatedBuilder(
        animation: _press,
        builder: (_, child) =>
            Transform.scale(scale: _scale.value, child: child),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _border, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              _thumbnail(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.item.name,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _textPrimary,
                        letterSpacing: -0.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        const Icon(Icons.bookmark_added_rounded,
                            size: 11, color: _wishlistRed),
                        const SizedBox(width: 4),
                        Text(
                          widget.formatDate(widget.item.addedAt),
                          style: const TextStyle(
                            fontSize: 12,
                            color: _textMuted,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: _wishlistRed.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: _wishlistRed.withOpacity(0.20), width: 1),
                ),
                child: const Icon(Icons.my_location_rounded,
                    color: _wishlistRed, size: 16),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Empty State ──────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: color.withOpacity(0.10),
              shape: BoxShape.circle,
              border: Border.all(color: color.withOpacity(0.20), width: 1.5),
            ),
            child: Icon(icon, size: 36, color: color),
          ),
          const SizedBox(height: 20),
          Text(title,
              style: const TextStyle(
                  fontSize: 17,
                  color: _textPrimary,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 14, color: _textMuted, height: 1.5)),
        ],
      ),
    );
  }
}

// ─── Country Section ──────────────────────────────────────────────────────────

class _CountrySection extends StatefulWidget {
  final String countryName;
  final int? countryId;
  final void Function(ActivityModel) onPlaceDeleted; // ← YENİ

  final Color accent;
  final Map<String, List<ActivityModel>> cities;
  final String Function(String) formatDate;
  final void Function(ActivityModel) onPlaceTap;

  const _CountrySection({
    required this.countryName,
    required this.countryId,
    required this.accent,
    required this.cities,
    required this.formatDate,
    required this.onPlaceTap,
    required this.onPlaceDeleted,
  });

  @override
  State<_CountrySection> createState() => _CountrySectionState();
}

class _CountrySectionState extends State<_CountrySection> {
  bool _expanded = true;

  int get _totalPlaces =>
      widget.cities.values.fold(0, (s, list) => s + list.length);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(
          color: _cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _border, width: 1),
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
          child: Column(
            children: [
              GestureDetector(
                onTap: () => setState(() => _expanded = !_expanded),
                child: Container(
                  color: _cardColor,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 28,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: _border, width: 1),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(5),
                          child: widget.countryId != null
                              ? Image.asset(
                                  'assets/country_flags/${widget.countryId}.png',
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    color: widget.accent.withOpacity(0.12),
                                    child: Icon(Icons.flag_rounded,
                                        size: 16, color: widget.accent),
                                  ),
                                )
                              : Container(
                                  color: widget.accent.withOpacity(0.12),
                                  child: Icon(Icons.flag_rounded,
                                      size: 16, color: widget.accent),
                                ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(widget.countryName,
                            style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _textPrimary,
                                letterSpacing: -0.3)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: widget.accent.withOpacity(0.10),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: widget.accent.withOpacity(0.22), width: 1),
                        ),
                        child: Text('$_totalPlaces',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: widget.accent)),
                      ),
                      const SizedBox(width: 8),
                      AnimatedRotation(
                        turns: _expanded ? 0.0 : -0.25,
                        duration: const Duration(milliseconds: 220),
                        child: const Icon(Icons.keyboard_arrow_down_rounded,
                            color: _textMuted, size: 22),
                      ),
                    ],
                  ),
                ),
              ),
              AnimatedCrossFade(
                firstChild: Column(
                  children: widget.cities.entries.map((city) {
                    return _CityGroup(
                      cityName: city.key,
                      places: city.value,
                      accent: widget.accent,
                      formatDate: widget.formatDate,
                      onPlaceTap: widget.onPlaceTap,
                      onPlaceDeleted: widget.onPlaceDeleted,
                    );
                  }).toList(),
                ),
                secondChild: const SizedBox.shrink(),
                crossFadeState: _expanded
                    ? CrossFadeState.showFirst
                    : CrossFadeState.showSecond,
                duration: const Duration(milliseconds: 220),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── City Group ───────────────────────────────────────────────────────────────

class _CityGroup extends StatefulWidget {
  final String cityName;
  final List<ActivityModel> places;
  final void Function(ActivityModel) onPlaceDeleted;
  final Color accent;
  final String Function(String) formatDate;
  final void Function(ActivityModel) onPlaceTap;

  const _CityGroup({
    required this.cityName,
    required this.onPlaceDeleted,
    required this.places,
    required this.accent,
    required this.formatDate,
    required this.onPlaceTap,
  });

  @override
  State<_CityGroup> createState() => _CityGroupState();
}

class _CityGroupState extends State<_CityGroup> {
  bool _expanded = true;

  @override
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Divider(height: 1, color: _border),
        ),
        GestureDetector(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Container(
            color: _bgColor,
            padding: const EdgeInsets.fromLTRB(20, 10, 16, 10),
            child: Row(
              children: [
                Icon(Icons.location_city_rounded,
                    size: 15, color: widget.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(widget.cityName,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: widget.accent,
                          letterSpacing: -0.2)),
                ),
                Text('${widget.places.length}',
                    style: const TextStyle(
                        fontSize: 12,
                        color: _textMuted,
                        fontWeight: FontWeight.w500)),
                const SizedBox(width: 6),
                AnimatedRotation(
                  turns: _expanded ? 0.0 : -0.25,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.keyboard_arrow_down_rounded,
                      color: _textMuted, size: 18),
                ),
              ],
            ),
          ),
        ),
        if (_expanded)
          ...widget.places.map((a) => Dismissible(
                key: Key('place_${a.id}'),
                direction: DismissDirection.endToStart,
                confirmDismiss: (_) async {
                  return await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                          title: const Text('Paylaşımı sil',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 16)),
                          content: const Text(
                              'Bu paylaşım, beğenileri ve yorumlarıyla birlikte kalıcı olarak silinecek.'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Vazgeç'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              style: TextButton.styleFrom(
                                  foregroundColor: Colors.red),
                              child: const Text('Sil',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ),
                      ) ??
                      false;
                },
                onDismissed: (_) => widget.onPlaceDeleted(a),
                background: Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  decoration: BoxDecoration(
                    color: Colors.red.shade400,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.delete_rounded, color: Colors.white, size: 24),
                      SizedBox(height: 4),
                      Text('Sil',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                child: _PlaceRow(
                  activity: a,
                  accent: widget.accent,
                  date: widget.formatDate(a.createdAt),
                  onTap: () => widget.onPlaceTap(a),
                ),
              )),
      ],
    );
  }
}

// ─── Place Row ────────────────────────────────────────────────────────────────

class _PlaceRow extends StatefulWidget {
  final ActivityModel activity;
  final Color accent;
  final String date;
  final VoidCallback onTap;

  const _PlaceRow({
    required this.activity,
    required this.accent,
    required this.date,
    required this.onTap,
  });

  @override
  State<_PlaceRow> createState() => _PlaceRowState();
}

class _PlaceRowState extends State<_PlaceRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _press;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _press = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 130));
    _scale = Tween(begin: 1.0, end: 0.97)
        .animate(CurvedAnimation(parent: _press, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  Widget _thumbnail() {
    final url = widget.activity.placeImageUrl.trim();
    if (url.isEmpty) {
      return Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: widget.accent.withOpacity(0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: widget.accent.withOpacity(0.20), width: 1),
        ),
        child: Icon(Icons.place_rounded, color: widget.accent, size: 22),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: CachedNetworkImage(
        imageUrl: url,
        width: 52,
        height: 52,
        fit: BoxFit.cover,
        placeholder: (_, __) => Container(
          width: 52,
          height: 52,
          color: widget.accent.withOpacity(0.08),
          child: Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: widget.accent),
            ),
          ),
        ),
        errorWidget: (_, __, ___) => Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: widget.accent.withOpacity(0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Icons.place_rounded, color: widget.accent, size: 22),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _press.forward(),
      onTapUp: (_) {
        _press.reverse();
        widget.onTap();
      },
      onTapCancel: () => _press.reverse(),
      child: AnimatedBuilder(
        animation: _press,
        builder: (_, child) =>
            Transform.scale(scale: _scale.value, child: child),
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _border, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              _thumbnail(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.activity.placeName,
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _textPrimary,
                            letterSpacing: -0.2),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        const Icon(Icons.calendar_today_outlined,
                            size: 11, color: _textMuted),
                        const SizedBox(width: 4),
                        Text(widget.date,
                            style: const TextStyle(
                                fontSize: 12,
                                color: _textMuted,
                                fontWeight: FontWeight.w400)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: widget.accent.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: widget.accent.withOpacity(0.20), width: 1),
                ),
                child: Icon(Icons.my_location_rounded,
                    color: widget.accent, size: 16),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
