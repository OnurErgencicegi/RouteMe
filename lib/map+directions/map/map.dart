import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:routeappyeni/flask_request/api_service.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';
import 'package:routeappyeni/map+directions/map/coord_range_listener.dart';
import 'dart:convert';
import 'package:routeappyeni/map+directions/map/custom_markers.dart';
import 'package:http/http.dart' as http;
import 'package:routeappyeni/map+directions/directions_service/route_polylines.dart';
import 'package:routeappyeni/map+directions/map/fetch_coords.dart'
    as fetchcoords;
import 'package:routeappyeni/map+directions/map/share_activity.dart';
import 'package:routeappyeni/route_lister.dart';
import 'package:routeappyeni/map+directions/directions_service/route_bounders.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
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
    _cachedMarkers.clear(); // 🔥 Marker cache'i sil
    _isPinsLoaded = false; // 🔁 Marker yüklenme durumu sıfırla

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
      await _loadRoute();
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
        context: context, // burada context veriyoruz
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
          orElse: () => const MapEntry('istanbul', 1), // default fallback
        );
        debugPrint("🌍 Şehir bulundu: $cityName -> id: ${matchedEntry.value}");
        return matchedEntry.value;
      } else {
        debugPrint("⚠️ Placemarks boş, default city_id dönülüyor.");
        return 1;
      }
    } catch (e) {
      debugPrint("❌ Şehir belirlenemedi: $e");
      return 1; // default Istanbul
    }
  }

// cityId -> koordinatlar map'i (önbellek)
  final Map<int, List<Map<String, dynamic>>> _cityCoordsCache = {};

  Set<Marker> _createMarkers(List<Map<String, dynamic>> locations) {
    // Her zaman _cachedLocations'ı güncel tut ve markerları sadece oradan üret
    if (locations.isNotEmpty) {
      _cachedLocations = List<Map<String, dynamic>>.from(locations);
      debugPrint(
          "✅ _cachedLocations güncellendi, ${_cachedLocations.length} adet konum");
    } else if (_cachedLocations.isEmpty) {
      debugPrint(
          "⚠️ Hem locations hem _cachedLocations boş, marker oluşturulamadı");
      return {};
    } else {
      debugPrint(
          "ℹ️ Yeni location gelmedi, mevcut _cachedLocations kullanılacak");
    }

    return _cachedLocations.map((loc) {
      final dynamic rawTypeId = loc['type_id'];
      final int typeId = (rawTypeId is int) ? rawTypeId : 1;

      return Marker(
        markerId: MarkerId(
            '_${loc['id']}_${loc['name']}_${loc['latitude']}_${loc['longitude']}'),
        position: LatLng(loc['latitude'], loc['longitude']),
        icon: CustomMarkers.getIconByTypeId(typeId),
        anchor: const Offset(0.5, 1.0),
        onTap: () {
          debugPrint("🟡 Marker tapped: id=${loc['id']}, name=${loc['name']}");

          setState(() {
            _selectedLocation = loc;
            _isSliderVisible = true;

            debugPrint("✅ _selectedLocation set, slider açıldı");
          });
        },
        infoWindow: InfoWindow.noText,
      );
    }).toSet();
  }

// _cachedLocations için sınıf düzeyinde liste tanımla:

  Future<void> _loadRoute() async {
    if (widget.routeId == null) return;

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Lütfen konum servislerini açın')),
        );
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Konum izni gerekli')),
          );
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Konum izni kalıcı olarak reddedildi')),
        );
        return;
      }

      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      String token = await _apiProvider.getToken();
      Uri uri = _apiProvider.getPlayRouteUri(
        routeId: widget.routeId!,
        currentLat: position.latitude,
        currentLng: position.longitude,
      );

      final response =
          await http.get(uri, headers: {'Authorization': 'Bearer $token'});

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        List<Map<String, dynamic>> orderedCoords =
            List<Map<String, dynamic>>.from(data['ordered_coords']);
        orderedCoords.sort((a, b) => a['order'].compareTo(b['order']));

        List<LatLng> newRouteCoordinates = orderedCoords
            .map((coord) => LatLng(coord['latitude'], coord['longitude']))
            .toList();
        final newPolylines = await RoutePolylines.createPolylines(
            newRouteCoordinates, _isWalking ? "walking" : "driving");
        final newMarkers =
            RoutePolylines.createMarkers(newRouteCoordinates, orderedCoords);

        setState(() {
          _polylines.clear();
          _markers.clear();
          _polylines.addAll(newPolylines);
          _markers.addAll(newMarkers);
          _orderedCoords = orderedCoords;
          routeCoordinates = newRouteCoordinates;
          _isRouteVisible = true;
          _isLoading = false;
        });

        if (_googleMapController != null) {
          LatLngBounds bounds =
              RouteBounders.getRouteBounds(newRouteCoordinates);
          _googleMapController
              ?.animateCamera(CameraUpdate.newLatLngBounds(bounds, 50));
        }
      } else {
        debugPrint("Failed to get route data. Status: ${response.statusCode}");
      }
    } catch (e, stackTrace) {
      debugPrint("Error loading route: $e");
      debugPrint("Stack Trace: $stackTrace");
    }
  }

  Future<void> _toggleTravelMode() async {
    setState(() {
      _isWalking = !_isWalking;
    });

    if (_isRouteVisible && _orderedCoords.isNotEmpty) {
      await _loadRoute();
    }
  }

  Future<void> _onShareActivityPressed() async {
    debugPrint("Slider içindeki Share butonuna basıldı!");
    debugPrint(_rangeListener.activeMarkers.toString());

    final selectedId = _selectedLocation?['id'];
    if (selectedId != null &&
        _rangeListener.activeMarkers.contains(selectedId)) {
      debugPrint("✅ Bu lokasyon aktif markerlar içinde!");

      // ShareActivityScreen'e geçiş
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
                          globalCityId = cityNameToId[
                              selected]!; //  global değişken güncelleniyor
                          _isPinsLoaded =
                              false; // Yeni şehir için pinleri yeniden yükle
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
                onShareActivity: _onShareActivityPressed, // Burası çok önemli!
              ),
            ),
        ],
      ),
    );
  }
}
