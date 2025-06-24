// ... importlar aynı
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter/cupertino.dart';
import 'package:routeappyeni/create_route/location_selector.dart';
import 'package:routeappyeni/create_route/getCoordsFromGlobalCityId.dart';
import 'package:routeappyeni/create_route/locations_permissions.dart';
import 'package:routeappyeni/globals.dart';
import 'custom_app_bar.dart';
import 'send_request_to_api.dart';

class CreateRouteScreen extends StatefulWidget {
  const CreateRouteScreen({super.key});
  @override
  State<CreateRouteScreen> createState() => _CreateRouteScreenState();
}

class _CreateRouteScreenState extends State<CreateRouteScreen> {
  final Set<Marker> _markers = {};
  GoogleMapController? _mapController;
  bool _showEndLocationSelector = false;

  final String _travelMode = 'walking';
  int? startCoordId;
  int? destinationCoordId;
  int lastClicked = 0;
  int _selectedInputMethod = 2;
  int _selectedDestinationInputMethod = 0;
  bool _isDestinationSelectionEnabled = false;

  List<Map<String, dynamic>> _mustIncludePlaces = [];

  final TextEditingController _locationCountController =
      TextEditingController(text: '8');
  final TextEditingController _latitudeController =
      TextEditingController(text: '');
  final TextEditingController _longitudeController =
      TextEditingController(text: '');
  final TextEditingController destinationLatController =
      TextEditingController(text: '');
  final TextEditingController destinationLngController =
      TextEditingController(text: '');

  bool _isButtonDisabled = false;

  CameraPosition get initialCameraPosition {
    final coords = getCoordsFromGlobalCityId(globalCityId);
    return CameraPosition(target: coords, zoom: 11.5);
  }

  @override
  void initState() {
    super.initState();
    _determineAndSetPosition();
    _latitudeController.addListener(() {
      addMarkerFromControllers(isDestination: false);
    });
    _longitudeController.addListener(() {
      addMarkerFromControllers(isDestination: false);
    });
    destinationLatController.addListener(() {
      addMarkerFromControllers(isDestination: true);
    });
  }

  Future<void> _determineAndSetPosition() async {
    final position = await determinePosition(context);
    if (position != null) {
      setState(() {
        _latitudeController.text = position.latitude.toString();
        _longitudeController.text = position.longitude.toString();
        _mapController?.animateCamera(
          CameraUpdate.newLatLng(
            LatLng(position.latitude, position.longitude),
          ),
        );
      });
    }
  }

  void addMarkerFromControllers({required bool isDestination}) {
    final lat = isDestination
        ? double.tryParse(destinationLatController.text)
        : double.tryParse(_latitudeController.text);
    final lng = isDestination
        ? double.tryParse(destinationLngController.text)
        : double.tryParse(_longitudeController.text);

    if (lat != null && lng != null) {
      final markerId = isDestination ? 'destination' : 'start';
      final markerColor =
          isDestination ? BitmapDescriptor.hueAzure : BitmapDescriptor.hueRed;

      setState(() {
        _markers.removeWhere((m) => m.markerId.value == markerId);
        _markers.add(
          Marker(
            markerId: MarkerId(markerId),
            position: LatLng(lat, lng),
            icon: BitmapDescriptor.defaultMarkerWithHue(markerColor),
          ),
        );
      });

      debugPrint(
          "📍 Marker oluşturuldu: $markerId (${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)})");
    } else {
      debugPrint("⚠️ Marker verisi eksik: lat=$lat, lng=$lng");
    }
  }

  void _handleMapTap(LatLng tappedPoint) {
    debugPrint("🗺️ Harita tıklandı: $tappedPoint");

    // İstersen bu noktada başka bir şey tetikleyebilirsin (örneğin bir callback)
    // ya da sadece lat/lng controller'lara yazılmasını sağlayabilirsin:
    setState(() {
      if (lastClicked == 1) {
        _latitudeController.text = tappedPoint.latitude.toString();
        _longitudeController.text = tappedPoint.longitude.toString();
      } else if (lastClicked == 2) {
        destinationLatController.text = tappedPoint.latitude.toString();
        destinationLngController.text = tappedPoint.longitude.toString();
      }
    });
  }

  void _clearStartLocation() {
    setState(() {
      _latitudeController.clear();
      _longitudeController.clear();
      lastClicked = 1;
      _markers.removeWhere((m) => m.markerId.value == 'start');
    });
  }

  void _clearDestinationLocation() {
    setState(() {
      destinationLatController.clear();
      destinationLngController.clear();
      lastClicked = 2;
      _markers.removeWhere((m) => m.markerId.value == 'destination');
    });
  }

  Future<void> _sendRequestToApi() async {
    setState(() => _isButtonDisabled = true);

    if (_selectedInputMethod == 2) {
      await _determineAndSetPosition();
    }

    if (_selectedInputMethod == 0 &&
        (_latitudeController.text.isEmpty ||
            _longitudeController.text.isEmpty ||
            (_latitudeController.text == '0.0' &&
                _longitudeController.text == '0.0'))) {
      _showMessage("Bir adres girmediniz veya adres tespit edilemedi!");
      return _enableButton();
    }

    if (_selectedInputMethod == 1 && _markers.isEmpty) {
      _showMessage("Haritadan bir başlangıç noktası seçmelisiniz!");
      return _enableButton();
    }

    if (_selectedInputMethod == 2 &&
        (_latitudeController.text.isEmpty ||
            _longitudeController.text.isEmpty)) {
      _showMessage("Mevcut konum alınamadı. İzinleri kontrol edin.");
      return _enableButton();
    }

    // 🔽 destination verilerini nullable olarak al
    final double? destinationLat = destinationLatController.text.isNotEmpty
        ? double.tryParse(destinationLatController.text)
        : null;
    final double? destinationLng = destinationLngController.text.isNotEmpty
        ? double.tryParse(destinationLngController.text)
        : null;

    final coords = await sendRouteRequestToApi(
      context: context,
      cityId: globalCityId ?? 1,
      latitude: double.tryParse(_latitudeController.text) ?? 0.0,
      longitude: double.tryParse(_longitudeController.text) ?? 0.0,
      locationCount: int.tryParse(_locationCountController.text) ?? 0,
      mode: _travelMode,
      mustIncludeIds: _mustIncludePlaces
          .map((place) => int.tryParse(place['id'].toString()) ?? 0)
          .toList(),
      destinationLat: destinationLat,
      destinationLng: destinationLng,
      startCoordId: startCoordId,
      destinationCoordId: destinationCoordId,
    );

    if (coords != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Rota başarıyla oluşturuldu!")),
      );
    }

    _enableButton();
  }

  void _enableButton() {
    setState(() => _isButtonDisabled = false);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: CustomAppBar(
        onCityChanged: () {
          final newTarget = getCoordsFromGlobalCityId(globalCityId);
          _mapController?.animateCamera(
            CameraUpdate.newCameraPosition(
              CameraPosition(target: newTarget, zoom: 12),
            ),
          );
        },
      ),
      body: Column(
        children: [
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.30,
            child: GoogleMap(
              onTap: _handleMapTap,
              markers: _markers,
              onMapCreated: (controller) => _mapController = controller,
              initialCameraPosition: initialCameraPosition,
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1) Pin temizleme fonksiyonu zaten var, kontrol et

                  CupertinoSegmentedControl<int>(
                    children: const {
                      0: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8),
                        child: Text('Enter a location'),
                      ),
                      1: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8),
                        child: Text('Pin on the map'),
                      ),
                      2: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8),
                        child: Text('Use current location'),
                      ),
                    },
                    groupValue: _selectedInputMethod,
                    onValueChanged: (int value) {
                      setState(() {
                        _selectedInputMethod = value;

                        if (value == 1) {
                          // Pin on map seçildi → lastClicked kırmızı
                          lastClicked = 1;

                          _markers
                              .removeWhere((m) => m.markerId.value == 'start');
                          _latitudeController.clear();
                          _longitudeController.clear();
                        } else {
                          // Pin on map değil → lastClicked yok
                          lastClicked = 0;

                          if (value == 2) {
                            _markers.removeWhere(
                                (m) => m.markerId.value == 'start');
                            _latitudeController.clear();
                            _longitudeController.clear();
                            _determineAndSetPosition();
                          }
                        }
                      });
                    },
                  ),

// 3) Kutucuğu, pin seçili ve Pin on the map seçilmişse göster

                  if (_latitudeController.text.isNotEmpty &&
                      _longitudeController.text.isNotEmpty &&
                      _markers.any((m) => m.markerId.value == 'start') &&
                      _selectedInputMethod == 1) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        border: Border.all(color: Colors.red),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: const [
                              Icon(Icons.location_on, color: Colors.red),
                              SizedBox(width: 8),
                              Text("Başlangıç konumu seçildi"),
                            ],
                          ),
                          GestureDetector(
                            onTap: _clearStartLocation,
                            child: const Icon(Icons.close, color: Colors.red),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 16),
                  if (_selectedInputMethod == 0) ...[
                    LocationSelectorWidget(
                      label: "Select start location:",
                      multiSelect: false,
                      onSelectionChanged: (selectedPlaces) {
                        if (selectedPlaces.isNotEmpty) {
                          final place = selectedPlaces.first;
                          // place içinden lat, lng, name vs. al
                          setState(() {
                            _latitudeController.text =
                                place['latitude'].toString();
                            _longitudeController.text =
                                place['longitude'].toString();
                            startCoordId = int.tryParse(place['id'].toString());
                          });
                        }
                      },
                    ),
                  ],
                  const SizedBox(height: 12),

                  // BURAYA location_count için textfield eklendi
                  Text(
                    "How many locations would you like to visit?",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: TextField(
                      controller: _locationCountController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),

                  LocationSelectorWidget(
                    label: "My routes must include places:",
                    multiSelect: true,
                    onSelectionChanged: (selectedPlaces) {
                      setState(() {
                        _mustIncludePlaces = selectedPlaces;
                      });
                    },
                  ),

                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      Switch(
                        value: _isDestinationSelectionEnabled,
                        onChanged: (bool value) {
                          if (value == true && _selectedInputMethod == 1) {
                            if (_latitudeController.text.isEmpty ||
                                _longitudeController.text.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        "Öncelikle haritadan başlangıç noktasını seçmelisiniz!")),
                              );
                              return;
                            }
                          }

                          setState(() {
                            _isDestinationSelectionEnabled = value;

                            if (value == true) {
                              // ✅ Toggle açıldı → mavi pin modu
                              lastClicked = 2;
                            } else {
                              // ✅ Toggle kapandı → temizle ve mod sıfırla
                              _clearDestinationLocation();
                              lastClicked = 0;
                            }
                          });
                        },
                      ),
                      const Text("Varış noktası seç"),
                    ],
                  ),
                  if (_isDestinationSelectionEnabled) ...[
                    const SizedBox(height: 8),
                    const Text(
                      "Destination Input Method",
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    CupertinoSegmentedControl<int>(
                      children: const {
                        0: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Text("Enter a location"),
                        ),
                        1: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Text("Pin on the map"),
                        ),
                        2: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Text("Use Current location"),
                        ),
                      },
                      groupValue: _selectedDestinationInputMethod,
                      onValueChanged: (int value) {
                        setState(() {
                          _selectedDestinationInputMethod = value;
                          _showEndLocationSelector = (value == 0);

                          if (value == 1) {
                            // Pin on map seçildi → Önce controller temizle
                            destinationLatController.clear();
                            destinationLngController.clear();

                            lastClicked = 2;
                          } else if (value == 2) {
                            // Mevcut konum seçildi → konumu al ve controllerlara ata
                            determinePosition(context).then((position) {
                              if (position != null) {
                                setState(() {
                                  destinationLatController.text =
                                      position.latitude.toString();
                                  destinationLngController.text =
                                      position.longitude.toString();

                                  debugPrint(
                                      "📍 Varış noktası mevcut konum olarak ayarlandı: $position");
                                });
                              }
                            });

                            lastClicked = 2;
                          } else {
                            // Diğerlerinde temizle
                            lastClicked = 0;
                            _clearDestinationLocation();
                          }
                        });
                      },
                    ),

// Burada gösterim
                    if (_selectedDestinationInputMethod == 0 &&
                        destinationLatController.text.isNotEmpty &&
                        destinationLngController.text.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          border: Border.all(color: Colors.blue),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: const [
                                Icon(Icons.flag, color: Colors.blue),
                                SizedBox(width: 8),
                                Text("Varış konumu seçildi"),
                              ],
                            ),
                            GestureDetector(
                              onTap: _clearDestinationLocation,
                              child:
                                  const Icon(Icons.close, color: Colors.blue),
                            ),
                          ],
                        ),
                      ),
                    ],

                    if (_showEndLocationSelector) ...[
                      LocationSelectorWidget(
                        label: "Select destination location:",
                        multiSelect: false,
                        onSelectionChanged: (selectedPlaces) {
                          if (selectedPlaces.isNotEmpty) {
                            final place = selectedPlaces.first;
                            setState(() {
                              destinationLatController.text =
                                  place['latitude'].toString();
                              destinationLngController.text =
                                  place['longitude'].toString();
                              destinationCoordId =
                                  int.tryParse(place['id'].toString());
                              debugPrint(
                                  "✅ destinationCoordId set edildi: $destinationCoordId");
                            });
                          }
                        },
                      ),
                    ],
                  ],
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: _isButtonDisabled ? null : _sendRequestToApi,
                    child: const Text("Create Route"),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
