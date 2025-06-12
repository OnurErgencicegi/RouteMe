import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter/cupertino.dart';
import 'package:geolocator/geolocator.dart';
import 'package:routeappyeni/create_route/getCoordsFromGlobalCityId.dart';
import 'package:routeappyeni/globals.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../flask_request/api_provider.dart';
import 'custom_app_bar.dart';

class CreateRouteScreen extends StatefulWidget {
  const CreateRouteScreen({super.key});

  @override
  State<CreateRouteScreen> createState() => _CreateRouteScreenState();
}

class _CreateRouteScreenState extends State<CreateRouteScreen> {
  CameraPosition get initialCameraPosition {
    final coords = getCoordsFromGlobalCityId(globalCityId);
    return CameraPosition(
      target: coords,
      zoom: 11.5,
    );
  }

  final Set<Marker> _markers = {};

  String _travelMode = 'walking';
  final String baseUrl = ApiProvider().baseUrl;
  int _selectedInputMethod = 2; // 2: Mevcut konum varsayılan
  //
  //
  final TextEditingController _controller = TextEditingController();
  List<Map<String, dynamic>> _mustIncludePlaces = [];
  List<Map<String, dynamic>> _suggestions = [];
  bool _showSuggestions = false;

//

  final TextEditingController _locationCountController =
      TextEditingController(text: '8');
  final TextEditingController _latitudeController =
      TextEditingController(text: '');
  final TextEditingController _longitudeController =
      TextEditingController(text: '');

  bool _isButtonDisabled = false;

  @override
  void initState() {
    super.initState();
    _determinePosition(); // Mevcut konumu başta al
  }

  Future<void> _determinePosition() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Konum servisleri açık değil.')),
      );
      return;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Konum izni reddedildi.')),
        );
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Konum izni kalıcı olarak reddedildi.')),
      );
      return;
    }

    final Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high);

    setState(() {
      _latitudeController.text = position.latitude.toString();
      _longitudeController.text = position.longitude.toString();

      _mapController?.animateCamera(CameraUpdate.newLatLng(
        LatLng(position.latitude, position.longitude),
      ));
    });
  }

  void _fetchSuggestions(String query) async {
    if (globalCityId == null) {
      // cityId boşsa herhangi bir istek yapma
      setState(() {
        _suggestions = [];
        _showSuggestions = false;
      });
      return;
    }

    final response = await Supabase.instance.client
        .from('coords')
        .select('id, name, imageUrl, city_id')
        .ilike('name', '%$query%')
        .eq('city_id', globalCityId!); // Şehir ID filtresi

    setState(() {
      _suggestions = List<Map<String, dynamic>>.from(response);
      _showSuggestions = true;
    });
  }

  void _handleMapTap(LatLng tappedPoint) {
    setState(() {
      _markers.clear();
      _markers.add(
        Marker(
          markerId: const MarkerId('selected-location'),
          position: tappedPoint,
        ),
      );
      _latitudeController.text = tappedPoint.latitude.toString();
      _longitudeController.text = tappedPoint.longitude.toString();
    });
  }

  Future<void> _sendRequestToApi() async {
    setState(() {
      _isButtonDisabled = true;
    });

    if (_selectedInputMethod == 2) {
      await _determinePosition();
    }

    if (_selectedInputMethod == 0) {
      if (_latitudeController.text.isEmpty ||
          _longitudeController.text.isEmpty ||
          (_latitudeController.text == '0.0' &&
              _longitudeController.text == '0.0')) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content:
                  Text("Bir adres girmediniz veya adres tespit edilemedi!")),
        );
        setState(() {
          _isButtonDisabled = false;
        });
        return;
      }
    } else if (_selectedInputMethod == 1) {
      if (_markers.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text("Haritadan bir başlangıç noktası seçmelisiniz!")),
        );
        setState(() {
          _isButtonDisabled = false;
        });
        return;
      }
    } else if (_selectedInputMethod == 2) {
      if (_latitudeController.text.isEmpty ||
          _longitudeController.text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text("Mevcut konum alınamadı. İzinleri kontrol edin.")),
        );
        setState(() {
          _isButtonDisabled = false;
        });
        return;
      }
    }

    const FlutterSecureStorage secureStorage = FlutterSecureStorage();
    String? token = await secureStorage.read(key: 'token');

    if (token == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("No token found!")),
      );
      setState(() {
        _isButtonDisabled = false;
      });
      return;
    }

    final Map<String, dynamic> requestBody = {
      "city_id": globalCityId, // globalCityId değişkenini kullanıyoruz
      "latitude": double.tryParse(_latitudeController.text) ?? 0.0,
      "longitude": double.tryParse(_longitudeController.text) ?? 0.0,
      "location_count": int.tryParse(_locationCountController.text) ?? 0,
      "mode": _travelMode,
      "must_include_ids": _mustIncludePlaces
          .map((place) => int.tryParse(place['id'].toString()) ?? 0)
          .toList(),
    };

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/calculate_route'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode(requestBody),
      );

      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);

        if (responseData.containsKey("route")) {
          List<dynamic> routeData = responseData["route"];

          List<LatLng> coordinates = [];
          for (var point in routeData) {
            coordinates.add(LatLng(point["lat"], point["lng"]));
          }

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Rota başarıyla oluşturuldu!")),
          );
        } else {
          throw Exception("API'den geçerli rota verisi alınamadı.");
        }
      } else {
        throw Exception("API'den geçerli yanıt alınamadı.");
      }
    } catch (e) {
      print("Hata: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Bir hata oluştu. Lütfen tekrar deneyin.")),
      );
    } finally {
      setState(() {
        _isButtonDisabled = false;
      });
    }
  }

  GoogleMapController? _mapController;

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
                onMapCreated: (controller) {
                  _mapController = controller;
                },
                initialCameraPosition: CameraPosition(
                  target: getCoordsFromGlobalCityId(globalCityId),
                  zoom: 12,
                ),
                // diğer parametreler
              )),
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: CupertinoSegmentedControl<int>(
              children: const {
                0: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Text('Enter an adress'),
                ),
                1: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Text('pin on the map'),
                ),
                2: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Text('Current location'),
                ),
              },
              groupValue: _selectedInputMethod,
              onValueChanged: (int value) {
                setState(() {
                  debugPrint("Selected value: $value");
                  _selectedInputMethod = value;
                  if (value == 2) {
                    _determinePosition();
                  }
                });
              },
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    if (_selectedInputMethod == 0) ...[
                      TextField(
                        controller: _latitudeController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Latitude',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _longitudeController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Longitude',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                    if (_selectedInputMethod == 1) ...[
                      const Text(
                        "Select a location on the map.",
                        style: TextStyle(fontSize: 16),
                      ),
                    ],
                    if (_selectedInputMethod == 2) ...[
                      const Text(
                        "Current location will be used.",
                        style: TextStyle(fontSize: 16),
                      ),
                    ],
                    const SizedBox(height: 16),
                    TextField(
                      controller: _locationCountController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'how many places you want to visit? (0-20)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    /////////////////////////////////////////////////////////////////////////////////////////////////////

                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        "My route must include this place:",
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.normal),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          controller: _controller,
                          decoration: const InputDecoration(
                            labelText: 'choose a place',
                            border: OutlineInputBorder(),
                          ),
                          // Kullanıcı yazdıkça filtreleme için
                          onChanged: (value) {
                            _fetchSuggestions(value);
                          },
                          // Inputa tıklanınca öneri listesi açılsın
                          onTap: () {
                            _fetchSuggestions(_controller.text);
                          },
                        ),
                        if (_showSuggestions)
                          Container(
                            height: 200,
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey.shade300),
                              borderRadius: BorderRadius.circular(8),
                              color: Colors.white,
                            ),
                            child: ListView.builder(
                              itemCount: _suggestions.length,
                              itemBuilder: (context, index) {
                                final place = _suggestions[index];
                                return ListTile(
                                  leading: CachedNetworkImage(
                                    imageUrl: place['imageUrl'],
                                    width: 40,
                                    height: 40,
                                    fit: BoxFit.cover,
                                  ),
                                  title: Text(place['name']),
                                  onTap: () {
                                    setState(() {
                                      // Eğer bu yer zaten eklenmemişse
                                      if (!_mustIncludePlaces
                                          .any((p) => p['id'] == place['id'])) {
                                        _mustIncludePlaces =
                                            List.from(_mustIncludePlaces)
                                              ..add({
                                                'id': place['id'], // ID burada!
                                                'name': place['name'],
                                                'imageUrl': place['imageUrl'],
                                              });

                                        // Listenin sıralanması
                                        _mustIncludePlaces.sort((a, b) =>
                                            a['name'].compareTo(b['name']));
                                      }

                                      _controller.clear();
                                      _showSuggestions = false;
                                    });

                                    // Listenin tamamını yazdırma
                                    print("updated list:");
                                    _mustIncludePlaces.forEach((place) {
                                      print(
                                          "ID: ${place['id']}, Name: ${place['name']}");
                                    });

                                    // Kullanıcıya Snackbar ile eklenen öğeyi bildirme
                                    ScaffoldMessenger.of(context)
                                        .showSnackBar(SnackBar(
                                      content: Text(
                                          "${place['name']} added succesfuly!"),
                                      duration: Duration(seconds: 2),
                                    ));
                                  },
                                );
                              },
                            ),
                          ),
                      ],
                    ),

                    ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: 0,
                        maxHeight: 300, // veya daha büyük bir değer
                      ),
                      child: SingleChildScrollView(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _mustIncludePlaces.map((place) {
                            return Container(
                              width: 250,
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey),
                                borderRadius: BorderRadius.circular(10),
                                color: Colors.white,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: CachedNetworkImage(
                                      imageUrl: place['imageUrl'],
                                      width: 40,
                                      height: 40,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(place['name']),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.close),
                                    onPressed: () {
                                      setState(() {
                                        // Yeni bir referansla silme işlemi
                                        _mustIncludePlaces =
                                            List.from(_mustIncludePlaces)
                                              ..remove(place);
                                      });
                                    },
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),

                    ///////////////////////////////////////////////////////////////////////////////////////////////////////////
                    const SizedBox(height: 20),
                    ElevatedButton(
                        onPressed: _isButtonDisabled ? null : _sendRequestToApi,
                        child: const Text("create route")),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
