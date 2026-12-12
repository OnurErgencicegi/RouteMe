// 📁 lib/map+directions/map/map.dart

import 'package:routeappyeni/auth/guest.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:permission_handler/permission_handler.dart';
import 'package:geolocator/geolocator.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/directions_service/city_detection_service.dart';

import 'package:routeappyeni/map+directions/map/coord_range_listener.dart';
import 'package:routeappyeni/map+directions/map/custom_markers.dart';
import 'package:routeappyeni/map+directions/map/fetch_coords.dart'
    as fetchcoords;
import 'package:routeappyeni/map+directions/map/importance_scorer.dart';
import 'package:routeappyeni/map+directions/map/marker_helper.dart';
import 'package:routeappyeni/map+directions/map/micro_marker_painter.dart';
import 'package:routeappyeni/map+directions/map/share_activity.dart';
import 'package:routeappyeni/map+directions/map/map_marker_engine.dart';
import 'package:routeappyeni/map+directions/map/marker_clusterer.dart';
import 'package:routeappyeni/map+directions/map/place_preview.dart';
import 'package:routeappyeni/map+directions/map/map_state_store.dart';
import 'package:routeappyeni/map+directions/map/route_loading_facts.dart';
import 'package:routeappyeni/route_lister.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/map+directions/map/load_route.dart';
import 'package:routeappyeni/map+directions/map/map_filter_bar.dart';
import 'package:routeappyeni/map+directions/map/city_seach_bar.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';
import '../slider.dart';
import 'package:routeappyeni/map+directions/map/routeme_tile_layer.dart';
import 'package:routeappyeni/map+directions/map/current_location_layer.dart';
import 'package:routeappyeni/create_route/getCoordsFromGlobalCityId.dart';
import 'package:routeappyeni/mainpage.dart' show cityDisplayName;

const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFFEAF7F5);

// FIX: _store global'den kaldırıldı — artık _MapScreenState içinde instance field

class MapScreen extends StatefulWidget {
  const MapScreen({
    Key? key,
    this.routeId,
    this.coordId,
    this.singleCoordData,
    this.singleCoordList,
  }) : super(key: key);

  final int? routeId;
  final int? coordId;
  final Map<String, dynamic>? singleCoordData;

  /// [singleCoordData]'nın içinden seçildiği liste. Verilirse mekân sayfası
  /// yana kaydırılarak listedeki diğer yerlere geçilir.
  final List<Map<String, dynamic>>? singleCoordList;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  // FIX: _store artık instance field — birden fazla MapScreen aynı anda
  // açıksa biri diğerinin store'unu etkileyemez.
  final _store = MapStateStore();

  final ApiProvider _apiProvider = ApiProvider();
  final MapController _mapController = MapController();

  CoordRangeListener? _rangeListener;

  List<Polyline> _polylines = [];
  List<Polyline> _walkPolylines = [];
  List<Polyline> _carPolylines = [];

  List<Marker> _markers = [];
  List<Marker> _wishlistMarkers = [];
  List<Marker> _routeMarkers = [];

  bool _isLoading = false;

  double _loadingProgress = 0.0;
  bool _showLoadingBar = false;
  late final AnimationController _barFadeController;
  late final Animation<double> _barFadeAnim;

  bool _mustSeeOnly = false;

  /// Üstteki şehir kutusu arama haline açık mı?
  bool _citySearchOpen = false;

  /// Kategori paneli açık mı?
  bool _categoryOpen = false;

  bool _isRouteVisible = false;
  List<Map<String, dynamic>> _orderedCoords = [];
  List<LatLng> routeCoordinates = [];
  bool _isWalking = true;
  String _routeName = 'Rota';
  String? _creatorPfpUrl;
  String? _creatorNickname;

  bool _isPinsLoaded = false;

  List<Marker> _cachedMarkers = [];
  List<Map<String, dynamic>> _cachedLocations = [];
  Set<int> _cachedVisitedIds = {};
  List<Map<String, dynamic>> _rangeLocations = [];
  DateTime? _cacheTimestamp;
  static const _cacheTTL = Duration(minutes: 30);

  // Hangi pinlerin çizileceğine (kümeleme + görünür alan) MapMarkerEngine karar verir
  final MapMarkerEngine _engine = MapMarkerEngine();
  bool _mapReady = false;
  GeoBounds? _lastViewBounds;

  int get _activeCityId => globalCityId ?? 34;
  double _currentZoom = 14.0;

  Set<int> _lastBuiltWishlist = {};
  Set<int> _lastBuiltVisited = {};
  bool _lastBuiltMustSee = false;

  /// Kamera hareketinde marker'ların yeniden hesaplanması gerekiyor mu?
  /// [full] false ise (kaydırma sırasında her kare) sadece ucuz kamera kontrolü yapılır.
  bool _markersNeedRebuild(double newZoom, GeoBounds view, {bool full = true}) {
    if (_engine.needsRebuild(view, newZoom)) return true;
    if (!full) return false;
    if (_mustSeeOnly != _lastBuiltMustSee) return true;
    if (!_setEquals(_wishlistCoordIds, _lastBuiltWishlist)) return true;
    if (!_setEquals(_cachedVisitedIds, _lastBuiltVisited)) return true;
    return false;
  }

  void _markMarkersBuilt(double zoom) {
    _lastBuiltWishlist = Set.from(_wishlistCoordIds);
    _lastBuiltVisited = Set.from(_cachedVisitedIds);
    _lastBuiltMustSee = _mustSeeOnly;
  }

  static bool _setEquals(Set<int> a, Set<int> b) {
    if (a.length != b.length) return false;
    return a.every(b.contains);
  }

  Set<int> _wishlistCoordIds = {};
  bool _wishlistLoading = false;

  bool _isFetchingCoords = false;

  Set<int> get _userCoordIds => _rangeLocations
      .where((l) => (l['type_id'] as int? ?? 0) == 71)
      .map((l) => l['id'] as int)
      .toSet();

  MapFilterMode _currentMode = MapFilterMode.places;

  bool _isSliderVisible = false;
  Map<String, dynamic>? _selectedLocation;

  /// Haritada dokunulan yer: yerinde küçük bir kart açılır (mekân sayfasından
  /// önceki adım). null: kart kapalı.
  Map<String, dynamic>? _previewLoc;

  /// Haritanın yumuşak kayması / yakınlaşması (kart açılırken ya da bir
  /// kümeye dokununca).
  AnimationController? _cameraAnim;

  // ── Yerler arası geçiş (tek mekân modu, liste verildiyse) ──────────────────
  PageController? _placePager;
  int _placeIndex = 0;

  /// Kaydırma başlamadan önce durulan sayfa (kolay kaydırma eşiği için).
  int _settledPlace = 0;

  /// Kaydırma ipucu uygulama açıkken yalnızca bir kez gösterilir.
  static bool _swipeHintShown = false;

  final Map<int, List<Map<String, dynamic>>> _cityCoordsCache = {};

  bool get _isRouteLoading => _isLoading && widget.routeId != null;

  LatLng get _initialCenter {
    if (widget.singleCoordData != null) {
      return LatLng(
        (widget.singleCoordData!['latitude'] as num).toDouble(),
        (widget.singleCoordData!['longitude'] as num).toDouble(),
      );
    }
    if (globalCityId != null) {
      final name = _cityIdToName(globalCityId!);
      if (name != null && cityNameToCoords.containsKey(name)) {
        return cityNameToCoords[name]!;
      }
    }
    return const LatLng(41.0082, 28.9784);
  }

  double get _initialZoom => widget.singleCoordData != null ? 15.0 : 14.0;

  String? _cityIdToName(int cityId) {
    for (final e in cityNameToId.entries) {
      if (e.value == cityId) return e.key;
    }
    return null;
  }

  int _locId(Map<String, dynamic> l) {
    final v = l['id'];
    if (v is int) return v;
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  void _evictCacheIfStale() {
    if (_cacheTimestamp == null) return;
    if (DateTime.now().difference(_cacheTimestamp!) > _cacheTTL) {
      debugPrint('♻️ Cache TTL doldu, temizleniyor...');
      _clearCache();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _barFadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
      value: 1.0,
    );
    _barFadeAnim =
        CurvedAnimation(parent: _barFadeController, curve: Curves.easeOut);
    _initAsync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Uygulama öne gelince yakındaki mekân hemen denetlenir.
    if (state == AppLifecycleState.resumed) _rangeListener?.checkNow();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _mapReady = false;
    _cameraAnim?.dispose();
    _cameraAnim = null;
    _mapController.dispose();
    _placePager?.dispose();
    _rangeListener?.stop();
    _barFadeController.dispose();
    // FIX: dispose'da setState benzeri atamalar kaldırıldı — widget tree yok
    super.dispose();
  }

  // ── Progress bar ────────────────────────────────────────────────────────────

  void _setProgress(double value) {
    if (!mounted) return;
    setState(() {
      _loadingProgress = value;
      _showLoadingBar = true;
    });
  }

  Future<void> _completeProgress() async {
    if (!mounted) return;
    setState(() => _loadingProgress = 1.0);
    await Future.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    _barFadeController.reverse();
    await Future.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    setState(() => _showLoadingBar = false);
    _barFadeController.value = 1.0;
  }

  // ── Filtre ──────────────────────────────────────────────────────────────────

  List<Map<String, dynamic>> _applyMustSeeFilter(
      List<Map<String, dynamic>> locs) {
    if (!_mustSeeOnly) return locs;
    return locs.where((l) => l['must_see'] == true).toList();
  }

  void _toggleMustSee() {
    setState(() {
      _mustSeeOnly = !_mustSeeOnly;
      _previewLoc = null;
    });
    if (_cachedLocations.isNotEmpty) {
      final result = _buildSplitMarkers(_cachedLocations, _cachedVisitedIds);
      setState(() {
        _markers = result.regular;
        _wishlistMarkers = result.wishlist;
        _cachedMarkers = result.regular;
      });
      _markMarkersBuilt(_currentZoom);
    }
  }

  // ── Marker tap ──────────────────────────────────────────────────────────────

  void _handleMarkerTap(Map<String, dynamic> locationData) {
    debugPrint('>>> created_by: ${locationData['created_by']}');

    final imageUrl = locationData['imageUrl'] as String? ?? '';
    if (imageUrl.isEmpty) {
      final coordId = _locId(locationData);
      if (coordId > 0) {
        fetchcoords
            .fetchCoordImageUrl(
                coordId: coordId, getToken: _apiProvider.getToken)
            .then((data) {
          if (!mounted) return;
          final url = data?['imageUrl'] as String? ?? '';
          if (url.isNotEmpty) {
            locationData['imageUrl'] = url;
            if (_selectedLocation != null &&
                _locId(_selectedLocation!) == coordId) {
              setState(() => _selectedLocation = {...locationData});
            }
          }
        });
      }
    }
    setState(() {
      _selectedLocation = locationData;
      _isSliderVisible = true;
    });
  }

  int _parseCoordId(Map<String, dynamic>? loc) {
    if (loc == null) return 0;
    final v = loc['coord_id'] ?? loc['id'];
    if (v == null) return 0;
    if (v is int) return v;
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  // ── Wishlist ────────────────────────────────────────────────────────────────

  Future<void> _loadWishlistIds() async {
    if (_wishlistLoading) return;
    _wishlistLoading = true;
    try {
      final ids =
          await _apiProvider.fetchWishlistCoordIds(cityId: _activeCityId);
      if (!mounted) return;
      final same = ids.length == _wishlistCoordIds.length &&
          ids.every((id) => _wishlistCoordIds.contains(id));
      if (same) return;
      _store.wishlistIds = ids;
      setState(() => _wishlistCoordIds = ids);
      if (_cachedLocations.isNotEmpty) {
        final result = _buildSplitMarkers(_cachedLocations, _cachedVisitedIds);
        if (mounted)
          setState(() {
            _markers = result.regular;
            _wishlistMarkers = result.wishlist;
            _cachedMarkers = result.regular;
          });
        _markMarkersBuilt(_currentZoom);
      }
    } catch (e) {
      debugPrint('⚠️ _loadWishlistIds: $e');
    } finally {
      _wishlistLoading = false;
    }
  }

  // ── Marker oluşturma ────────────────────────────────────────────────────────

  /// Kameranın şu anki görünür alanı ve zoom'u. Harita henüz hazır değilse son
  /// bilinen alan, o da yoksa başlangıç merkezine göre bir tahmin kullanılır.
  ({GeoBounds bounds, double zoom}) _cameraView() {
    if (_mapReady) {
      try {
        final cam = _mapController.camera;
        final b = cam.visibleBounds;
        return (
          bounds: GeoBounds(
              south: b.south, north: b.north, west: b.west, east: b.east),
          zoom: cam.zoom,
        );
      } catch (_) {
        // controller dispose edilmiş olabilir; aşağıdaki yedeğe düş
      }
    }
    final last = _lastViewBounds;
    if (last != null) return (bounds: last, zoom: _currentZoom);
    final c = _initialCenter;
    return (
      bounds: GeoBounds.fromCenter(
          lat: c.latitude,
          lng: c.longitude,
          zoom: _currentZoom,
          widthPx: 420,
          heightPx: 860),
      zoom: _currentZoom,
    );
  }

  /// Normal (places) modunda: pinler görünür alana göre kümelenir/elenir,
  /// böylece ekranda en fazla birkaç yüz öğe olur. Wishlist ayrı katmanda.
  ({List<Marker> regular, List<Marker> wishlist}) _buildSplitMarkers(
    List<Map<String, dynamic>> locations,
    Set<int> visitedIds,
  ) {
    // Kişiler modunda liste küçük ve hepsi hero: eski yol
    if (_currentMode == MapFilterMode.people) {
      return _buildSplitMarkersLegacy(locations, visitedIds);
    }

    final raw = locations.isNotEmpty ? locations : _cachedLocations;
    if (raw.isEmpty) return (regular: <Marker>[], wishlist: <Marker>[]);

    final view = _cameraView();
    // İstek listesindeki yerler kümelere girmez; her zaman tek tek çizilir.
    final List<Map<String, dynamic>> wishlistLocs = _wishlistCoordIds.isEmpty
        ? const <Map<String, dynamic>>[]
        : _applyMustSeeFilter(raw)
            .where((l) => _wishlistCoordIds.contains(_locId(l)))
            .toList();
    final preview = _previewLoc;
    return _engine.build(
      source: raw,
      mustSeeOnly: _mustSeeOnly,
      excludeIds: _wishlistCoordIds,
      wishlist: wishlistLocs,
      visitedIds: visitedIds,
      view: view.bounds,
      zoom: view.zoom,
      hideId: preview == null ? null : _locId(preview),
      onPlaceTap: _openPreview,
      onClusterTap: _handleClusterTap,
    );
  }

  List<Marker> _createMarkers(
      List<Map<String, dynamic>> locations, Set<int> visitedIds) {
    if (_currentMode == MapFilterMode.people) {
      return _createMarkersLegacy(locations, visitedIds);
    }
    final result = _buildSplitMarkers(locations, visitedIds);
    return [...result.regular, ...result.wishlist];
  }

  // ── Eski yol: sadece kişiler (people) modu için ─────────────────────────────

  ({List<Marker> regular, List<Marker> wishlist}) _buildSplitMarkersLegacy(
    List<Map<String, dynamic>> locations,
    Set<int> visitedIds,
  ) {
    final source = _applyMustSeeFilter(
        locations.isNotEmpty ? locations : _cachedLocations);
    if (source.isEmpty) return (regular: [], wishlist: []);

    if (_wishlistCoordIds.isEmpty) {
      return (
        regular: MarkerHelper.createMarkers(
            source, _cachedLocations, _handleMarkerTap, setState, visitedIds,
            wishlistIds: const {},
            zoom: _currentZoom,
            isPeopleMode: _currentMode == MapFilterMode.people),
        wishlist: [],
      );
    }

    final regularLocs =
        source.where((l) => !_wishlistCoordIds.contains(_locId(l))).toList();
    final wishlistLocs =
        source.where((l) => _wishlistCoordIds.contains(_locId(l))).toList();

    return (
      regular: MarkerHelper.createMarkers(
          regularLocs, _cachedLocations, _handleMarkerTap, setState, visitedIds,
          wishlistIds: const {},
          zoom: _currentZoom,
          isPeopleMode: _currentMode == MapFilterMode.people),
      wishlist: wishlistLocs.isEmpty
          ? []
          : MarkerHelper.createMarkers(wishlistLocs, _cachedLocations,
              _handleMarkerTap, setState, visitedIds,
              wishlistIds: _wishlistCoordIds,
              zoom: _currentZoom,
              isPeopleMode: _currentMode == MapFilterMode.people,
              forceVisible: true),
    );
  }

  List<Marker> _createMarkersLegacy(
      List<Map<String, dynamic>> locations, Set<int> visitedIds) {
    final source = _applyMustSeeFilter(
        locations.isNotEmpty ? locations : _cachedLocations);
    return MarkerHelper.createMarkers(
        source, _cachedLocations, _handleMarkerTap, setState, visitedIds,
        wishlistIds: _wishlistCoordIds,
        zoom: _currentZoom,
        isPeopleMode: _currentMode == MapFilterMode.people);
  }

  // ── Snackbar ────────────────────────────────────────────────────────────────

  void _showRetrySnackbar() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: const Text('Konumlar yüklenemedi'),
      duration: const Duration(seconds: 6),
      action: SnackBarAction(
        label: 'Tekrar Dene',
        onPressed: () async {
          if (!mounted) return;
          setState(() {
            _isLoading = true;
            _isPinsLoaded = false;
          });
          _setProgress(0.10);
          await _doFetchCoords(isPinsLoaded: false);
        },
      ),
    ));
  }

  // ── Init ────────────────────────────────────────────────────────────────────

  Future<void> _initAsync() async {
    if (widget.singleCoordData != null) {
      setState(() => _isLoading = true);
      await _initSingleCoord();
      return;
    }
    if (widget.routeId != null) {
      setState(() => _isLoading = true);
      // Wishlist yalnızca pinlerdeki kalp işareti için: en fazla 2 sn beklenir,
      // rota açılışı onu beklemez (eskiden önce o tamamlanıyordu, 15 sn'ye kadar).
      await Future.wait([
        _loadWishlistIds()
            .timeout(const Duration(seconds: 2), onTimeout: () {}),
        CustomMarkers.loadIcons(),
      ]);
      await _loadRoute();
      _checkLocationPermissionSilent();
      return;
    }

    _evictCacheIfStale();

    _setProgress(0.10);
    final bool permissionGranted = await _checkLocationPermission();
    _setProgress(0.30);

    if (_store.isReady &&
        _store.loadedCityId == _activeCityId &&
        _cachedLocations.isNotEmpty) {
      // FIX: hızlı path'te de ikonlar yükleniyor — bellekten silinmiş olabilir
      await CustomMarkers.loadIcons();
      _wishlistCoordIds = _store.wishlistIds;
      _cachedVisitedIds = _store.visitedIds;
      final result = _buildSplitMarkers(_cachedLocations, _cachedVisitedIds);
      if (mounted)
        setState(() {
          _markers = result.regular;
          _wishlistMarkers = result.wishlist;
          _isLoading = false;
          _isPinsLoaded = true;
        });
      if (_rangeLocations.isEmpty)
        _rangeLocations = List.from(_cachedLocations);
      _loadWishlistIds();
      _startRangeListener();
      await _completeProgress();
      debugPrint('⚡ Anında render: ${_cachedLocations.length} coord');
      return;
    }

    await CustomMarkers.loadIcons();
    _setProgress(0.50);
    await _doFetchCoords(isPinsLoaded: false);

    if (widget.coordId != null) {
      Future.delayed(const Duration(milliseconds: 300), () {
        if (!mounted) return;
        final loc = _cachedLocations
            .where((l) => l['id'] == widget.coordId)
            .firstOrNull;
        if (loc != null) _handleMarkerTap(loc);
      });
    }
    if (permissionGranted) _startRangeListener();
  }

  // ── Rota yükleme ────────────────────────────────────────────────────────────

  Future<void> _loadRoute() async {
    await loadRoute(
      routeId: widget.routeId!,
      googleMapController: null,
      apiProvider: _apiProvider,
      wishlistIds: _wishlistCoordIds,
      onRouteLoaded: (routeCoords, orderedCoords, walkPoly, carPoly, markers,
          routeName, creatorPfpUrl, creatorNickname) {
        if (!mounted) return;
        setState(() {
          _walkPolylines = List<Polyline>.from(walkPoly);
          _carPolylines = List<Polyline>.from(carPoly);
          _polylines = _isWalking ? _walkPolylines : _carPolylines;
          _routeMarkers = List<Marker>.from(markers);
          _orderedCoords = orderedCoords;
          routeCoordinates = routeCoords;
          _isRouteVisible = true;
          _isLoading = false;
          _routeName = routeName;
          _creatorPfpUrl = creatorPfpUrl;
          _creatorNickname = creatorNickname;
        });
        if (routeCoords.isNotEmpty) _fitBounds(routeCoords);
      },
      onError: () {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Rota yüklenirken hata oluştu")));
        setState(() => _isLoading = false);
      },
      onMarkerClick: _handleMarkerTap,
    );
  }

  // ── Coord fetch ─────────────────────────────────────────────────────────────

  Future<void> _doFetchCoords({required bool isPinsLoaded}) async {
    if (_isFetchingCoords) return;
    _isFetchingCoords = true;
    try {
      await fetchcoords.fetchCoords(
        mapController: null,
        isPinsLoaded: isPinsLoaded,
        cityCoordsCache: _cityCoordsCache,
        getToken: _apiProvider.getToken,
        createMarkers: _createMarkers,
        onMarkersFetched: (markers, locations, visitedIds) async {
          if (!mounted) return;

          if (_isRouteVisible) return;

          if (locations.isEmpty && markers.isEmpty) {
            debugPrint('⚠️ onMarkersFetched: boş — mevcut cache korunuyor');
            setState(() {
              _isLoading = false;
              _isPinsLoaded = false;
            });
            _showRetrySnackbar();
            return;
          }

          _store.loadedCityId = _activeCityId;
          _store.addLocations(locations);
          _store.visitedIds = visitedIds;

          _setProgress(0.90);
          _cacheTimestamp = DateTime.now();

          setState(() {
            _markers = markers;
            _wishlistMarkers = [];
            _cachedMarkers = markers;
            _cachedLocations = locations;
            _cachedVisitedIds = visitedIds;
          });

          _markMarkersBuilt(_currentZoom);
          _rangeLocations = List.from(locations);
          // FIX: range listener çift tetik kaldırıldı —
          // _initAsync zaten permission sonrası başlatıyor
          _loadWishlistIds();
        },
        markPinsLoaded: () {
          if (!mounted) return;
          if (_cachedLocations.isNotEmpty) {
            setState(() {
              _isLoading = false;
              _isPinsLoaded = true;
            });
          }
          _completeProgress();
        },
      );
    } finally {
      _isFetchingCoords = false;
    }
  }

  // ── Konum izni ──────────────────────────────────────────────────────────────

  Future<bool> _checkLocationPermission() async {
    final status = await Permission.location.request();
    if (status.isGranted) {
      await _handleCityDetection();
      return true;
    }
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Konum izni verilmedi. Uygulama tam çalışmayabilir.")));
    return false;
  }

  Future<void> _checkLocationPermissionSilent() async {
    final status = await Permission.location.status;
    if (status.isGranted) await _handleCityDetection();
  }

  // ── Şehir tespiti ───────────────────────────────────────────────────────────

  static Future<void>? _cityDetectionFuture;

  Future<void> _handleCityDetection() async {
    if (globalCityId != null) return;
    if (_cityDetectionFuture != null) {
      await _cityDetectionFuture;
      if (globalCityId != null) await _afterCityDetected(globalCityId!);
      return;
    }
    _cityDetectionFuture = _doCityDetection();
    try {
      await _cityDetectionFuture!;
    } finally {
      _cityDetectionFuture = null;
    }
  }

  Future<void> _doCityDetection() async {
    try {
      final detected = await CityDetectionService.detect();
      if (detected != null) {
        debugPrint('✅ map.dart city detection: $detected');
        await _afterCityDetected(detected);
      } else {
        debugPrint('⚠️ map.dart city detection: cityId tespit edilemedi');
      }
    } catch (e) {
      debugPrint('⚠️ map.dart city detection: $e');
    }
  }

  Future<void> _afterCityDetected(int cityId) async {
    final cityName = _cityIdToName(cityId);
    if (cityName != null && cityNameToCoords.containsKey(cityName)) {
      Future.microtask(() {
        if (mounted) _mapController.move(cityNameToCoords[cityName]!, 13.0);
      });
      if (mounted) await _doFetchCoords(isPinsLoaded: false);
    }
  }

  // ── Range listener ──────────────────────────────────────────────────────────

  void _startRangeListener() {
    // Yükleme sürerken sekmeden çıkılırsa ekran kapanmış olur: context yok,
    // dinleyici başlatılırsa GPS de boşuna çalışmaya devam eder.
    if (!mounted) return;
    _rangeListener?.stop();
    final locs =
        _rangeLocations.isNotEmpty ? _rangeLocations : _cachedLocations;
    if (locs.isEmpty) {
      debugPrint('⚠️ _startRangeListener: locations boş, başlatılamadı');
      return;
    }
    _rangeListener = CoordRangeListener(
      locations: locs,
      context: context,
      userCoordIds: _userCoordIds,
      onUserNearCoordinate: (coordId, ctx) async {
        await _apiProvider.markVisited(coordId: coordId);
        if (!mounted) return;
        final newVisited = {..._cachedVisitedIds, coordId};
        _store.visitedIds = newVisited;
        final result = _buildSplitMarkers(_cachedLocations, newVisited);
        if (!mounted) return;
        setState(() {
          _markers = result.regular;
          _wishlistMarkers = result.wishlist;
          _cachedMarkers = result.regular;
          _cachedVisitedIds = newVisited;
        });
      },
    );
    _rangeListener!.start();
    // Sekmeye girildiğinde de ilk konum beklenmeden bir kez denetlenir.
    _rangeListener!.checkNow();
  }

  // ── Single coord modu ───────────────────────────────────────────────────────

  Future<void> _initSingleCoord() async {
    await CustomMarkers.loadIcons();
    if (!mounted) return;
    final data = widget.singleCoordData!;
    final typeId = data['type_id'] is int ? data['type_id'] as int : 1;
    final lat = (data['latitude'] as num).toDouble();
    final lng = (data['longitude'] as num).toDouble();

    final marker = Marker(
      point: LatLng(lat, lng),
      width: 76,
      height: 76,
      alignment: Alignment.center,
      child: GestureDetector(
        onTap: () => _handleMarkerTap(data),
        child: MicroMarkerPainter.get(
            CoordStatus.unvisited, MarkerTier.featured,
            typeId: typeId, score: 60),
      ),
    );

    if (!mounted) return;
    final list = widget.singleCoordList;
    if (list != null && list.length > 1 && _placePager == null) {
      final at = list.indexWhere((c) => '${c['id']}' == '${data['id']}');
      if (at >= 0) {
        _placeIndex = at;
        _settledPlace = at;
        _placePager = PageController(initialPage: at);
      }
    }
    setState(() {
      _markers = [marker];
      _wishlistMarkers = [];
      _isLoading = false;
      _selectedLocation = _placePager != null ? list![_placeIndex] : data;
      _isSliderVisible = true;
    });
    _nudgeSwipeHint();
    Future.delayed(const Duration(milliseconds: 400),
        () => _mapController.move(LatLng(lat, lng), 15));
    _loadWishlistIds();
  }

  /// İlk açılışta sayfayı azıcık yana çekip bırakır: sıradaki yerin kenarı
  /// görünür, kaydırılabildiği anlaşılır.
  Future<void> _nudgeSwipeHint() async {
    final pager = _placePager;
    final list = widget.singleCoordList;
    if (pager == null || list == null || _swipeHintShown) return;
    if (_placeIndex >= list.length - 1) return;
    _swipeHintShown = true;
    await Future.delayed(const Duration(milliseconds: 1100));
    if (!mounted || !pager.hasClients || pager.page != _placeIndex) return;
    final base = pager.offset;
    await pager.animateTo(base + 84,
        duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
    await Future.delayed(const Duration(milliseconds: 380));
    if (!mounted || !pager.hasClients) return;
    await pager.animateTo(base,
        duration: const Duration(milliseconds: 480), curve: Curves.easeInOutCubic);
  }

  void _goToPlace(int index) {
    final pager = _placePager;
    if (pager == null || !pager.hasClients) return;
    pager.animateToPage(index,
        duration: const Duration(milliseconds: 340), curve: Curves.easeOutCubic);
  }

  void _onPlacePageChanged(int index) {
    final loc = widget.singleCoordList![index];
    setState(() {
      _placeIndex = index;
      _selectedLocation = loc;
    });
    final lat = (loc['latitude'] as num?)?.toDouble();
    final lng = (loc['longitude'] as num?)?.toDouble();
    if (lat != null && lng != null && _mapReady) {
      _mapController.move(LatLng(lat, lng), 15);
    }
  }

  /// Mekân sayfası. [index] verilirse listenin o sırasındaki yer içindir.
  Widget _buildPlaceSlider(Map<String, dynamic> loc,
      {required bool isSingleMode, int? index}) {
    final list = widget.singleCoordList;
    final id = _parseCoordId(loc);
    final hasNext = index != null && index < list!.length - 1;
    return SliderWidget(
      key: index != null ? ValueKey('place-$id') : null,
      isOpen: _isSliderVisible,
      coordId: id,
      title: loc['name'] ?? "Bilinmeyen Konum",
      imageUrl: loc['imageUrl'] ?? '',
      initialIsWishlisted: _wishlistCoordIds.contains(id),
      createdBy: loc['created_by'] as String?,
      cityId: (loc['city_id'] as int?) ?? _activeCityId,
      isInRange: () => _rangeListener?.activeMarkers.contains(id) ?? false,
      latitude: (loc['latitude'] as num?)?.toDouble(),
      longitude: (loc['longitude'] as num?)?.toDouble(),
      pageLabel: index != null ? '${index + 1} / ${list!.length}' : null,
      onPrev: index != null && index > 0 ? () => _goToPlace(index - 1) : null,
      onNext: hasNext ? () => _goToPlace(index + 1) : null,
      nextPlace: hasNext ? list[index + 1] : null,
      // Tek mekân modunda sayfanın arkasında gösterilecek ayrı bir harita
      // yok: geri tuşu doğrudan gelinen sayfaya döner (ikinci tuş olmasın).
      onClose: isSingleMode
          ? () => Navigator.of(context).maybePop()
          : () => setState(() {
                _isSliderVisible = false;
                _selectedLocation = null;
              }),
      onShareActivity:
          (isSingleMode || _isRouteVisible) ? null : _onShareActivityPressed,
    );
  }

  // ── Camera ──────────────────────────────────────────────────────────────────

  /// Kamera değişti. [full]: hareket bitti (tam kontrol); false: hareket sürüyor
  /// (sadece ucuz kontrol; küme seviyesi değişti veya görünür alan hazırlanan
  /// bölgenin dışına çıktıysa yeniden hesaplanır).
  void _onCameraChanged(MapCamera camera, {required bool full}) {
    final b = camera.visibleBounds;
    final view =
        GeoBounds(south: b.south, north: b.north, west: b.west, east: b.east);
    _lastViewBounds = view;
    _currentZoom = camera.zoom;

    if (!mounted) return;
    if (_isRouteVisible || widget.singleCoordData != null) return;
    if (_currentMode == MapFilterMode.people) return;
    if (_cachedLocations.isEmpty) return;
    if (!_markersNeedRebuild(camera.zoom, view, full: full)) return;

    final result = _buildSplitMarkers(_cachedLocations, _cachedVisitedIds);
    _markMarkersBuilt(camera.zoom);
    setState(() {
      _markers = result.regular;
      _wishlistMarkers = result.wishlist;
      _cachedMarkers = result.regular;
    });
  }

  /// Kümeye dokununca harita o kümeye yumuşakça yakınlaşır.
  void _handleClusterTap(ClusterItem c) {
    if (!_mapReady) return;
    if (_previewLoc != null) _closePreview();
    _engine.pinPhotoOf(c);
    final camera = _mapController.camera;
    final tiny = (c.maxLat - c.minLat).abs() < 1e-5 &&
        (c.maxLng - c.minLng).abs() < 1e-5;
    if (tiny) {
      _animateCamera(
          LatLng(c.lat, c.lng), math.min(18.0, camera.zoom + 2.0),
          ms: 420);
      return;
    }
    final fitted = CameraFit.bounds(
      bounds:
          LatLngBounds(LatLng(c.minLat, c.minLng), LatLng(c.maxLat, c.maxLng)),
      padding: const EdgeInsets.all(64),
      maxZoom: 18,
    ).fit(camera);
    final target = math.min(18.0, math.max(fitted.zoom, camera.zoom + 1.0));
    _animateCamera(fitted.center, target, ms: 420);
  }

  void _stopCameraAnim() {
    final c = _cameraAnim;
    if (c == null) return;
    _cameraAnim = null;
    c.dispose();
  }

  /// Kamerayı [center] / [zoom]'a yumuşakça götürür. Kullanıcı haritayı
  /// kendisi oynatırsa hareket bırakılır.
  void _animateCamera(LatLng center, double zoom, {int ms = 380}) {
    if (!_mapReady || !mounted) return;
    _stopCameraAnim();
    final cam = _mapController.camera;
    final from = cam.center;
    final fromZoom = cam.zoom;
    final c = AnimationController(
        vsync: this, duration: Duration(milliseconds: ms));
    _cameraAnim = c;
    final curve = CurvedAnimation(parent: c, curve: Curves.easeInOutCubic);
    c.addListener(() {
      if (!identical(_cameraAnim, c) || !_mapReady) return;
      final t = curve.value;
      _mapController.move(
        LatLng(
          from.latitude + (center.latitude - from.latitude) * t,
          from.longitude + (center.longitude - from.longitude) * t,
        ),
        fromZoom + (zoom - fromZoom) * t,
      );
    });
    c.forward().whenCompleteOrCancel(() {
      if (!identical(_cameraAnim, c)) return;
      _cameraAnim = null;
      c.dispose();
      if (mounted && _mapReady) {
        _onCameraChanged(_mapController.camera, full: true);
      }
    });
  }

  // ── Önizleme kartı ──────────────────────────────────────────────────────────

  /// Haritada bir yere dokunuldu: yerinde küçük kart açılır. Mekân sayfası
  /// zaten açıksa doğrudan o yere geçilir.
  void _openPreview(Map<String, dynamic> loc) {
    if (_isSliderVisible) {
      _handleMarkerTap(loc);
      return;
    }
    final prev = _previewLoc;
    if (prev != null && _locId(prev) == _locId(loc)) return;
    HapticFeedback.selectionClick();
    setState(() => _previewLoc = loc);
    _refreshPlaceMarkers();
    _fitPreview();
  }

  void _closePreview() {
    if (_previewLoc == null) return;
    setState(() => _previewLoc = null);
    _refreshPlaceMarkers();
  }

  /// Kartın gösterdiği yer ekranın dışına çıktıysa kartı kapatır.
  void _closePreviewIfOffscreen(MapCamera camera) {
    final loc = _previewLoc;
    if (loc == null) return;
    final lat = _asDouble(loc['latitude']);
    final lng = _asDouble(loc['longitude']);
    if (lat == null || lng == null) return;
    final p = camera.latLngToScreenOffset(LatLng(lat, lng));
    final size = camera.nonRotatedSize;
    const double m = 12;
    if (p.dx < -m ||
        p.dy < -m ||
        p.dx > size.width + m ||
        p.dy > size.height + m) {
      _closePreview();
    }
  }

  /// Karttan mekân sayfasına geçiş.
  void _openPlaceFromPreview() {
    final loc = _previewLoc;
    if (loc == null) return;
    _closePreview();
    _handleMarkerTap(loc);
  }

  /// İşaretleri şimdiki kameraya göre yeniden üretir (seçim ya da istek
  /// listesi değişince).
  void _refreshPlaceMarkers() {
    if (!mounted || _cachedLocations.isEmpty) return;
    if (_currentMode != MapFilterMode.places) return;
    if (_isRouteVisible || widget.singleCoordData != null) return;
    final result = _buildSplitMarkers(_cachedLocations, _cachedVisitedIds);
    setState(() {
      _markers = result.regular;
      _wishlistMarkers = result.wishlist;
      _cachedMarkers = result.regular;
    });
    _markMarkersBuilt(_currentZoom);
  }

  static double? _asDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  /// Kartta gösterilecek bilgiler; kart kapalıysa null.
  PlacePreviewData? _previewData() {
    final loc = _previewLoc;
    if (loc == null) return null;
    final lat = _asDouble(loc['latitude']);
    final lng = _asDouble(loc['longitude']);
    if (lat == null || lng == null) return null;
    final id = _locId(loc);

    String? distance;
    final pos = CurrentLocationLayer.lastPosition;
    if (pos != null) {
      final m =
          Geolocator.distanceBetween(pos.latitude, pos.longitude, lat, lng);
      if (m < 60) {
        distance = 'Buradasın';
      } else if (m < 1000) {
        distance = '${(m / 10).round() * 10} m uzakta';
      } else if (m < 100000) {
        distance =
            '${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')} km uzakta';
      } else {
        distance = '${(m / 1000).round()} km uzakta';
      }
    }

    final type = loc['type_id'];
    return PlacePreviewData(
      id: id,
      point: LatLng(lat, lng),
      name: (loc['name'] ?? 'Bilinmeyen Konum').toString(),
      imageUrl: (loc['imageUrl'] ?? '').toString(),
      typeId: type is int ? type : (int.tryParse('$type') ?? 1),
      mustSee: loc['must_see'] == true,
      visited: _cachedVisitedIds.contains(id),
      wished: _wishlistCoordIds.contains(id),
      distance: distance,
    );
  }

  /// Kart haritaya sığmıyorsa harita, sığacağı kadar (en az miktarda) kayar.
  void _fitPreview() {
    if (!_mapReady) return;
    final data = _previewData();
    if (data == null) return;
    final cam = _mapController.camera;
    final size = cam.nonRotatedSize;
    final p = cam.latLngToScreenOffset(data.point);

    const side = PlacePreviewCard.width / 2 + 8;
    // Üstte "Görülmesi gerekenler" düğmesi var: kart onun altında kalsın.
    final double minY = math.min(
        PlacePreviewCard.maxHeightFor(data) + PlacePreviewCard.anchorGap + 58,
        size.height - 40);
    double maxY = size.height - 34;
    final double x = size.width <= side * 2
        ? size.width / 2
        : p.dx.clamp(side, size.width - side).toDouble();
    // Sağ alttaki düğmelerin (konum, paylaş) arkasında kalmasın.
    if (x + PlacePreviewCard.width / 2 > size.width - 78) {
      maxY = size.height - 146;
    }
    if (maxY < minY) maxY = minY;
    final double y = p.dy.clamp(minY, maxY).toDouble();

    final shift = Offset(x - p.dx, y - p.dy);
    if (shift.distance < 3) return;
    final target = cam.screenOffsetToLatLng(
        Offset(size.width / 2 - shift.dx, size.height / 2 - shift.dy));
    _animateCamera(target, cam.zoom, ms: 340);
  }

  /// Karttaki kalp: yeri "Keşke orada olsam" listesine ekler / çıkarır.
  Future<void> _togglePreviewWish() async {
    final loc = _previewLoc;
    if (loc == null) return;
    if (!requireAccount(context)) return;
    final id = _locId(loc);
    if (id <= 0) return;
    final before = _wishlistCoordIds.contains(id);

    void apply(bool wished) {
      final next = <int>{..._wishlistCoordIds};
      if (wished) {
        next.add(id);
      } else {
        next.remove(id);
      }
      _store.wishlistIds = next;
      setState(() => _wishlistCoordIds = next);
      _refreshPlaceMarkers();
    }

    HapticFeedback.lightImpact();
    // Kalp hemen değişir; sunucu aksini söylerse geri alınır.
    apply(!before);
    final result = await _apiProvider.toggleWishlist(id);
    if (!mounted) return;
    final now = result ?? before;
    if (now != !before) apply(now);
  }

  // ── Şehir seçimi ────────────────────────────────────────────────────────────

  Future<void> _onCitySelected(int cityId, String cityName) async {
    final coords = cityNameToCoords[cityName];
    _stopCameraAnim();
    if (coords != null) _mapController.move(coords, 13.0);
    if (!mounted) return;

    globalCityId = cityId;
    _cityCoordsCache.remove(cityId);
    cachedCityIds.remove(cityId);
    _store.clearForCity(cityId);
    _clearCache();
    CityDetectionService.clearCache();

    setState(() {
      _isLoading = true;
      _isPinsLoaded = false;
      _currentMode = MapFilterMode.places;
      _mustSeeOnly = false;
      _markers = <Marker>[];
      _wishlistMarkers = [];
      _wishlistCoordIds = {};
      _isSliderVisible = false;
      _selectedLocation = null;
      _previewLoc = null;
    });

    _setProgress(0.10);
    await CustomMarkers.loadIcons();
    _setProgress(0.40);
    await _doFetchCoords(isPinsLoaded: false);
  }

  // ── Kategori filtresi ───────────────────────────────────────────────────────

  Future<void> _onCategorySelectionChanged(Set<int> newSelectedIds) async {
    if (!mounted) return;
    final prev = _store.lastSelectedCategoryIds;
    final added = newSelectedIds.difference(prev);
    final removed = prev.difference(newSelectedIds);
    if (added.isEmpty && removed.isEmpty) return;

    _previewLoc = null;
    _store.lastSelectedCategoryIds = newSelectedIds;

    if (added.isEmpty) {
      final filtered = _store.filteredLocations(newSelectedIds);
      _cachedLocations = filtered;
      final result = _buildSplitMarkers(filtered, _cachedVisitedIds);
      setState(() {
        _markers = result.regular;
        _wishlistMarkers = result.wishlist;
        _cachedMarkers = result.regular;
      });
      return;
    }

    final missingTypeIds = _store.missingTypeIds(added);
    if (missingTypeIds.isEmpty) {
      final filtered = _store.filteredLocations(newSelectedIds);
      _cachedLocations = filtered;
      final result = _buildSplitMarkers(filtered, _cachedVisitedIds);
      setState(() {
        _markers = result.regular;
        _wishlistMarkers = result.wishlist;
        _cachedMarkers = result.regular;
      });
      return;
    }

    setState(() => _isLoading = true);
    try {
      final newLocations = await fetchcoords.fetchCoordsByTypeIds(
        cityId: _activeCityId,
        typeIds: missingTypeIds,
        getToken: _apiProvider.getToken,
      );
      if (!mounted) return;
      _store.addLocations(newLocations);
      final filtered = _store.filteredLocations(newSelectedIds);
      _cachedLocations = filtered;
      final result = _buildSplitMarkers(filtered, _cachedVisitedIds);
      setState(() {
        _markers = result.regular;
        _wishlistMarkers = result.wishlist;
        _cachedMarkers = result.regular;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('❌ Incremental fetch: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _refetchCoords() async {
    if (!mounted) return;
    final int cityId = _activeCityId;
    _cityCoordsCache.remove(cityId);
    cachedCityIds.remove(cityId);
    await fetchcoords.clearCoordsCache(cityId);
    _store.clearForCity(cityId);
    _clearCache();
    setState(() {
      _markers = <Marker>[];
      _wishlistMarkers = [];
      _cachedMarkers = <Marker>[];
      _cachedLocations = <Map<String, dynamic>>[];
      _wishlistCoordIds = {};
      _isPinsLoaded = false;
      _isLoading = true;
    });
    _setProgress(0.10);
    await _doFetchCoords(isPinsLoaded: false);
  }

  void _clearCache() {
    _engine.reset();
    _cachedMarkers = <Marker>[];
    _cachedLocations = <Map<String, dynamic>>[];
    _cachedVisitedIds = {};
    _rangeLocations = [];
    _cacheTimestamp = null;
  }

  // ── Mod değişimi ────────────────────────────────────────────────────────────

  Future<void> _onModeChanged(MapFilterMode mode) async {
    if (_currentMode == mode || !mounted) return;
    _engine.reset();
    setState(() {
      _currentMode = mode;
      _previewLoc = null;
      _markers = <Marker>[];
      _wishlistMarkers = [];
      _cachedMarkers = <Marker>[];
      _cachedLocations = <Map<String, dynamic>>[];
      _isPinsLoaded = false;
      _isLoading = true;
    });
    await Future.delayed(const Duration(milliseconds: 50));
    if (mode == MapFilterMode.people) {
      await fetchcoords.fetchPeopleCoords(
        mapController: null,
        cityCoordsCache: _cityCoordsCache,
        getToken: _apiProvider.getToken,
        createMarkers: _createMarkers,
        onMarkersFetched: (markers, locations, visitedIds) async {
          if (!mounted) return;
          setState(() {
            _markers = markers;
            _wishlistMarkers = [];
            _cachedMarkers = markers;
            _cachedLocations = locations;
            _cachedVisitedIds = visitedIds;
          });
          _loadWishlistIds();
        },
        markPinsLoaded: () {
          if (!mounted) return;
          setState(() {
            _isLoading = false;
            _isPinsLoaded = true;
          });
        },
      );
    } else {
      // Şehrin yerleri bellekteyse yeniden indirme: bellekteki liste, o an
      // seçili kategorilerle süzülür (yeniden indirme, açılıştaki eski
      // süzmeyi geri getiriyordu).
      if (_store.isReady && _store.loadedCityId == _activeCityId) {
        await CustomMarkers.loadIcons();
        if (!mounted || _currentMode != MapFilterMode.places) return;
        _wishlistCoordIds = _store.wishlistIds;
        _cachedVisitedIds = _store.visitedIds;
        final filtered =
            _store.filteredLocations(_store.lastSelectedCategoryIds);
        _cachedLocations = filtered;
        final result = _buildSplitMarkers(filtered, _cachedVisitedIds);
        setState(() {
          _markers = result.regular;
          _wishlistMarkers = result.wishlist;
          _cachedMarkers = result.regular;
          _isLoading = false;
          _isPinsLoaded = true;
        });
        _rangeLocations = List.from(filtered);
        _startRangeListener();
        return;
      }
      await _doFetchCoords(isPinsLoaded: false);
    }
  }

  // ── Seyahat modu ────────────────────────────────────────────────────────────

  Future<void> _toggleTravelMode() async {
    if (!_isRouteVisible) return;
    setState(() {
      _isWalking = !_isWalking;
      _polylines = _isWalking ? _walkPolylines : _carPolylines;
    });
  }

  // ── Bounds fit ──────────────────────────────────────────────────────────────

  void _fitBounds(List<LatLng> pts) {
    if (pts.isEmpty) return;
    final screenH = MediaQuery.of(context).size.height;
    double minLat = pts[0].latitude, maxLat = pts[0].latitude;
    double minLng = pts[0].longitude, maxLng = pts[0].longitude;
    for (final p in pts) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    _mapController.fitCamera(CameraFit.bounds(
      bounds:
          LatLngBounds(LatLng(minLat - 0.004, minLng), LatLng(maxLat, maxLng)),
      padding:
          EdgeInsets.only(left: 48, right: 48, top: 56, bottom: screenH * 0.50),
    ));
  }

  // ── Aktivite paylaş ─────────────────────────────────────────────────────────

  Future<void> _onShareActivityPressed() async {
    if (!mounted) return;
    if (!requireAccount(context,
        reason: 'Paylaşım yapmak ve bu mekânda iz bırakmak için '
            'ücretsiz hesap oluştur.')) {
      return;
    }

    final activeIds = _rangeListener?.activeMarkers ?? {};
    final locsToSearch =
        _rangeLocations.isNotEmpty ? _rangeLocations : _cachedLocations;

    // Kapsam alanındaki id'leri NearbyCoord listesine dönüştür
    final inRangeCoords = activeIds
        .map((id) => locsToSearch.where((l) => _locId(l) == id).firstOrNull)
        .whereType<Map<String, dynamic>>()
        .map((l) => NearbyCoord(
              id: _locId(l),
              name: l['name'] as String? ?? '',
              imageUrl: l['imageUrl'] as String? ?? '',
              latitude: (l['latitude'] as num).toDouble(),
              longitude: (l['longitude'] as num).toDouble(),
            ))
        .toList();

    // Kapsam dışı ama haritada seçili konum varsa → tek elemanlı liste (postToCoord modu)
    if (inRangeCoords.isEmpty && _selectedLocation != null) {
      final sel = _selectedLocation!;
      final coord = NearbyCoord(
        id: _locId(sel),
        name: sel['name'] as String? ?? '',
        imageUrl: sel['imageUrl'] as String? ?? '',
        latitude: (sel['latitude'] as num).toDouble(),
        longitude: (sel['longitude'] as num).toDouble(),
      );
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ShareActivityScreen(inRangeCoords: [coord]),
        ),
      );
      return;
    }

    // Kapsam alanındaki konumları geçir (boşsa → createNew modu)
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ShareActivityScreen(inRangeCoords: inRangeCoords),
      ),
    );
  }

  // ── Konumuma git ────────────────────────────────────────────────────────────

  String? _inCityKey;
  bool _inCity = false;

  /// Kullanıcı, haritada bakılan şehrin içinde mi? Şehir merkezine ya da o
  /// şehrin herhangi bir mekânına 30 km'den yakınsa evet (il sınırı verisi
  /// yok; Alanya gibi merkeze uzak ilçeler mekânlar sayesinde kapsanır).
  bool _userInShownCity(Position? pos) {
    if (pos == null) return false;
    final places =
        _rangeLocations.isNotEmpty ? _rangeLocations : _cachedLocations;
    final key = '$_activeCityId|${places.length}|'
        '${pos.latitude.toStringAsFixed(2)},${pos.longitude.toStringAsFixed(2)}';
    if (key == _inCityKey) return _inCity;
    _inCityKey = key;
    const limitKm = 30.0;
    final kmPerLng = 111.32 * math.cos(pos.latitude * math.pi / 180);
    bool near(double lat, double lng) {
      final dy = (lat - pos.latitude) * 110.57;
      final dx = (lng - pos.longitude) * kmPerLng;
      return dx * dx + dy * dy <= limitKm * limitKm;
    }

    final c = getCoordsFromGlobalCityId(_activeCityId);
    var inside = near(c.latitude, c.longitude);
    if (!inside) {
      for (final p in places) {
        final lat = _asDouble(p['latitude']);
        final lng = _asDouble(p['longitude']);
        if (lat != null && lng != null && near(lat, lng)) {
          inside = true;
          break;
        }
      }
    }
    return _inCity = inside;
  }

  Future<void> _goToMyLocation() async {
    // Haritadaki konum noktası zaten biliniyorsa beklemeden oraya git,
    // ardından taze konumla düzelt.
    final known = CurrentLocationLayer.lastPosition;
    if (known != null && _mapReady) {
      _mapController.move(LatLng(known.latitude, known.longitude), 15);
    }
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(const Duration(seconds: 8));
      _mapController.move(LatLng(pos.latitude, pos.longitude), 15);
    } catch (_) {}
  }

  // ── Üstte yüzen tuşlar ───────────────────────────────────────────────────────

  Widget _buildTopControls() {
    final placesMode = _currentMode == MapFilterMode.places;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: DecoratedBox(
        // Durum çubuğu ve tuşlar haritanın üstünde okunsun diye beyaz geçiş.
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xF2FFFFFF), Color(0x00FFFFFF)],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: _citySearchOpen
                    ? CitySearchBar(
                        onCitySelected: (id, name) {
                          FocusManager.instance.primaryFocus?.unfocus();
                          setState(() => _citySearchOpen = false);
                          _onCitySelected(id, name);
                        },
                        onClose: () {
                          FocusManager.instance.primaryFocus?.unfocus();
                          setState(() => _citySearchOpen = false);
                        },
                      )
                    : Row(children: [
                        Expanded(
                          child: MapCityPill(
                            name: cityDisplayName(_activeCityId) ?? 'Şehir seç',
                            onTap: () => setState(() {
                              _citySearchOpen = true;
                              _categoryOpen = false;
                            }),
                          ),
                        ),
                        const SizedBox(width: 8),
                        MapModeToggle(
                            mode: _currentMode, onSelect: _onModeChanged),
                      ]),
              ),
              if (placesMode && !_citySearchOpen)
                MapCategoryBar(
                  open: _categoryOpen,
                  onOpenChanged: (v) => setState(() => _categoryOpen = v),
                  trailing: _isPinsLoaded
                      ? _MustSeeToggle(
                          active: _mustSeeOnly, onToggle: _toggleMustSee)
                      : null,
                  onSelectionChanged: _onCategorySelectionChanged,
                )
              else
                const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bool isSingleMode = widget.singleCoordData != null;
    final bool hideFilterUI = _isRouteLoading;
    // Olağan harita: üst çubuk yok; harita ekranın tepesine kadar uzanır ve
    // tuşlar üstünde yüzer.
    final bool floatingTop = !_isRouteVisible && !isSingleMode && !hideFilterUI;

    return Scaffold(
      // Rota açıkken harita en üste kadar uzanır; geri tuşu haritanın
      // üstünde yüzer.
      extendBodyBehindAppBar: _isRouteVisible,
      // Tek mekân modunda sayfa ekranı kaplar ve kendi geri tuşu vardır;
      // üstte ikinci bir geri tuşu taşıyan çubuk çizilmez.
      appBar: ((isSingleMode && _isSliderVisible) || floatingTop)
          ? null
          : AppBar(
              centerTitle: false,
              backgroundColor: _isRouteVisible ? Colors.transparent : null,
              surfaceTintColor: _isRouteVisible ? Colors.transparent : null,
              elevation: _isRouteVisible ? 0 : null,
              scrolledUnderElevation: _isRouteVisible ? 0 : null,
              toolbarHeight: 50,
              leading: (_isRouteVisible || isSingleMode || hideFilterUI)
                  ? (_isRouteVisible
                      // Mekân paneli tam ekran açılır ve kendi geri tuşu vardır;
                      // haritanın yüzen geri tuşu onun üstünde ikinci tuş olmasın.
                      ? Visibility(
                          visible: !_isSliderVisible,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 10),
                            child: Center(
                              child: Material(
                                color: Colors.white,
                                shape: const CircleBorder(),
                                elevation: 2,
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () => Navigator.of(context).pop(),
                                  child: const SizedBox(
                                    width: 40,
                                    height: 40,
                                    child: Icon(Icons.arrow_back, size: 20),
                                  ),
                                ),
                              ),
                            ),
                          ))
                      : IconButton(
                          icon: const Icon(Icons.arrow_back),
                          onPressed: () => Navigator.of(context).pop()))
                  : null,
            ),
      body: Stack(children: [
        Positioned.fill(
          child: FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _initialCenter,
              initialZoom: _initialZoom,
              minZoom: 4,
              maxZoom: 18,
              backgroundColor: kMapBackgroundColor,
              onTap: (_, __) {
                if (_citySearchOpen || _categoryOpen) {
                  FocusManager.instance.primaryFocus?.unfocus();
                  setState(() {
                    _citySearchOpen = false;
                    _categoryOpen = false;
                  });
                  return;
                }
                // Açık bir kart varsa önce o kapanır.
                if (_previewLoc != null) {
                  _closePreview();
                  return;
                }
                if (_isSliderVisible)
                  setState(() {
                    _isSliderVisible = false;
                    _selectedLocation = null;
                  });
              },
              onMapReady: () {
                _mapReady = true;
                // Gerçek ekran boyutu bilindi: ilk pinleri kameraya göre yeniden hesapla
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  _onCameraChanged(_mapController.camera, full: true);
                });
              },
              onMapEvent: (event) {
                // Kullanıcı haritayı kendisi oynatmaya başladıysa yumuşak
                // kayma bırakılır.
                if (event.source != MapEventSource.mapController) {
                  _stopCameraAnim();
                  // Kart açıkken harita, o yer ekrandan çıkacak kadar
                  // kaydırıldıysa kart kapanır (soluk harita boşta kalmasın).
                  if (_previewLoc != null) {
                    _closePreviewIfOffscreen(event.camera);
                  }
                }
                if (event is MapEventMoveEnd ||
                    event is MapEventFlingAnimationEnd ||
                    event is MapEventDoubleTapZoomEnd ||
                    event is MapEventScrollWheelZoom) {
                  _onCameraChanged(event.camera, full: true);
                } else if (event is MapEventMove ||
                    event is MapEventFlingAnimation ||
                    event is MapEventDoubleTapZoom) {
                  _onCameraChanged(event.camera, full: false);
                }
              },
            ),
            children: [
              RouteMeTileLayer(
                // Olağan haritada sol üstte şehir kutusu var; yazı sol alta iner.
                attributionAlignment:
                    floatingTop ? Alignment.bottomLeft : Alignment.topLeft,
                attributionMargin: floatingTop
                    ? const EdgeInsets.only(left: 6, bottom: 6)
                    : const EdgeInsets.only(left: 6, top: 6),
              ),
              if (_polylines.isNotEmpty)
                RepaintBoundary(child: PolylineLayer(polylines: _polylines)),
              if (!_isRouteVisible && _markers.isNotEmpty)
                RepaintBoundary(
                    child: MarkerLayer(markers: _markers, rotate: false)),
              if (!_isRouteVisible && _wishlistMarkers.isNotEmpty)
                RepaintBoundary(
                    child:
                        MarkerLayer(markers: _wishlistMarkers, rotate: false)),
              if (_isRouteVisible && _routeMarkers.isNotEmpty)
                RepaintBoundary(
                    child: MarkerLayer(markers: _routeMarkers, rotate: false)),
              const CurrentLocationLayer(),
              if (!_isRouteVisible && !isSingleMode)
                PlacePreviewLayer(
                  data: _previewData(),
                  onOpen: _openPlaceFromPreview,
                  onToggleWish: _togglePreviewWish,
                ),
            ],
          ),
        ),
        if (_showLoadingBar)
          Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: FadeTransition(
                  opacity: _barFadeAnim,
                  child: _TealLoadingBar(progress: _loadingProgress))),
        if (_isRouteVisible)
          Positioned.fill(
              child: RouteLister(
            orderedCoords: _orderedCoords,
            routeId: widget.routeId ?? 0,
            routeName: _routeName,
            apiProvider: _apiProvider,
            creatorPfpUrl: _creatorPfpUrl,
            creatorNickname: _creatorNickname,
            polylines: _polylines,
            isWalking: _isWalking,
            onToggleMode: _toggleTravelMode,
            onCreatorTap: (nick) => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => VisitProfileScreen(nickName: nick))),
            onCoordTapped: (coord) {
              if (coord['is_current_location'] == true) {
                final lat = (coord['latitude'] as num).toDouble();
                final lng = (coord['longitude'] as num).toDouble();
                _mapController.move(LatLng(lat, lng), 16);
                return;
              }
              setState(() {
                _selectedLocation = coord;
                _isSliderVisible = true;
              });
            },
          )),
        // Panel ya da şehir araması açıkken dışarıya ilk dokunuş onu kapatır
        // (pinlere dokunmak dahil).
        if (floatingTop && (_categoryOpen || _citySearchOpen))
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                FocusManager.instance.primaryFocus?.unfocus();
                setState(() {
                  _citySearchOpen = false;
                  _categoryOpen = false;
                });
              },
            ),
          ),
        if (floatingTop)
          Positioned(top: 0, left: 0, right: 0, child: _buildTopControls()),
        if (!_isRouteVisible && !isSingleMode)
          AnimatedPositioned(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              bottom: _isSliderVisible ? 364 : 88,
              // Fotoğraf tuşuyla (52) aynı dikey eksende: 16 + (52 - 44) / 2
              right: 20,
              // Konum bilinmiyorsa (izin yok) ya da bakılan şehirde
              // değilsek tuş bir işe yaramaz: gizlenir.
              child: ValueListenableBuilder<Position?>(
                  valueListenable: CurrentLocationLayer.position,
                  builder: (_, pos, __) {
                    final show = _userInShownCity(pos);
                    return IgnorePointer(
                        ignoring: !show,
                        child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 200),
                            opacity: show ? 1 : 0,
                            child: _MapRoundButton(
                                icon: Icons.my_location_rounded,
                                tooltip: 'Konumuma git',
                                onTap: _goToMyLocation)));
                  })),
        if (!_isRouteVisible && !isSingleMode)
          AnimatedPositioned(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              bottom: _isSliderVisible ? 300 : 24,
              right: 16,
              child: _ShareActivityFab(
                  hasSelection: _selectedLocation != null,
                  onPressed: _onShareActivityPressed)),
        if (_isSliderVisible && _selectedLocation != null)
          if (isSingleMode && _placePager != null)
            Positioned.fill(
              // Kapak fotoğrafı koyu: saat ve simgeler açık renk olsun.
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle.light,
                child: NotificationListener<ScrollEndNotification>(
                  onNotification: (n) {
                    if (n.depth == 0 && n.metrics is PageMetrics) {
                      _settledPlace =
                          (n.metrics as PageMetrics).page?.round() ??
                              _settledPlace;
                    }
                    return false;
                  },
                  child: PageView.builder(
                    controller: _placePager,
                    // Yapışmayı kendi kuralımız yapar (varsayılan kural yarı yol ister).
                    pageSnapping: false,
                    physics: _EasyPagePhysics(() => _settledPlace),
                    itemCount: widget.singleCoordList!.length,
                    onPageChanged: _onPlacePageChanged,
                    itemBuilder: (_, i) => Stack(
                      children: [
                        _buildPlaceSlider(widget.singleCoordList![i],
                            isSingleMode: true, index: i),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else if (isSingleMode)
            Positioned.fill(
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle.light,
                child: Stack(
                  children: [
                    _buildPlaceSlider(_selectedLocation!, isSingleMode: true),
                  ],
                ),
              ),
            )
          else
            _buildPlaceSlider(_selectedLocation!, isSingleMode: isSingleMode),
        if (_isRouteLoading) const _RouteLoadingOverlay(),
      ]),
    );
  }
}

// ── Kolay sayfa kaydırma ──────────────────────────────────────────────────────

/// Sayfanın yedide biri kadar çekmek ya da hafifçe fırlatmak yeter (varsayılan
/// davranış yarısına kadar çekmeyi ister).
class _EasyPagePhysics extends PageScrollPhysics {
  const _EasyPagePhysics(this.settledPage, {super.parent});

  final int Function() settledPage;

  static const double _threshold = 0.14;

  @override
  _EasyPagePhysics applyTo(ScrollPhysics? ancestor) =>
      _EasyPagePhysics(settledPage, parent: buildParent(ancestor));

  @override
  double? get dragStartDistanceMotionThreshold => 3.5;

  @override
  Simulation? createBallisticSimulation(
      ScrollMetrics position, double velocity) {
    if ((velocity <= 0.0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0.0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final width = position.viewportDimension;
    if (width <= 0) return super.createBallisticSimulation(position, velocity);
    final from = settledPage();
    final delta = position.pixels / width - from;
    final tolerance = toleranceFor(position);
    int target = from;
    if (velocity > tolerance.velocity || delta > _threshold) {
      target = from + 1;
    } else if (velocity < -tolerance.velocity || delta < -_threshold) {
      target = from - 1;
    }
    // Hız ve çekiş ters yöndeyse (geri bırakma) eski sayfada kal.
    if (delta > 0 && velocity < -tolerance.velocity) target = from;
    if (delta < 0 && velocity > tolerance.velocity) target = from;
    final pixels = (target * width)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if ((pixels - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(spring, position.pixels, pixels, velocity,
        tolerance: tolerance);
  }
}

// ── Loading bar ───────────────────────────────────────────────────────────────

class _TealLoadingBar extends StatelessWidget {
  final double progress;
  const _TealLoadingBar({required this.progress});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 3,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: progress),
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
          builder: (_, value, __) => LinearProgressIndicator(
            value: value >= 1.0 ? 1.0 : value,
            backgroundColor: _tealLight,
            valueColor: const AlwaysStoppedAnimation<Color>(_teal),
            minHeight: 3,
          ),
        ),
      );
}

// ── Must-see toggle ───────────────────────────────────────────────────────────

/// Harita üstü tuşların ortak görünümü: beyaz yüzey, ince çerçeve, hafif gölge.
const Color _mapCtlBorder = Color(0xFFE6E9ED);
const List<BoxShadow> _mapCtlShadow = [
  BoxShadow(color: Color(0x1F000000), blurRadius: 8, offset: Offset(0, 2)),
];

/// "Yalnızca görülmesi gerekenleri göster" süzgeci. Üstteki Kategori ve
/// Mekânlar/Kişiler tuşlarıyla aynı dil: seçiliyken açık teal zemin.
class _MustSeeToggle extends StatelessWidget {
  final bool active;
  final VoidCallback onToggle;
  const _MustSeeToggle({required this.active, required this.onToggle});
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: active,
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            onToggle();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: active ? const Color(0xFFEAF7F5) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: _mapCtlShadow,
              border: Border.all(
                  color: active ? const Color(0xFFC2EDE7) : _mapCtlBorder),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(active ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: 18, color: active ? _teal : const Color(0xFF1C1C1C)),
              const SizedBox(width: 6),
              Text('Görülmeye değer',
                  style: TextStyle(
                      fontSize: 13,
                      letterSpacing: -0.2,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      color: active ? _teal : const Color(0xFF1C1C1C))),
            ]),
          ),
        ),
      );
}

/// Harita üstündeki yardımcı tuş (konumuma git). Köşeli: haritadaki yuvarlak
/// şekiller mekânlara, köşeli şekiller tuşlara aittir.
class _MapRoundButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _MapRoundButton(
      {required this.icon, required this.tooltip, required this.onTap});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _mapCtlBorder),
              boxShadow: _mapCtlShadow,
            ),
            child: Icon(icon, color: const Color(0xFF1C1C1C), size: 21),
          ),
        ),
      );
}

// ── Share FAB ─────────────────────────────────────────────────────────────────

class _ShareActivityFab extends StatelessWidget {
  final bool hasSelection;
  final VoidCallback onPressed;
  const _ShareActivityFab(
      {required this.hasSelection, required this.onPressed});
  @override
  Widget build(BuildContext context) {
    if (!hasSelection)
      return GestureDetector(
          onTap: onPressed,
          child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                  color: _teal,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 10,
                        offset: Offset(0, 3))
                  ]),
              child: const Icon(Icons.add_a_photo_rounded,
                  color: Colors.white, size: 24)));
    return GestureDetector(
        onTap: onPressed,
        child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
                color: _teal,
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 10,
                      offset: Offset(0, 3))
                ]),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.add_location_alt_rounded,
                  color: Colors.white, size: 20),
              SizedBox(width: 8),
              Text('Aktivite Paylaş',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.white)),
            ])));
  }
}

class _CameraIcon extends StatelessWidget {
  const _CameraIcon();
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(28, 28), painter: _CameraPainter());
}

class _CameraPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    final w = size.width;
    final h = size.height;
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(0, h * 0.28, w, h * 0.62), Radius.circular(w * 0.14)),
        p);
    canvas.drawPath(
        Path()
          ..moveTo(w * 0.34, h * 0.28)
          ..lineTo(w * 0.34, h * 0.14)
          ..lineTo(w * 0.66, h * 0.14)
          ..lineTo(w * 0.66, h * 0.28)
          ..close(),
        p);
    final lc = Offset(w * 0.50, h * 0.59);
    canvas.drawCircle(lc, w * 0.225, p);
    canvas.drawCircle(lc, w * 0.145, Paint()..color = _teal);
    canvas.drawCircle(Offset(lc.dx - w * 0.06, lc.dy - w * 0.06), w * 0.04,
        Paint()..color = Colors.white.withOpacity(0.75));
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.08, h * 0.36, w * 0.14, h * 0.10),
            Radius.circular(w * 0.04)),
        Paint()..color = _teal);
  }

  @override
  bool shouldRepaint(covariant CustomPainter _) => false;
}

// ── Route Loading Overlay ─────────────────────────────────────────────────────

class _RouteLoadingOverlay extends StatefulWidget {
  const _RouteLoadingOverlay();
  @override
  State<_RouteLoadingOverlay> createState() => _RouteLoadingOverlayState();
}

class _RouteLoadingOverlayState extends State<_RouteLoadingOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _barAnim, _fadeAnim;
  late final List<String> _shuffled;
  late final Timer _factTimer;
  int _factIndex = 0;

  @override
  void initState() {
    super.initState();
    _shuffled = List<String>.from(routeLoadingFacts)..shuffle();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 15000))
      ..forward();
    _barAnim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.0, 0.04, curve: Curves.easeOut)));
    _factTimer = Timer.periodic(
      const Duration(milliseconds: 3000),
      (_) => _nextFact(),
    );
  }

  void _nextFact() {
    if (!mounted) return;
    // FIX: clamp yerine % — son fact'tan sonra başa dönüyor, donmuyor
    setState(() => _factIndex = (_factIndex + 1) % _shuffled.length);
  }

  @override
  void dispose() {
    _factTimer.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
      opacity: _fadeAnim,
      child: Container(
          color: Colors.white,
          child: SafeArea(
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                        color: _tealLight,
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: _teal.withOpacity(0.25), width: 2)),
                    child: const Icon(Icons.route_rounded,
                        color: _teal, size: 34)),
                const SizedBox(height: 24),
                const Text('Rota Yükleniyor',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1C1C1C),
                        letterSpacing: -0.3)),
                const SizedBox(height: 10),
                Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                        color: _tealLight,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _teal.withOpacity(0.25))),
                    child: const Text('Biliyor muydun?',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _teal,
                            letterSpacing: 0.2))),
                const SizedBox(height: 20),
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 400),
                        transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: SlideTransition(
                                position: Tween<Offset>(
                                        begin: const Offset(0, 0.06),
                                        end: Offset.zero)
                                    .animate(anim),
                                child: child)),
                        child: Text(_shuffled[_factIndex],
                            key: ValueKey(_factIndex),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 13.5,
                                height: 1.6,
                                color: Color(0xFF444444),
                                fontWeight: FontWeight.w500)))),
                const SizedBox(height: 40),
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 48),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          AnimatedBuilder(
                              animation: _barAnim,
                              builder: (_, __) => ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                      value: _barAnim.value,
                                      minHeight: 6,
                                      backgroundColor: _tealLight,
                                      valueColor:
                                          const AlwaysStoppedAnimation<Color>(
                                              _teal)))),
                          const SizedBox(height: 7),
                          AnimatedBuilder(
                              animation: _barAnim,
                              builder: (_, __) => Text(
                                  '${(_barAnim.value * 100).toInt()}%',
                                  style: const TextStyle(
                                      fontSize: 11,
                                      color: _teal,
                                      fontWeight: FontWeight.w600))),
                        ])),
                const SizedBox(height: 20),
                Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                        _shuffled.length.clamp(0, 5),
                        (i) => AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: i == _factIndex % 5 ? 16 : 6,
                            height: 6,
                            decoration: BoxDecoration(
                                color: i == _factIndex % 5
                                    ? _teal
                                    : _teal.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(3))))),
              ]))));
}
