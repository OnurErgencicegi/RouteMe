import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

// 👇 BU İKİSİ MUTLAKA EKLENMELİ (Yolları projene göre kontrol et)
import 'package:routeappyeni/map+directions/map/custom_markers.dart';
import 'package:routeappyeni/map+directions/map/marker_helper.dart';

class GlobeTab extends StatefulWidget {
  // ARTIK HAZIR MARKER ALMIYORUZ, HAM VERİ ALIYORUZ
  // Çünkü MarkerHelper ham veriyi alıp kendisi marker'a çevirecek.
  final List<Map<String, dynamic>> moments;

  const GlobeTab({super.key, required this.moments});

  @override
  State<GlobeTab> createState() => _GlobeTabState();
}

class _GlobeTabState extends State<GlobeTab> {
  GoogleMapController? _mapController;
  Set<Marker> _markers = {}; // Markerları burada tutacağız

  @override
  void initState() {
    super.initState();
    _initMapMarkers();
  }

  Future<void> _initMapMarkers() async {
    // 1. İkonların yüklü olduğundan emin ol (Map.dart mantığı)
    await CustomMarkers.loadIcons();

    // 2. MarkerHelper kullanarak markerları oluştur (Map.dart mantığı)
    // Bu fonksiyon type_id'ye bakar, ikonu seçer, her şeyi ayarlar.
    if (mounted) {
      setState(() {
        _markers = MarkerHelper.createMarkers(
          widget.moments,
          [], // Cache listesi (boş verebiliriz)
          (selectedLocation) {
            // Marker'a tıklanınca ne olsun? (Şimdilik boş, istersen print yaz)
            debugPrint("Tıklanan yer: ${selectedLocation['name']}");
          },
          setState, // setState fonksiyonunu gönderiyoruz
        );
      });
    }
  }

  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          GoogleMap(
            mapType: MapType.normal,

            // Türkiye Merkezli
            initialCameraPosition: const CameraPosition(
              target: LatLng(39.1, 35.2),
              zoom: 5.2,
            ),

            // 👇 MARKERHELPER'DAN GELEN MARKERLAR
            markers: _markers,

            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            compassEnabled: false,
            onMapCreated: _onMapCreated,
          ),

          // --- Alt Bilgi Kutusu ---
          Positioned(
            bottom: 40,
            left: 20,
            right: 20,
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.7),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: Colors.white24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.public,
                        color: Colors.blueAccent, size: 20),
                    const SizedBox(width: 10),
                    Text(
                      "${_markers.length} Konum İşaretlendi", // Marker sayısını göster
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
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
