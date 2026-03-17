// 📁 lib/map+directions/map/map.dart
//
// DEĞİŞİKLİKLER:
//
// 1. ANINDA RENDER (sayfa geçişlerinde)
//    MapStateStore singleton kullanılıyor. dispose() artık cache'i temizlemiyor.
//    _initAsync: store doluysa spinner göstermeden anında marker render eder,
//    arka planda self-heal + wishlist refresh yapılır.
//
// 2. AKILLI KATEGORİ FİLTRESİ
//    _onCategorySelectionChanged(Set<int> newIds) diff hesaplar:
//      • Değişiklik yok   → return (network yok)
//      • Sadece çıkarma   → client-side filtre (network yok)
//      • Ekleme var       → sadece eksik type_id'leri fetch et, merge et
//
// 3. _cachedLocations / _cachedMarkers / _cachedVisitedIds
//    Hâlâ static — ama dispose'da artık temizlenmiyor.
//    Şehir değişiminde (_onCitySelected) ve explicit refresh'te temizlenir.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:geolocator/geolocator.dart';
import 'package:routeappyeni/globals.dart';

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
import 'package:routeappyeni/route_lister.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/map+directions/map/load_route.dart';
import 'package:routeappyeni/map+directions/map/map_filter_bar.dart';
import 'package:routeappyeni/map+directions/map/city_seach_bar.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';
import '../slider.dart';

const _teal = Color(0xFF2BAE9A);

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

class _MapScreenState extends State<MapScreen> {
  final ApiProvider _apiProvider = ApiProvider();
  final MapController _mapController = MapController();

  CoordRangeListener? _rangeListener;

  List<Polyline> _polylines = [];
  List<Polyline> _walkPolylines = [];
  List<Polyline> _carPolylines = [];

  List<Marker> _markers = [];
  List<Marker> _wishlistMarkers = [];

  bool _isLoading = false;

  bool _isRouteVisible = false;
  List<Map<String, dynamic>> _orderedCoords = [];
  List<LatLng> routeCoordinates = [];
  bool _isWalking = true;

  bool _isPinsLoaded = false;

  // ── Static cache: dispose'da temizlenmez, şehir değişiminde temizlenir ────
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
    _initAsync();
  }

  // ── dispose: static cache'i temizleme — navigation'dan dönerken kullanılır ─
  @override
  void dispose() {
    _panDebounceTimer?.cancel();
    _mapController.dispose();
    _rangeListener?.stop();
    _isSliderVisible = false;
    _selectedLocation = null;
    // _cachedMarkers, _cachedLocations, _cachedVisitedIds temizlenmez.
    // Sayfa geçişlerinde anında render için korunur.
    // Şehir değişimi → _onCitySelected, explicit refresh → _refetchCoords temizler.
    _isPinsLoaded = false;
    super.dispose();
  }

  // ── Marker tap ─────────────────────────────────────────────────────────────
  void _handleMarkerTap(Map<String, dynamic> locationData) {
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
    final source = locations.isNotEmpty ? locations : _cachedLocations;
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
    final source = locations.isNotEmpty ? locations : _cachedLocations;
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
      final bool permissionGranted = await _checkLocationPermission();
      await CustomMarkers.loadIcons();
      await _loadRoute();
      if (permissionGranted) _startRangeListener();
      return;
    }

    // ── Normal mode ─────────────────────────────────────────────────────────

    // 1. Store'da bu şehir için veri varsa: anında göster, spinner yok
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

      // Arka planda: wishlist tazele + konum izni + range listener
      _loadWishlistIds();
      _checkLocationPermissionSilent();
      _startRangeListener();

      debugPrint('⚡ Anında render: ${_cachedLocations.length} coord (store)');
      return;
    }

    // 2. İlk yükleme: spinner göster, full fetch yap
    setState(() => _isLoading = true);
    final bool permissionGranted = await _checkLocationPermission();
    await CustomMarkers.loadIcons();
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

  Future<void> _loadRoute() async {
    await loadRoute(
      routeId: widget.routeId!,
      googleMapController: null,
      apiProvider: _apiProvider,
      onRouteLoaded: (routeCoords, orderedCoords, walkPoly, carPoly, markers) {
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

        // Store'u güncelle
        _store.loadedCityId = _activeCityId;
        _store.addLocations(locations);
        _store.visitedIds = visitedIds;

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

  /// Store'dan anında render yapıldığında izin diyalogu göstermeden çalışır.
  Future<void> _checkLocationPermissionSilent() async {
    final status = await Permission.location.status;
    if (status.isGranted) await _handleCityDetection();
  }

  Future<void> _handleCityDetection() async {
    if (globalCityId == null || globalCityId == 34) {
      final detected = await detectCityIdFromLocation();
      if (detected != null && detected != globalCityId) {
        globalCityId = detected;
        final cityName = _cityIdToName(globalCityId!);
        if (cityName != null && cityNameToCoords.containsKey(cityName)) {
          Future.microtask(() {
            if (mounted) _mapController.move(cityNameToCoords[cityName]!, 13.0);
          });
        }
      }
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

    // Şehir değişti: store ve static cache temizlenir
    _store.clearForCity(cityId);
    _clearStaticCache();

    setState(() {
      _isLoading = true;
      _isPinsLoaded = false;
      _currentMode = MapFilterMode.places;
      _markers.clear();
      _wishlistMarkers = [];
      _wishlistCoordIds = {};
      _spatialIndex = null;
      _isSliderVisible = false;
      _selectedLocation = null;
    });

    await _doFetchCoords(isPinsLoaded: false);
  }

  // ── AKILLI KATEGORİ FİLTRESİ ───────────────────────────────────────────────
  //
  // CategorySearchOverlay artık onSelectionConfirmed yerine
  // onSelectionChanged(Set<int> newSelectedIds) callback'i tetikler.
  // Diff hesabı burada yapılır:
  //   • Değişiklik yok   → return
  //   • Sadece çıkarma   → client-side filtre, network yok
  //   • Ekleme var       → eksik type_id'leri fetch et, master'a merge et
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
    debugPrint(
      '🏷️ Kategori diff — eklenen: $added | çıkarılan: $removed',
    );

    if (added.isEmpty) {
      // ── Sadece çıkarma: network yok ────────────────────────────────────────
      final filtered = _store.filteredLocations(newSelectedIds);
      _cachedLocations = filtered;
      final result = _buildSplitMarkers(filtered, _cachedVisitedIds);
      setState(() {
        _markers = result.regular;
        _wishlistMarkers = result.wishlist;
        _cachedMarkers = result.regular;
      });
      debugPrint(
          '🔽 Client-side filtre: ${filtered.length} coord gösteriliyor');
      return;
    }

    // ── Ekleme var: master store'da eksik type_id'leri bul ──────────────────
    final missingTypeIds = _store.missingTypeIds(added);

    if (missingTypeIds.isEmpty) {
      // Tüm eklenen type_id'ler zaten master store'da var → sadece filtrele
      final filtered = _store.filteredLocations(newSelectedIds);
      _cachedLocations = filtered;
      final result = _buildSplitMarkers(filtered, _cachedVisitedIds);
      setState(() {
        _markers = result.regular;
        _wishlistMarkers = result.wishlist;
        _cachedMarkers = result.regular;
      });
      debugPrint(
        '🔼 Store\'dan eklendi: ${filtered.length} coord (network yok)',
      );
      return;
    }

    // ── Gerçekten eksik type_id'ler var → incremental fetch ─────────────────
    debugPrint('📡 Eksik type_id\'ler fetch ediliyor: $missingTypeIds');
    setState(() => _isLoading = true);

    try {
      final newLocations = await fetchcoords.fetchCoordsByTypeIds(
        cityId: _activeCityId,
        typeIds: missingTypeIds,
        getToken: _apiProvider.getToken,
      );

      if (!mounted) return;

      // Master store'a ekle
      _store.addLocations(newLocations);

      // Şimdiki filtreden göster
      final filtered = _store.filteredLocations(newSelectedIds);
      _cachedLocations = filtered;
      final result = _buildSplitMarkers(filtered, _cachedVisitedIds);

      setState(() {
        _markers = result.regular;
        _wishlistMarkers = result.wishlist;
        _cachedMarkers = result.regular;
        _isLoading = false;
      });
      debugPrint(
        '✅ Incremental fetch: +${newLocations.length} yeni, '
        'toplam gösterilen: ${filtered.length}',
      );
    } catch (e) {
      debugPrint('❌ Incremental fetch hatası: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Eski API: _refetchCoords (kategori dışı tam yenileme için korundu)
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
      padding: const EdgeInsets.all(50),
    ));
  }

  // ── Share activity ─────────────────────────────────────────────────────────
  Future<void> _onShareActivityPressed() async {
    final typeId = (_selectedLocation?['type_id'] as int? ?? 1);
    final selectedId = _selectedLocation?['id'] as int?;
    final coordName = _selectedLocation?['name'] ?? '';
    final coordImgUrl = _selectedLocation?['imageUrl'] ?? '';

    if (_selectedLocation == null) {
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
      return;
    }

    if (typeId == 71 && selectedId != null) {
      final lat = (_selectedLocation!['latitude'] as num).toDouble();
      final lng = (_selectedLocation!['longitude'] as num).toDouble();
      final inRange =
          await CoordRangeListener.isNear(targetLat: lat, targetLng: lng);
      if (!mounted) return;
      await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ShareActivityScreen(
                coordId: inRange ? selectedId : null,
                coordName: inRange ? coordName : null,
                coordImageUrl: inRange ? coordImgUrl : null,
                isInRange: inRange),
          ));
      return;
    }

    final inRange = _rangeListener != null &&
        selectedId != null &&
        _rangeListener!.activeMarkers.contains(selectedId);
    if (!mounted) return;
    await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ShareActivityScreen(
              coordId: inRange ? selectedId : null,
              coordName: inRange ? coordName : null,
              coordImageUrl: inRange ? coordImgUrl : null,
              isInRange: inRange),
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

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: (_isRouteVisible || isSingleMode) ? 50 : 120,
        leading: (_isRouteVisible || isSingleMode)
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.of(context).pop())
            : null,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!_isRouteVisible && !isSingleMode)
              CitySearchBar(onCitySelected: _onCitySelected),
            if (!_isRouteVisible && !isSingleMode) const SizedBox(height: 8),
            if (!_isRouteVisible && !isSingleMode)
              MapFilterBar(
                // ⬇️ Yeni callback: Set<int> ile diff hesabı map.dart'ta yapılır
                onCategorySelectionChanged: _onCategorySelectionChanged,
                onModeChanged: _onModeChanged,
              ),
          ],
        ),
      ),
      body: Stack(
        children: [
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
          if (_isLoading)
            const Center(
              child: SizedBox(
                width: 32,
                height: 32,
                child: CircularProgressIndicator(
                    strokeWidth: 3, color: Color(0xFF2BAE9A)),
              ),
            ),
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
          if (_isRouteVisible)
            Positioned.fill(
              child: RouteLister(
                orderedCoords: _orderedCoords,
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
        ],
      ),
    );
  }
}

// ── FAB & icons (değişmedi) ───────────────────────────────────────────────────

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
                  color: _teal.withValues(alpha: 0.40),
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
                color: _teal.withValues(alpha: 0.35),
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
        Paint()..color = Colors.white.withValues(alpha: 0.75));
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.08, h * 0.36, w * 0.14, h * 0.10),
            Radius.circular(w * 0.04)),
        Paint()..color = _teal);
  }

  @override
  bool shouldRepaint(covariant CustomPainter _) => false;
}
