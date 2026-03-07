// 📁 lib/map+directions/map/map.dart

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:routeappyeni/globals.dart';

import 'package:routeappyeni/map+directions/map/coord_range_listener.dart';
import 'package:routeappyeni/map+directions/map/custom_markers.dart'; // CoordStatus buradan
import 'package:routeappyeni/map+directions/map/fetch_coords.dart'
    as fetchcoords;
import 'package:routeappyeni/map+directions/map/marker_helper.dart';
import 'package:routeappyeni/map+directions/map/share_activity.dart';
import 'package:routeappyeni/route_lister.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/map+directions/map/load_route.dart';
import 'package:routeappyeni/map+directions/map/category/category_search_overlay.dart';
import 'package:routeappyeni/map+directions/map/city_seach_bar.dart';
import '../slider.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({
    Key? key,
    this.routeId,
    this.coordId,
  }) : super(key: key);

  final int? routeId;
  final int? coordId;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final ApiProvider _apiProvider = ApiProvider();
  late CoordRangeListener _rangeListener;

  final Set<Polyline> _polylines = {};
  // ⚠️ final kaldırıldı — copyWith ile set yeniden oluşturabilmek için
  Set<Marker> _markers = {};
  bool _isLoading = false;

  bool _isRouteVisible = false;
  List<Map<String, dynamic>> _orderedCoords = [];
  List<LatLng> routeCoordinates = [];
  GoogleMapController? _googleMapController;
  bool _isWalking = true;

  bool _isPinsLoaded = false;
  static Set<Marker> _cachedMarkers = {};
  static List<Map<String, dynamic>> _cachedLocations = [];
  int cityId = 1;

  // Slider State
  bool _isSliderVisible = false;
  Map<String, dynamic>? _selectedLocation;

  // Çakışma önleyici
  DateTime? _lastMarkerTapTime;

  @override
  void initState() {
    super.initState();
    _initAsync();
  }

  @override
  void dispose() {
    _googleMapController?.dispose();
    _isSliderVisible = false;
    _selectedLocation = null;
    _cachedMarkers.clear();
    _isPinsLoaded = false;
    super.dispose();
  }

  // ─────────────────────────────────────────────
  // Marker tıklama
  // ─────────────────────────────────────────────

  void _handleMarkerTap(Map<String, dynamic> locationData) {
    debugPrint("🔘 [EVENT] Marker Tıklandı: ${locationData['name']}");
    debugPrint("🔍 [DEBUG] locationData FULL: $locationData");
    debugPrint("🔍 [DEBUG] coord_id: ${locationData['coord_id']}");
    debugPrint("🔍 [DEBUG] id: ${locationData['id']}");
    if (locationData['id'] != null) {
      debugPrint("🔍 [DEBUG] id type: ${locationData['id'].runtimeType}");
    }

    _lastMarkerTapTime = DateTime.now();

    setState(() {
      _selectedLocation = locationData;
      _isSliderVisible = true;
    });

    debugPrint("✅ [STATE] Slider Durumu: AÇIK ($_isSliderVisible)");
  }

  // ─────────────────────────────────────────────
  // coordId güvenli parse
  // ─────────────────────────────────────────────

  int _parseCoordId(Map<String, dynamic>? location) {
    if (location == null) return 0;
    var value = location['coord_id'] ?? location['id'];
    debugPrint("🔍 [PARSE] Raw value: $value (${value.runtimeType})");
    if (value == null) return 0;
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  // ─────────────────────────────────────────────
  // İnit
  // ─────────────────────────────────────────────

  Future<void> _initAsync() async {
    setState(() => _isLoading = true);

    final bool permissionGranted = await _checkLocationPermission();
    await CustomMarkers.loadIcons();
    debugPrint("✅ Marker ikonları yüklendi.");

    cityId = globalCityId ?? 1;

    if (widget.routeId != null) {
      // ── Rota modu ──
      await loadRoute(
        routeId: widget.routeId!,
        isWalking: _isWalking,
        googleMapController: _googleMapController,
        apiProvider: _apiProvider,
        onRouteLoaded: (routeCoords, orderedCoords, polylines, markers) {
          if (!mounted) return;
          setState(() {
            _polylines.clear();
            _markers.clear();
            _polylines.addAll(polylines);
            _markers.addAll(markers);
            _orderedCoords = orderedCoords;
            routeCoordinates = routeCoords;
            _isRouteVisible = true;
            _isLoading = false;
          });
        },
        onError: () {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Rota yüklenirken hata oluştu")),
          );
          setState(() => _isLoading = false);
        },
        onMarkerClick: _handleMarkerTap,
      );
    } else {
      // ── Normal harita modu ──
      debugPrint("✅ fetchCoords() çağrıldı");

      await fetchcoords.fetchCoords(
        mapController: _googleMapController,
        isPinsLoaded: _isPinsLoaded,
        cityCoordsCache: _cityCoordsCache,
        getToken: _apiProvider.getToken,
        createMarkers: _createMarkers, // ← async callback
        onMarkersFetched: (markers, locations) {
          if (!mounted) return;
          setState(() {
            _markers = markers; // ← Set'i direkt ata
            _cachedMarkers = markers;
            _cachedLocations = locations;
          });
        },
        markPinsLoaded: () {
          if (!mounted) return;
          setState(() {
            _isLoading = false;
            _isPinsLoaded = true;
          });
        },
      );

      // coordId varsa o marker'ı otomatik aç
      if (widget.coordId != null && _markers.isNotEmpty) {
        Future.delayed(const Duration(milliseconds: 300), () {
          if (!mounted) return;
          final matchingMarkers = _markers
              .where((m) => m.markerId.value.startsWith('_${widget.coordId}_'))
              .toList();
          if (matchingMarkers.isNotEmpty) {
            matchingMarkers.first.onTap?.call();
          } else {
            debugPrint("❌ coordId eşleşen marker yok.");
          }
        });
      }
    }

    // ── Yakın konum dinleyicisi ──
    if (permissionGranted) {
      _rangeListener = CoordRangeListener(
        markers: _markers,
        context: context,
        onUserNearCoordinate: (coordId, ctx) async {
          await _apiProvider.markVisited(coordId: coordId);

          // Anlık renk güncelleme: unvisited → visited
          final loc = _cachedLocations.firstWhere(
            (l) => l['id'] == coordId,
            orElse: () => {},
          );
          if (loc.isNotEmpty && mounted) {
            final int typeId =
                (loc['type_id'] is int) ? loc['type_id'] as int : 1;

            // Eski unvisited cache'ini temizle
            CustomMarkers.invalidate(typeId, CoordStatus.unvisited);

            // Yeni visited icon üret
            final BitmapDescriptor newIcon =
                await CustomMarkers.getIcon(typeId, CoordStatus.visited);

            final MarkerId markerId = MarkerId(
              '_${loc['id']}_${loc['name']}_${loc['latitude']}_${loc['longitude']}',
            );

            if (!mounted) return;
            setState(() {
              _markers = _markers.map((m) {
                if (m.markerId == markerId) {
                  return m.copyWith(iconParam: newIcon);
                }
                return m;
              }).toSet();
            });
          }
        },
      );
      _rangeListener.start();
    }
  }

  // ─────────────────────────────────────────────
  // İzin kontrolü
  // ─────────────────────────────────────────────

  Future<bool> _checkLocationPermission() async {
    final status = await Permission.location.request();
    if (status.isGranted) return true;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              "Location permission not granted. App may not work properly."),
        ),
      );
    }
    return false;
  }

  // ─────────────────────────────────────────────
  // Cache
  // ─────────────────────────────────────────────

  final Map<int, List<Map<String, dynamic>>> _cityCoordsCache = {};

  // ✅ Artık async + visitedIds alıyor
  Future<Set<Marker>> _createMarkers(
    List<Map<String, dynamic>> locations,
    Set<int> visitedIds,
  ) async {
    return MarkerHelper.createMarkers(
      locations,
      _cachedLocations,
      _handleMarkerTap,
      setState,
      visitedIds,
    );
  }

  // ─────────────────────────────────────────────
  // Seyahat modu toggle
  // ─────────────────────────────────────────────

  Future<void> _toggleTravelMode() async {
    setState(() {
      _isWalking = !_isWalking;
      _isLoading = true;
    });

    if (_isRouteVisible && _orderedCoords.isNotEmpty) {
      await loadRoute(
        routeId: widget.routeId!,
        isWalking: _isWalking,
        googleMapController: _googleMapController,
        apiProvider: _apiProvider,
        onRouteLoaded: (routeCoords, orderedCoords, polylines, markers) {
          if (!mounted) return;
          setState(() {
            _polylines.clear();
            _markers.clear();
            _polylines.addAll(polylines);
            _markers.addAll(markers);
            _orderedCoords = orderedCoords;
            routeCoordinates = routeCoords;
            _isRouteVisible = true;
            _isLoading = false;
          });
        },
        onError: () {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Rota yüklenirken hata oluştu")),
          );
          setState(() => _isLoading = false);
        },
        onMarkerClick: _handleMarkerTap,
      );
    }
  }

  // ─────────────────────────────────────────────
  // Aktivite paylaşımı
  // ─────────────────────────────────────────────

  Future<void> _onShareActivityPressed() async {
    if (_selectedLocation == null) return;
    final selectedId = _selectedLocation!['id'];

    if (selectedId != null &&
        _rangeListener.activeMarkers.contains(selectedId)) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ShareActivityScreen(coordId: selectedId),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Bu konumu paylaşmak için yakınında olmalısınız."),
        ),
      );
    }
  }

  // ─────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: _isRouteVisible ? 50 : 120,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!_isRouteVisible)
              CitySearchBar(
                onCitySelected: (selectedCityId) {
                  setState(() {
                    _isLoading = true;
                    _isPinsLoaded = false;
                  });

                  fetchcoords.fetchCoords(
                    mapController: _googleMapController,
                    isPinsLoaded: _isPinsLoaded,
                    cityCoordsCache: _cityCoordsCache,
                    getToken: _apiProvider.getToken,
                    createMarkers: _createMarkers,
                    onMarkersFetched: (markers, locations) {
                      if (!mounted) return;
                      setState(() {
                        _markers = markers;
                        _cachedMarkers = markers;
                        _cachedLocations = locations;
                      });
                    },
                    markPinsLoaded: () {
                      if (!mounted) return;
                      setState(() {
                        _isLoading = false;
                        _isPinsLoaded = true;
                      });
                    },
                  );
                },
              ),
            if (!_isRouteVisible) const SizedBox(height: 8),
            if (!_isRouteVisible)
              CategorySearchOverlay(
                onSelectionConfirmed: () async {
                  setState(() {
                    _markers.clear();
                    _cachedMarkers.clear();
                    _cachedLocations.clear();
                    _isPinsLoaded = false;
                    _isLoading = true;
                  });

                  await fetchcoords.fetchCoords(
                    mapController: _googleMapController,
                    isPinsLoaded: _isPinsLoaded,
                    cityCoordsCache: _cityCoordsCache,
                    getToken: _apiProvider.getToken,
                    createMarkers: _createMarkers,
                    onMarkersFetched: (markers, locations) {
                      if (!mounted) return;
                      setState(() {
                        _markers = markers;
                        _cachedMarkers = markers;
                        _cachedLocations = locations;
                      });
                    },
                    markPinsLoaded: () {
                      if (!mounted) return;
                      setState(() {
                        _isLoading = false;
                        _isPinsLoaded = true;
                      });
                    },
                  );
                },
              ),
          ],
        ),
      ),
      body: Stack(
        children: [
          // ── Google Map ──
          Positioned.fill(
            child: GoogleMap(
              initialCameraPosition: const CameraPosition(
                target: LatLng(0, 0),
                zoom: 1,
              ),
              polylines: _polylines,
              markers: _markers,
              myLocationEnabled: true,
              myLocationButtonEnabled: true,
              zoomControlsEnabled: false,
              onMapCreated: (GoogleMapController controller) {
                _googleMapController = controller;
              },
              onTap: (_) {
                // Marker tıklamasıyla çakışmayı engelle
                if (_lastMarkerTapTime != null &&
                    DateTime.now().difference(_lastMarkerTapTime!) <
                        const Duration(milliseconds: 500)) {
                  debugPrint("🛑 [EVENT] Harita tıklaması engellendi.");
                  return;
                }
                if (_isSliderVisible) {
                  debugPrint(
                      "⬇️ [EVENT] Boşluğa tıklandı, Slider kapatılıyor.");
                  setState(() {
                    _isSliderVisible = false;
                    _selectedLocation = null;
                  });
                }
              },
            ),
          ),

          // ── Loading ──
          if (_isLoading)
            const Center(
              child: SizedBox(
                width: 32,
                height: 32,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: Colors.blueAccent,
                ),
              ),
            ),

          // ── Yürüyüş / Araba toggle ──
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
                      child: Icon(Icons.directions_walk),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Icon(Icons.directions_car),
                    ),
                  ],
                ),
              ),
            ),

          // ── Rota listesi ──
          if (_isRouteVisible && !_isSliderVisible)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.4,
                ),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black26, blurRadius: 5, spreadRadius: 2),
                  ],
                ),
                child: RouteLister(orderedCoords: _orderedCoords),
              ),
            ),

          // ── Slider ──
          if (_isSliderVisible && _selectedLocation != null)
            Builder(
              builder: (context) {
                final coordId = _parseCoordId(_selectedLocation);
                debugPrint("🎯 [SLIDER CALL] Final coordId: $coordId");

                return SliderWidget(
                  isOpen: _isSliderVisible,
                  coordId: coordId,
                  title: _selectedLocation?['name'] ?? "Bilinmeyen Konum",
                  imageUrl: _selectedLocation?['imageUrl'] ??
                      'lib/assets/defaultIcon.png',
                  onClose: () {
                    debugPrint("⬇️ [EVENT] Slider kapatıldı.");
                    setState(() {
                      _isSliderVisible = false;
                      _selectedLocation = null;
                    });
                  },
                  onShareActivity: _onShareActivityPressed,
                );
              },
            ),
        ],
      ),
    );
  }
}
