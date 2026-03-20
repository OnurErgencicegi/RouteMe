// 📁 lib/map+directions/map/map.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:geolocator/geolocator.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/directions_service/tomtom_city_resolver.dart';

import 'package:routeappyeni/map+directions/map/coord_range_listener.dart';
import 'package:routeappyeni/map+directions/map/custom_markers.dart';
import 'package:routeappyeni/map+directions/map/fetch_coords.dart'
    as fetchcoords;
import 'package:routeappyeni/map+directions/map/importance_scorer.dart';
import 'package:routeappyeni/map+directions/map/marker_helper.dart';
import 'package:routeappyeni/map+directions/map/micro_marker_painter.dart';
import 'package:routeappyeni/map+directions/map/share_activity.dart';
import 'package:routeappyeni/map+directions/map/spatial_index.dart';
import 'package:routeappyeni/map+directions/map/coord_prescorer.dart';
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

const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFFEAF7F5);

// ── Global store ─────────────────────────────────────────────────────────────
final _store = MapStateStore();

class MapScreen extends StatefulWidget {
  const MapScreen({Key? key, this.routeId, this.coordId, this.singleCoordData})
      : super(key: key);

  final int? routeId;
  final int? coordId;
  final Map<String, dynamic>? singleCoordData;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen>
    with SingleTickerProviderStateMixin {
  final ApiProvider _apiProvider = ApiProvider();
  final MapController _mapController = MapController();

  CoordRangeListener? _rangeListener;

  List<Polyline> _polylines = [];
  List<Polyline> _walkPolylines = [];
  List<Polyline> _carPolylines = [];

  List<Marker> _markers = [];
  List<Marker> _wishlistMarkers = [];

  bool _isLoading = false;

  // ── Loading progress bar ───────────────────────────────────────────────────
  double _loadingProgress = 0.0;
  bool _showLoadingBar = false;
  late final AnimationController _barFadeController;
  late final Animation<double> _barFadeAnim;

  // ── Must-see toggle ────────────────────────────────────────────────────────
  bool _mustSeeOnly = false;

  // ── MapFilterBar key ───────────────────────────────────────────────────────
  final GlobalKey<MapFilterBarState> _filterBarKey =
      GlobalKey<MapFilterBarState>();

  bool _isRouteVisible = false;
  List<Map<String, dynamic>> _orderedCoords = [];
  List<LatLng> routeCoordinates = [];
  bool _isWalking = true;
  String _routeName = 'Rota';
  String? _creatorPfpUrl; // ── YENİ
  String? _creatorNickname; // ── YENİ

  bool _isPinsLoaded = false;

  // ── Static cache ───────────────────────────────────────────────────────────
  static List<Marker> _cachedMarkers = [];
  static List<Map<String, dynamic>> _cachedLocations = [];
  static Set<int> _cachedVisitedIds = {};

  SpatialIndex? _spatialIndex;
  Timer? _panDebounceTimer;
  static const _panDebounceDuration = Duration(milliseconds: 120);

  int get _activeCityId => globalCityId ?? 34;
  double _currentZoom = 14.0;

  // ── Wishlist ───────────────────────────────────────────────────────────────
  Set<int> _wishlistCoordIds = {};
  bool _wishlistLoading = false;

  String get _tomtomKey => dotenv.env['TOMTOM_API_KEY'] ?? '';

  Set<int> get _userCoordIds => _cachedLocations
      .where((l) => (l['type_id'] as int? ?? 0) == 71)
      .map((l) => l['id'] as int)
      .toSet();

  MapFilterMode _currentMode = MapFilterMode.places;

  bool _isSliderVisible = false;
  Map<String, dynamic>? _selectedLocation;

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

  // ── initState ──────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _barFadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
      value: 1.0,
    );
    _barFadeAnim = CurvedAnimation(
      parent: _barFadeController,
      curve: Curves.easeOut,
    );
    _initAsync();
  }

  // ── dispose ────────────────────────────────────────────────────────────────
  @override
  void dispose() {
    _panDebounceTimer?.cancel();
    _mapController.dispose();
    _rangeListener?.stop();
    _barFadeController.dispose();
    _isSliderVisible = false;
    _selectedLocation = null;
    _isPinsLoaded = false;
    super.dispose();
  }

  // ── Loading bar helpers ────────────────────────────────────────────────────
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

  // ── Must-see filter ────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _applyMustSeeFilter(
      List<Map<String, dynamic>> locs) {
    if (!_mustSeeOnly) return locs;
    return locs.where((l) => l['must_see'] == true).toList();
  }

  void _toggleMustSee() {
    setState(() => _mustSeeOnly = !_mustSeeOnly);
    if (_cachedLocations.isNotEmpty) {
      final result = _buildSplitMarkers(_cachedLocations, _cachedVisitedIds);
      setState(() {
        _markers = result.regular;
        _wishlistMarkers = result.wishlist;
        _cachedMarkers = result.regular;
      });
    }
  }

  // ── Marker tap ─────────────────────────────────────────────────────────────
  void _handleMarkerTap(Map<String, dynamic> locationData) {
    final imageUrl = locationData['imageUrl'] as String? ?? '';
    if (imageUrl.isEmpty) {
      final coordId = _locId(locationData);
      if (coordId > 0) {
        fetchcoords
            .fetchCoordImageUrl(
          coordId: coordId,
          getToken: _apiProvider.getToken,
        )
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

  // ── Wishlist ───────────────────────────────────────────────────────────────
  Future<void> _loadWishlistIds() async {
    if (_wishlistLoading) return;
    _wishlistLoading = true;
    try {
      final ids = await _apiProvider.fetchWishlistCoordIds(
        cityId: _activeCityId,
      );
      if (!mounted) return;

      final same = ids.length == _wishlistCoordIds.length &&
          ids.every((id) => _wishlistCoordIds.contains(id));
      if (same) return;

      _store.wishlistIds = ids;
      setState(() => _wishlistCoordIds = ids);

      if (_cachedLocations.isNotEmpty) {
        final result = _buildSplitMarkers(_cachedLocations, _cachedVisitedIds);
        if (mounted) {
          setState(() {
            _markers = result.regular;
            _wishlistMarkers = result.wishlist;
            _cachedMarkers = result.regular;
          });
        }
      }
    } catch (e) {
      debugPrint('⚠️ _loadWishlistIds: $e');
    } finally {
      _wishlistLoading = false;
    }
  }

  // ── Split markers ──────────────────────────────────────────────────────────
  ({List<Marker> regular, List<Marker> wishlist}) _buildSplitMarkers(
    List<Map<String, dynamic>> locations,
    Set<int> visitedIds,
  ) {
    final rawSource = locations.isNotEmpty ? locations : _cachedLocations;
    final source = _applyMustSeeFilter(rawSource);
    if (source.isEmpty) return (regular: [], wishlist: []);

    if (_wishlistCoordIds.isEmpty) {
      final markers = MarkerHelper.createMarkers(
        source,
        _cachedLocations,
        _handleMarkerTap,
        setState,
        visitedIds,
        wishlistIds: const {},
        zoom: _currentZoom,
        isPeopleMode: _currentMode == MapFilterMode.people,
      );
      return (regular: markers, wishlist: []);
    }

    final regularLocs =
        source.where((l) => !_wishlistCoordIds.contains(_locId(l))).toList();
    final wishlistLocs =
        source.where((l) => _wishlistCoordIds.contains(_locId(l))).toList();

    final regular = MarkerHelper.createMarkers(
      regularLocs,
      _cachedLocations,
      _handleMarkerTap,
      setState,
      visitedIds,
      wishlistIds: const {},
      zoom: _currentZoom,
      isPeopleMode: _currentMode == MapFilterMode.people,
    );
    final wishlist = wishlistLocs.isEmpty
        ? <Marker>[]
        : MarkerHelper.createMarkers(
            wishlistLocs,
            _cachedLocations,
            _handleMarkerTap,
            setState,
            visitedIds,
            wishlistIds: _wishlistCoordIds,
            zoom: _currentZoom,
            isPeopleMode: _currentMode == MapFilterMode.people,
            forceVisible: true,
          );

    return (regular: regular, wishlist: wishlist);
  }

  List<Marker> _createMarkers(
    List<Map<String, dynamic>> locations,
    Set<int> visitedIds,
  ) {
    final source = _applyMustSeeFilter(
        locations.isNotEmpty ? locations : _cachedLocations);
    return MarkerHelper.createMarkers(
      source,
      _cachedLocations,
      _handleMarkerTap,
      setState,
      visitedIds,
      wishlistIds: _wishlistCoordIds,
      zoom: _currentZoom,
      isPeopleMode: _currentMode == MapFilterMode.people,
    );
  }

  // ── Init ───────────────────────────────────────────────────────────────────
  Future<void> _initAsync() async {
    if (widget.singleCoordData != null) {
      setState(() => _isLoading = true);
      await _initSingleCoord();
      return;
    }

    if (widget.routeId != null) {
      setState(() => _isLoading = true);
      await _loadWishlistIds();
      await Future.wait([
        CustomMarkers.loadIcons(),
        _loadRoute(),
      ]);
      _checkLocationPermissionSilent();
      return;
    }

    // ── Normal mode ─────────────────────────────────────────────────────────
    _setProgress(0.10);
    final bool permissionGranted = await _checkLocationPermission();
    _setProgress(0.30);

    if (_store.isReady &&
        _store.loadedCityId == _activeCityId &&
        _cachedLocations.isNotEmpty) {
      _wishlistCoordIds = _store.wishlistIds;
      _cachedVisitedIds = _store.visitedIds;

      final result = _buildSplitMarkers(_cachedLocations, _cachedVisitedIds);
      if (mounted) {
        setState(() {
          _markers = result.regular;
          _wishlistMarkers = result.wishlist;
          _isLoading = false;
          _isPinsLoaded = true;
        });
      }

      _loadWishlistIds();
      _startRangeListener();
      await _completeProgress();

      debugPrint(
          '⚡ Anında render: ${_cachedLocations.length} coord (store, city=$_activeCityId)');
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

  // ── Load route ─────────────────────────────────────────────────────────────
  Future<void> _loadRoute() async {
    await loadRoute(
      routeId: widget.routeId!,
      googleMapController: null,
      apiProvider: _apiProvider,
      wishlistIds: _wishlistCoordIds,
      onRouteLoaded: (
        routeCoords,
        orderedCoords,
        walkPoly,
        carPoly,
        markers,
        routeName,
        creatorPfpUrl, // ── YENİ
        creatorNickname, // ── YENİ
      ) {
        if (!mounted) return;
        setState(() {
          _walkPolylines = List<Polyline>.from(walkPoly);
          _carPolylines = List<Polyline>.from(carPoly);
          _polylines = _isWalking ? _walkPolylines : _carPolylines;
          _markers = List<Marker>.from(markers);
          _orderedCoords = orderedCoords;
          routeCoordinates = routeCoords;
          _isRouteVisible = true;
          _isLoading = false;
          _routeName = routeName;
          _creatorPfpUrl = creatorPfpUrl; // ── YENİ
          _creatorNickname = creatorNickname; // ── YENİ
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

  // ── Fetch coords ───────────────────────────────────────────────────────────
  Future<void> _doFetchCoords({required bool isPinsLoaded}) async {
    await fetchcoords.fetchCoords(
      mapController: null,
      isPinsLoaded: isPinsLoaded,
      cityCoordsCache: _cityCoordsCache,
      getToken: _apiProvider.getToken,
      createMarkers: _createMarkers,
      onMarkersFetched: (markers, locations, visitedIds) async {
        if (!mounted) return;

        _store.loadedCityId = _activeCityId;
        _store.addLocations(locations);
        _store.visitedIds = visitedIds;

        _setProgress(0.90);

        setState(() {
          _markers = markers;
          _wishlistMarkers = [];
          _cachedMarkers = markers;
          _cachedLocations = locations;
          _cachedVisitedIds = visitedIds;
        });
        _buildSpatialIndex(locations);
        if (_rangeListener != null) _startRangeListener();
        _loadWishlistIds();
      },
      markPinsLoaded: () {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _isPinsLoaded = true;
        });
        _completeProgress();
      },
    );
  }

  // ── Location permission ────────────────────────────────────────────────────
  Future<bool> _checkLocationPermission() async {
    final status = await Permission.location.request();
    if (status.isGranted) {
      await _handleCityDetection();
      return true;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Konum izni verilmedi. Uygulama tam çalışmayabilir.")));
    }
    return false;
  }

  Future<void> _checkLocationPermissionSilent() async {
    final status = await Permission.location.status;
    if (status.isGranted) await _handleCityDetection();
  }

  // ── City detection ─────────────────────────────────────────────────────────
  static bool _cityDetectionDone = false;

  Future<void> _handleCityDetection() async {
    if (_cityDetectionDone) return;
    _cityDetectionDone = true;

    if (globalCityId != null) {
      debugPrint(
          'ℹ️ globalCityId=$globalCityId zaten mevcut, detection atlandı.');
      return;
    }

    try {
      debugPrint('📍 City detection başlıyor (GPS + TomTom)...');

      final int? detected = await TomTomCityResolver.getCityIdFromGps()
          .timeout(const Duration(seconds: 15));

      if (detected != null) {
        debugPrint(
            '✅ City detect: $detected (önceki globalCityId: $globalCityId)');

        if (detected != globalCityId) {
          globalCityId = detected;
          final cityName = _cityIdToName(detected);
          if (cityName != null && cityNameToCoords.containsKey(cityName)) {
            Future.microtask(() {
              if (mounted)
                _mapController.move(cityNameToCoords[cityName]!, 13.0);
            });
          }
        } else {
          debugPrint('ℹ️ City zaten doğru: $detected');
        }
      } else {
        debugPrint(
            '⚠️ GPS ile şehir belirlenemedi — mevcut city=$globalCityId');
      }
    } catch (e) {
      debugPrint('⚠️ City detection timeout/hata: $e — mevcut city ile devam');
    }
  }

  // ── Range listener ─────────────────────────────────────────────────────────
  void _startRangeListener() {
    _rangeListener?.stop();
    _rangeListener = CoordRangeListener(
      locations: _cachedLocations,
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
  }

  // ── Single coord ───────────────────────────────────────────────────────────
  Future<void> _initSingleCoord() async {
    await CustomMarkers.loadIcons();
    if (!mounted) return;
    final data = widget.singleCoordData!;
    final typeId = data['type_id'] is int ? data['type_id'] as int : 1;
    final lat = (data['latitude'] as num).toDouble();
    final lng = (data['longitude'] as num).toDouble();

    final markerWidget = MicroMarkerPainter.get(
      CoordStatus.unvisited,
      MarkerTier.featured,
      typeId: typeId,
      score: 60,
    );
    final marker = Marker(
      point: LatLng(lat, lng),
      width: 76,
      height: 76,
      alignment: Alignment.center,
      child: GestureDetector(
        onTap: () => _handleMarkerTap(data),
        child: markerWidget,
      ),
    );

    if (!mounted) return;
    setState(() {
      _markers = [marker];
      _wishlistMarkers = [];
      _isLoading = false;
      _selectedLocation = data;
      _isSliderVisible = true;
    });
    Future.delayed(const Duration(milliseconds: 400), () {
      _mapController.move(LatLng(lat, lng), 15);
    });

    _loadWishlistIds();
  }

  // ── Spatial index ──────────────────────────────────────────────────────────
  Future<void> _buildSpatialIndex(List<Map<String, dynamic>> locations) async {
    final idx = SpatialIndex(locations);
    final scored = await CoordPrescorer.score(locations);
    idx.setPrecomputedScores(scored.scores, scored.tiers);
    if (mounted) setState(() => _spatialIndex = idx);
  }

  // ── Camera idle ────────────────────────────────────────────────────────────
  void _onCameraIdle(MapCamera camera) {
    if (_isRouteVisible || widget.singleCoordData != null) return;
    if (_cachedLocations.isEmpty) return;

    final zoomChanged = (camera.zoom - _currentZoom).abs() >= 0.8;
    _currentZoom = camera.zoom;

    if (zoomChanged) {
      _panDebounceTimer?.cancel();
      final result = _buildSplitMarkers(_cachedLocations, _cachedVisitedIds);
      if (!mounted) return;
      setState(() {
        _markers = result.regular;
        _wishlistMarkers = result.wishlist;
        _cachedMarkers = result.regular;
      });
    } else {
      _panDebounceTimer?.cancel();
      _panDebounceTimer = Timer(_panDebounceDuration, () {
        if (!mounted) return;
        final result = _buildSplitMarkers(_cachedLocations, _cachedVisitedIds);
        setState(() {
          _markers = result.regular;
          _wishlistMarkers = result.wishlist;
          _cachedMarkers = result.regular;
        });
      });
    }
  }

  // ── City selected ──────────────────────────────────────────────────────────
  Future<void> _onCitySelected(int cityId, String cityName) async {
    final coords = cityNameToCoords[cityName];
    if (coords != null) _mapController.move(coords, 13.0);
    if (!mounted) return;

    globalCityId = cityId;
    _cityCoordsCache.remove(cityId);
    cachedCityIds.remove(cityId);

    _store.clearForCity(cityId);
    _clearStaticCache();

    _filterBarKey.currentState?.resetToPlaces();

    setState(() {
      _isLoading = true;
      _isPinsLoaded = false;
      _currentMode = MapFilterMode.places;
      _mustSeeOnly = false;
      _markers.clear();
      _wishlistMarkers = [];
      _wishlistCoordIds = {};
      _spatialIndex = null;
      _isSliderVisible = false;
      _selectedLocation = null;
    });

    _setProgress(0.10);
    await CustomMarkers.loadIcons();
    _setProgress(0.40);
    await _doFetchCoords(isPinsLoaded: false);
  }

  // ── Akıllı kategori filtresi ───────────────────────────────────────────────
  Future<void> _onCategorySelectionChanged(Set<int> newSelectedIds) async {
    if (!mounted) return;

    final prev = _store.lastSelectedCategoryIds;
    final added = newSelectedIds.difference(prev);
    final removed = prev.difference(newSelectedIds);

    if (added.isEmpty && removed.isEmpty) {
      debugPrint('🏷️ Kategori değişmedi — skip');
      return;
    }

    _store.lastSelectedCategoryIds = newSelectedIds;
    debugPrint('🏷️ Kategori diff — eklenen: $added | çıkarılan: $removed');

    if (added.isEmpty) {
      final filtered = _store.filteredLocations(newSelectedIds);
      _cachedLocations = filtered;
      final result = _buildSplitMarkers(filtered, _cachedVisitedIds);
      setState(() {
        _markers = result.regular;
        _wishlistMarkers = result.wishlist;
        _cachedMarkers = result.regular;
      });
      debugPrint('🔽 Client-side filtre: ${filtered.length} coord');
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
      debugPrint(
          '🔼 Store\'dan eklendi: ${filtered.length} coord (network yok)');
      return;
    }

    debugPrint('📡 Eksik type_id\'ler fetch ediliyor: $missingTypeIds');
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
      debugPrint('❌ Incremental fetch hatası: $e');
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
    _clearStaticCache();

    setState(() {
      _markers.clear();
      _wishlistMarkers = [];
      _cachedMarkers.clear();
      _cachedLocations.clear();
      _wishlistCoordIds = {};
      _spatialIndex = null;
      _isPinsLoaded = false;
      _isLoading = true;
    });

    _setProgress(0.10);
    await _doFetchCoords(isPinsLoaded: false);
  }

  void _clearStaticCache() {
    _cachedMarkers.clear();
    _cachedLocations.clear();
    _cachedVisitedIds = {};
  }

  // ── Mode changed ───────────────────────────────────────────────────────────
  Future<void> _onModeChanged(MapFilterMode mode) async {
    if (_currentMode == mode || !mounted) return;
    setState(() {
      _currentMode = mode;
      _markers.clear();
      _wishlistMarkers = [];
      _cachedMarkers.clear();
      _cachedLocations.clear();
      _spatialIndex = null;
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
          _buildSpatialIndex(locations);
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
      await _doFetchCoords(isPinsLoaded: false);
    }
  }

  // ── Travel mode toggle ─────────────────────────────────────────────────────
  Future<void> _toggleTravelMode() async {
    if (!_isRouteVisible) return;
    setState(() {
      _isWalking = !_isWalking;
      _polylines = _isWalking ? _walkPolylines : _carPolylines;
    });
  }

  // ── Fit bounds ─────────────────────────────────────────────────────────────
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
      padding: EdgeInsets.only(
        left: 48,
        right: 48,
        top: 56,
        bottom: screenH * 0.57,
      ),
    ));
  }

  // ── Share activity ─────────────────────────────────────────────────────────
  Future<void> _onShareActivityPressed() async {
    final typeId = (_selectedLocation?['type_id'] as int? ?? 1);
    final selectedId = _selectedLocation?['id'] as int?;
    final coordName = _selectedLocation?['name'] ?? '';
    final coordImgUrl = _selectedLocation?['imageUrl'] ?? '';

    if (_selectedLocation == null) {
      final nearbyCoordId = (_rangeListener?.activeMarkers.isNotEmpty == true)
          ? _rangeListener!.activeMarkers.first
          : null;

      if (nearbyCoordId != null) {
        final nearLoc = _cachedLocations
            .where((l) => _locId(l) == nearbyCoordId)
            .firstOrNull;
        if (!mounted) return;
        await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ShareActivityScreen(
                  coordId: nearbyCoordId,
                  coordName: nearLoc?['name'] as String?,
                  coordImageUrl: nearLoc?['imageUrl'] as String?,
                  isInRange: true),
            ));
      } else {
        if (!mounted) return;
        await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const ShareActivityScreen(
                  coordId: null,
                  coordName: null,
                  coordImageUrl: null,
                  isInRange: false),
            ));
      }
      return;
    }

    final lat = (_selectedLocation!['latitude'] as num?)?.toDouble();
    final lng = (_selectedLocation!['longitude'] as num?)?.toDouble();

    bool inRange = false;
    if (selectedId != null && lat != null && lng != null) {
      inRange = await CoordRangeListener.isNear(
        targetLat: lat,
        targetLng: lng,
      );
    }

    if (!mounted) return;
    await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ShareActivityScreen(
              coordId: inRange ? selectedId : null,
              coordName: inRange ? coordName : null,
              coordImageUrl: inRange ? coordImgUrl : null,
              isInRange: inRange,
              outOfRangeCoordName: inRange ? null : coordName),
        ));
  }

  // ── My location ────────────────────────────────────────────────────────────
  Future<void> _goToMyLocation() async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(const Duration(seconds: 8));
      _mapController.move(LatLng(pos.latitude, pos.longitude), 15);
    } catch (_) {}
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final bool isSingleMode = widget.singleCoordData != null;
    final bool hideFilterUI = _isRouteLoading;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight:
            (_isRouteVisible || isSingleMode || hideFilterUI) ? 50 : 120,
        leading: (_isRouteVisible || isSingleMode || hideFilterUI)
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.of(context).pop())
            : null,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!_isRouteVisible && !isSingleMode && !hideFilterUI)
              CitySearchBar(onCitySelected: _onCitySelected),
            if (!_isRouteVisible && !isSingleMode && !hideFilterUI)
              const SizedBox(height: 8),
            if (!_isRouteVisible && !isSingleMode && !hideFilterUI)
              MapFilterBar(
                key: _filterBarKey,
                onCategorySelectionChanged: _onCategorySelectionChanged,
                onModeChanged: _onModeChanged,
              ),
          ],
        ),
      ),
      body: Stack(
        children: [
          // ── Harita ───────────────────────────────────────────────────────
          Positioned.fill(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _initialCenter,
                initialZoom: _initialZoom,
                minZoom: 4,
                maxZoom: 18,
                onTap: (_, __) {
                  if (_isSliderVisible) {
                    setState(() {
                      _isSliderVisible = false;
                      _selectedLocation = null;
                    });
                  }
                },
                onMapEvent: (event) {
                  if (event is MapEventMoveEnd) _onCameraIdle(event.camera);
                },
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://api.tomtom.com/map/1/tile/basic/main/{z}/{x}/{y}.png'
                      '?key={apiKey}&tileSize=256',
                  additionalOptions: {'apiKey': _tomtomKey},
                  userAgentPackageName: 'com.yourcompany.routeapp',
                ),
                if (_polylines.isNotEmpty)
                  RepaintBoundary(child: PolylineLayer(polylines: _polylines)),
                if (_markers.isNotEmpty)
                  RepaintBoundary(
                    child: MarkerLayer(markers: _markers, rotate: false),
                  ),
                if (_wishlistMarkers.isNotEmpty)
                  RepaintBoundary(
                    child:
                        MarkerLayer(markers: _wishlistMarkers, rotate: false),
                  ),
              ],
            ),
          ),

          // ── Üst şerit loading bar ─────────────────────────────────────────
          if (_showLoadingBar)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: FadeTransition(
                opacity: _barFadeAnim,
                child: _TealLoadingBar(progress: _loadingProgress),
              ),
            ),

          // ── Rota modunda yürüme/araç toggle ──────────────────────────────
          if (_isRouteVisible)
            Positioned(
              top: 10,
              left: 10,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: const [
                    BoxShadow(color: Colors.black26, blurRadius: 4)
                  ],
                ),
                child: ToggleButtons(
                  borderRadius: BorderRadius.circular(8),
                  isSelected: [_isWalking, !_isWalking],
                  onPressed: (_) => _toggleTravelMode(),
                  children: const [
                    Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Icon(Icons.directions_walk)),
                    Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Icon(Icons.directions_car)),
                  ],
                ),
              ),
            ),

          // ── RouteLister ───────────────────────────────────────────────────
          if (_isRouteVisible)
            Positioned.fill(
              child: RouteLister(
                orderedCoords: _orderedCoords,
                routeId: widget.routeId ?? 0,
                routeName: _routeName,
                apiProvider: _apiProvider,
                creatorPfpUrl: _creatorPfpUrl, // ── YENİ
                creatorNickname: _creatorNickname, // ── YENİ
                onCreatorTap: (nick) {
                  // ── YENİ
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => VisitProfileScreen(nickName: nick),
                    ),
                  );
                },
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
              ),
            ),

          // ── Must-see toggle butonu ─────────────────────────────────────────
          if (!_isRouteVisible && !isSingleMode && _isPinsLoaded)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              top: 12,
              right: 16,
              child: _MustSeeToggle(
                active: _mustSeeOnly,
                onToggle: _toggleMustSee,
              ),
            ),

          // ── Konum butonu ──────────────────────────────────────────────────
          if (!_isRouteVisible && !isSingleMode)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              bottom: _isSliderVisible ? 370 : 92,
              right: 16,
              child: FloatingActionButton.small(
                heroTag: 'myLocation',
                backgroundColor: Colors.white,
                elevation: 4,
                onPressed: _goToMyLocation,
                child: const Icon(Icons.my_location_rounded,
                    color: _teal, size: 20),
              ),
            ),

          // ── Aktivite paylaş butonu ────────────────────────────────────────
          if (!_isRouteVisible && !isSingleMode)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              bottom: _isSliderVisible ? 300 : 24,
              right: 16,
              child: _ShareActivityFab(
                hasSelection: _selectedLocation != null,
                onPressed: _onShareActivityPressed,
              ),
            ),

          // ── Slider ────────────────────────────────────────────────────────
          if (_isSliderVisible && _selectedLocation != null)
            SliderWidget(
              isOpen: _isSliderVisible,
              coordId: _parseCoordId(_selectedLocation),
              title: _selectedLocation?['name'] ?? "Bilinmeyen Konum",
              imageUrl: _selectedLocation?['imageUrl'] ?? '',
              initialIsWishlisted: _wishlistCoordIds.contains(
                _parseCoordId(_selectedLocation),
              ),
              onClose: () => setState(() {
                _isSliderVisible = false;
                _selectedLocation = null;
              }),
              onShareActivity: (isSingleMode || _isRouteVisible)
                  ? null
                  : _onShareActivityPressed,
            ),

          // ── Rota yükleniyor overlay ───────────────────────────────────────
          if (_isRouteLoading) const _RouteLoadingOverlay(),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Teal şerit loading bar
// ─────────────────────────────────────────────────────────────────────────────

class _TealLoadingBar extends StatelessWidget {
  final double progress;
  const _TealLoadingBar({required this.progress});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 3,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: progress),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
        builder: (_, value, __) {
          return LinearProgressIndicator(
            value: value >= 1.0 ? 1.0 : value,
            backgroundColor: _tealLight,
            valueColor: const AlwaysStoppedAnimation<Color>(_teal),
            minHeight: 3,
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Must-see toggle pill butonu
// ─────────────────────────────────────────────────────────────────────────────

class _MustSeeToggle extends StatelessWidget {
  final bool active;
  final VoidCallback onToggle;
  const _MustSeeToggle({required this.active, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onToggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? _teal : Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: active
                  ? _teal.withOpacity(0.35)
                  : Colors.black.withOpacity(0.12),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
          border: Border.all(
            color: active ? _teal : const Color(0xFFDDDDDD),
            width: 1.2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.star_rounded,
              size: 16,
              color: active ? Colors.white : _teal,
            ),
            const SizedBox(width: 6),
            Text(
              'Must See',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: active ? Colors.white : const Color(0xFF333333),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FAB & ikonlar
// ─────────────────────────────────────────────────────────────────────────────

class _ShareActivityFab extends StatelessWidget {
  final bool hasSelection;
  final VoidCallback onPressed;
  const _ShareActivityFab(
      {required this.hasSelection, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    if (!hasSelection) {
      return GestureDetector(
        onTap: onPressed,
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: _teal,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                  color: _teal.withOpacity(0.40),
                  blurRadius: 14,
                  offset: const Offset(0, 5))
            ],
          ),
          child: const Center(child: _CameraIcon()),
        ),
      );
    }
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: _teal,
          borderRadius: BorderRadius.circular(26),
          boxShadow: [
            BoxShadow(
                color: _teal.withOpacity(0.35),
                blurRadius: 16,
                offset: const Offset(0, 4))
          ],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_location_alt_rounded, color: Colors.white, size: 20),
            SizedBox(width: 8),
            Text('Aktivite Paylaş',
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white)),
          ],
        ),
      ),
    );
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

// ─────────────────────────────────────────────────────────────────────────────
// Rota yükleme ekran overlay'i
// ─────────────────────────────────────────────────────────────────────────────

class _RouteLoadingOverlay extends StatefulWidget {
  const _RouteLoadingOverlay();

  @override
  State<_RouteLoadingOverlay> createState() => _RouteLoadingOverlayState();
}

class _RouteLoadingOverlayState extends State<_RouteLoadingOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _barAnim;
  late final Animation<double> _fadeAnim;

  late final List<String> _shuffled;
  int _factIndex = 0;

  @override
  void initState() {
    super.initState();

    _shuffled = List<String>.from(routeLoadingFacts)..shuffle();

    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 15000),
    )..forward();

    _barAnim = CurvedAnimation(
      parent: _ctrl,
      curve: Curves.easeInOut,
    );

    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.0, 0.04, curve: Curves.easeOut),
      ),
    );

    Future.delayed(const Duration(milliseconds: 3000), _nextFact);
  }

  void _nextFact() {
    if (!mounted) return;
    setState(
        () => _factIndex = (_factIndex + 1).clamp(0, _shuffled.length - 1));
    if (_factIndex < _shuffled.length - 1) {
      Future.delayed(const Duration(milliseconds: 3000), _nextFact);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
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
                  border: Border.all(color: _teal.withOpacity(0.25), width: 2),
                ),
                child: const Icon(
                  Icons.route_rounded,
                  color: _teal,
                  size: 34,
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Rota Yükleniyor',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1C1C1C),
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: _tealLight,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _teal.withOpacity(0.25)),
                ),
                child: const Text(
                  'Biliyor muydun?',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _teal,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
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
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  ),
                  child: Text(
                    _shuffled[_factIndex],
                    key: ValueKey(_factIndex),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13.5,
                      height: 1.6,
                      color: Color(0xFF444444),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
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
                              const AlwaysStoppedAnimation<Color>(_teal),
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    AnimatedBuilder(
                      animation: _barAnim,
                      builder: (_, __) => Text(
                        '${(_barAnim.value * 100).toInt()}%',
                        style: const TextStyle(
                          fontSize: 11,
                          color: _teal,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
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
                      color:
                          i == _factIndex % 5 ? _teal : _teal.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
