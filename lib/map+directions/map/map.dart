import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:routeappyeni/flask_request/api_service.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';
import 'package:routeappyeni/map+directions/map/coord_range_listener.dart';
import 'package:routeappyeni/map+directions/map/custom_markers.dart';
import 'package:routeappyeni/map+directions/map/fetch_coords.dart'
    as fetchcoords;
import 'package:routeappyeni/map+directions/map/marker_helper.dart';
import 'package:routeappyeni/map+directions/map/share_activity.dart';
import 'package:routeappyeni/route_lister.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/map+directions/map/load_route.dart';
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
  final ApiService apiService = ApiService();
  late CoordRangeListener _rangeListener;

  final Set<Polyline> _polylines = {};
  final Set<Marker> _markers = {};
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

  bool _isSliderVisible = false;
  Map<String, dynamic>? _selectedLocation;

  @override
  void initState() {
    super.initState();
    _initAsync();
  }

  @override
  void dispose() {
    _googleMapController?.dispose();
    _isSliderVisible = false;
    _cachedMarkers.clear();
    _isPinsLoaded = false;
    super.dispose();
  }

  Future<void> _initAsync() async {
    setState(() {
      _isLoading = true;
    });

    bool permissionGranted = await _checkLocationPermission();
    await CustomMarkers.loadIcons();
    debugPrint("✅ Marker ikonları yüklendi!");

    cityId = await _getCityIdFromCurrentLocation();

    if (widget.routeId != null) {
      await loadRoute(
        routeId: widget.routeId!,
        isWalking: _isWalking,
        googleMapController: _googleMapController,
        apiProvider: _apiProvider,
        onRouteLoaded: (routeCoords, orderedCoords, polylines, markers) {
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
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Rota yüklenirken hata oluştu")),
          );
        },
      );
    } else {
      debugPrint("✅ fetch_coords() çağrıldı");

      await fetchcoords.fetchCoords(
        mapController: _googleMapController,
        isPinsLoaded: _isPinsLoaded,
        cityCoordsCache: _cityCoordsCache,
        getToken: _apiProvider.getToken,
        createMarkers: _createMarkers,
        onMarkersFetched: (markers, locations) {
          setState(() {
            _markers.addAll(markers);
            _cachedMarkers = markers;
            _cachedLocations = locations;
          });
        },
        markPinsLoaded: () {
          setState(() {
            _isLoading = false;
            _isPinsLoaded = true;
          });
        },
      );

      if (widget.coordId != null && _markers.isNotEmpty) {
        Future.delayed(const Duration(milliseconds: 300), () {
          final matchingMarkers = _markers
              .where((marker) =>
                  marker.markerId.value.startsWith('_${widget.coordId}_'))
              .toList();

          if (matchingMarkers.isNotEmpty) {
            matchingMarkers.first.onTap?.call();
          } else {
            debugPrint("❌ coordId eşleşen marker yok.");
          }
        });
      }
    }

    if (permissionGranted) {
      _rangeListener = CoordRangeListener(
        markers: _markers,
        context: context,
        onUserNearCoordinate: (coordId, ctx) async {
          await apiProvider.markVisited(coordId: coordId);
        },
      );

      _rangeListener.start();
    }
  }

  Future<bool> _checkLocationPermission() async {
    var status = await Permission.location.request();
    if (status.isGranted) {
      return true;
    } else {
      debugPrint("Location permission denied.");
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              "Location permission not granted. App may not work properly."),
        ),
      );
      return false;
    }
  }

  Future<int> _getCityIdFromCurrentLocation() async {
    try {
      final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);
      final placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (placemarks.isNotEmpty) {
        final cityName = placemarks.first.locality?.toLowerCase() ?? '';
        final matchedEntry = cityNameToId.entries.firstWhere(
          (entry) => cityName.contains(entry.key),
          orElse: () => const MapEntry('istanbul', 1),
        );
        debugPrint("🌍 Şehir bulundu: $cityName -> id: ${matchedEntry.value}");
        return matchedEntry.value;
      } else {
        debugPrint("⚠️ Placemarks boş, default city_id dönülüyor.");
        return 1;
      }
    } catch (e) {
      debugPrint("❌ Şehir belirlenemedi: $e");
      return 1;
    }
  }

  final Map<int, List<Map<String, dynamic>>> _cityCoordsCache = {};


//...

Set<Marker> _createMarkers(List<Map<String, dynamic>> locations) {
  // MarkerHelper içindeki createMarkers fonksiyonunu çağırıyoruz
  return MarkerHelper.createMarkers(
    locations,
    _cachedLocations,
    (loc) {
      _selectedLocation = loc;
      _isSliderVisible = true;
      debugPrint("✅ _selectedLocation set, slider açıldı");
    },
    setState,
  );
}


  Future<void> _toggleTravelMode() async {
    setState(() {
      _isWalking = !_isWalking;
    });

    if (_isRouteVisible && _orderedCoords.isNotEmpty) {
      await loadRoute(
        routeId: widget.routeId!,
        isWalking: _isWalking,
        googleMapController: _googleMapController,
        apiProvider: _apiProvider,
        onRouteLoaded: (routeCoords, orderedCoords, polylines, markers) {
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
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Rota yüklenirken hata oluştu")),
          );
        },
      );
    }
  }

  Future<void> _onShareActivityPressed() async {
    debugPrint("Slider içindeki Share butonuna basıldı!");
    debugPrint(_rangeListener.activeMarkers.toString());

    final selectedId = _selectedLocation?['id'];
    if (selectedId != null &&
        _rangeListener.activeMarkers.contains(selectedId)) {
      debugPrint("✅ Bu lokasyon aktif markerlar içinde!");

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ShareActivityScreen(coordId: selectedId),
        ),
      );
    } else {
      debugPrint("❌ Bu lokasyon aktif bölgede değil.");
    }
  }

  String? _searchError;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: _isRouteVisible
            ? const Text('View Route')
            : StatefulBuilder(
                builder: (context, setInnerState) {
                  TextEditingController();
                  return Autocomplete<String>(
                    optionsBuilder: (TextEditingValue textEditingValue) {
                      if (textEditingValue.text.isEmpty) {
                        return const Iterable<String>.empty();
                      }
                      return cityNameToId.keys.where((String option) {
                        return option
                            .toLowerCase()
                            .contains(textEditingValue.text.toLowerCase());
                      });
                    },
                    onSelected: (String selection) {
                      final selected = selection.toLowerCase();
                      if (cityNameToId.containsKey(selected)) {
                        setState(() {
                          _isLoading = true;

                          _searchError = null;
                          globalCityId = cityNameToId[selected]!;
                          _isPinsLoaded = false;
                          fetchcoords.fetchCoords(
                            mapController: _googleMapController,
                            isPinsLoaded: _isPinsLoaded,
                            cityCoordsCache: _cityCoordsCache,
                            getToken: _apiProvider.getToken,
                            createMarkers: _createMarkers,
                            onMarkersFetched: (markers, locations) {
                              setState(() {
                                _markers.addAll(markers);
                                _cachedMarkers = markers;
                                _cachedLocations = locations;
                              });
                            },
                            markPinsLoaded: () {
                              setState(() {
                                _isPinsLoaded = true;
                                _isLoading = false;
                              });
                            },
                          );
                        });
                      } else {
                        setState(() {
                          _searchError = 'Öyle bir şehir yok';
                        });
                      }
                    },
                    fieldViewBuilder:
                        (context, controller, focusNode, onEditingComplete) {
                      return TextField(
                        controller: controller,
                        focusNode: focusNode,
                        onChanged: (value) {
                          final input = value.trim().toLowerCase();
                          if (cityNameToId.containsKey(input)) {
                            setState(() {
                              _searchError = null;
                              globalCityId = cityNameToId[input]!;
                            });
                          }
                        },
                        onEditingComplete: onEditingComplete,
                        decoration: InputDecoration(
                          hintText: 'which city you want to explore?',
                          fillColor: Colors.white,
                          filled: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          errorText: _searchError,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          suffixIcon: const Icon(Icons.search),
                        ),
                      );
                    },
                  );
                },
              ),
      ),
      body: Stack(
        children: [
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
              onMapCreated: (GoogleMapController controller) {
                _googleMapController = controller;
              },
            ),
          ),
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
          if (_isRouteVisible)
            Positioned(
              top: 10,
              left: 10,
              child: ToggleButtons(
                isSelected: [_isWalking, !_isWalking],
                onPressed: (int index) {
                  _toggleTravelMode();
                },
                children: const [
                  Text("Pedestrian"),
                  Text("car"),
                ],
              ),
            ),
          if (_isRouteVisible)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black26, blurRadius: 5, spreadRadius: 2),
                  ],
                ),
                child: RouteLister(
                  orderedCoords: _orderedCoords,
                ),
              ),
            ),
          if (_isSliderVisible && _selectedLocation != null)
            Positioned(
              bottom: 0,
              left: MediaQuery.of(context).size.width * 0.07,
              top: 10,
              right: 0,
              child: SliderWidget(
                isOpen: _isSliderVisible,
                title: _selectedLocation?['name'] ?? "Test Başlık",
                activities: ["activity1", "activity2"],
                onClose: () {
                  setState(() {
                    _isSliderVisible = false;
                    _selectedLocation = null;
                  });
                },
                description:
                    _selectedLocation?['description'] ?? "Test description",
                imageUrl: _selectedLocation!['imageUrl'] ??
                    'lib/assets/defaultIcon.png',
                onShareActivity: _onShareActivityPressed,
              ),
            ),
        ],
      ),
    );
  }
}
