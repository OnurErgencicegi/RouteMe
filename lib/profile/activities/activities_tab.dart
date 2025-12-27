import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';

// Helper dosyalarının da YENİ MODELİ kullandığından emin ol!
import 'package:routeappyeni/map+directions/map/custom_markers.dart';
import 'package:routeappyeni/map+directions/map/marker_helper.dart';

// ❌ ESKİ IMPORT SİLİNDİ
// import 'package:routeappyeni/profile/activities/activites_model.dart';

// ✅ YENİ IMPORT (Global Model - placeName burada var)
import 'package:routeappyeni/social/funciton/activity_model.dart';

import '/map+directions/slider.dart';
import 'package:routeappyeni/map+directions/map/share_activity.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';

class ActivitiesTab extends StatefulWidget {
  // Global ActivityModel Listesi
  final List<ActivityModel> activities;

  const ActivitiesTab({
    super.key,
    required this.activities,
  });

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
  }

  @override
  State<ActivitiesTab> createState() => _ActivitiesTabState();
}

class _ActivitiesTabState extends State<ActivitiesTab> {
  Set<Marker> _markers = {};
  GoogleMapController? _mapController;
  bool _isSliderVisible = false;

  // Seçilen aktivite (Global Model)
  ActivityModel? _selectedActivity;

  // Hiyerarşik Veri: { "Ülke Adı": { "Şehir Adı": [Aktiviteler] } }
  Map<String, Map<String, List<ActivityModel>>> _groupedActivities = {};

  // ⚡️ CACHE: ID'den İsim Bulma Sözlükleri
  Map<int, String> _cityIdToNameMap = {};
  Map<int, String> _countryIdToNameMap = {};
  Map<String, int> _countryNameToIdMap = {};

  final DraggableScrollableController _sheetController =
      DraggableScrollableController();

  static const double _sheetMinSize = 0.15;
  static const double _sheetMaxSize = 0.8;

  @override
  void dispose() {
    _sheetController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _prepareDataMaps();
    _initMapMarkers();
    _groupActivities();
  }

  @override
  void didUpdateWidget(covariant ActivitiesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activities != oldWidget.activities) {
      _initMapMarkers();
      _groupActivities();
    }
  }

  void _prepareDataMaps() {
    _cityIdToNameMap = cityNameToId.map((key, value) {
      return MapEntry(value, _capitalize(key));
    });
    _countryNameToIdMap = countryNameToId.map((key, value) {
      return MapEntry(_capitalize(key), value);
    });
    _countryIdToNameMap = countryNameToId.map((key, value) {
      return MapEntry(value, _capitalize(key));
    });
  }

  String _capitalize(String s) {
    if (s.isEmpty) return s;
    return "${s[0].toUpperCase()}${s.substring(1).toLowerCase()}";
  }

  void _groupActivities() {
    Map<String, Map<String, List<ActivityModel>>> tempGroup = {};

    for (var activity in widget.activities) {
      // Global Model'de countryId ve cityId null olabilir, kontrol ediyoruz
      String country =
          _countryIdToNameMap[activity.countryId ?? 0] ?? "Bilinmeyen Ülke";
      String city =
          _cityIdToNameMap[activity.cityId ?? 0] ?? "Bilinmeyen Şehir";

      if (!tempGroup.containsKey(country)) {
        tempGroup[country] = {};
      }

      if (!tempGroup[country]!.containsKey(city)) {
        tempGroup[country]![city] = [];
      }

      tempGroup[country]![city]!.add(activity);
    }

    setState(() {
      _groupedActivities = tempGroup;
    });
  }

  Future<void> _initMapMarkers() async {
    if (widget.activities.isEmpty) {
      if (mounted) setState(() => _markers = {});
      return;
    }

    await CustomMarkers.loadIcons();

    if (!mounted) return;

    // ⚠️ NOT: MarkerHelper dosyasının içindeki parametre tipini de
    // Global ActivityModel olarak güncellemen lazım yoksa burada hata verir!
    setState(() {
      _markers = MarkerHelper.createMarkersFromActivities(
        widget.activities,
        setState,
        onMarkerTap: (activity) {
          // ✅ placeName kullanımı doğru (Global Model)
          debugPrint("🟡 Tıklanan yer: ${activity.placeName}");

          _sheetController
              .animateTo(
            _sheetMinSize,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
          )
              .then((_) {
            if (mounted) {
              setState(() {
                _selectedActivity = activity;
                _isSliderVisible = true;
              });
            }
          });
        },
      );
    });

    _fitBounds();
  }

  void _fitBounds() {
    if (_mapController == null || widget.activities.isEmpty) return;

    final validActivities = widget.activities
        .where((a) => a.latitude != null && a.longitude != null)
        .toList();

    if (validActivities.isEmpty) return;

    double? minLat, maxLat, minLng, maxLng;

    for (var activity in validActivities) {
      final lat = activity.latitude!;
      final lng = activity.longitude!;

      if (minLat == null || lat < minLat) minLat = lat;
      if (maxLat == null || lat > maxLat) maxLat = lat;
      if (minLng == null || lng < minLng) minLng = lng;
      if (maxLng == null || lng > maxLng) maxLng = lng;
    }

    final bounds = LatLngBounds(
      southwest: LatLng(minLat!, minLng!),
      northeast: LatLng(maxLat!, maxLng!),
    );

    _mapController!.animateCamera(
      CameraUpdate.newLatLngBounds(bounds, 50.0),
    );
  }

  void _onMapCreated(GoogleMapController controller) {
    _mapController = controller;
    if (_markers.isNotEmpty) {
      Future.delayed(const Duration(milliseconds: 200), () {
        if (mounted) _fitBounds();
      });
    }
  }

  Future<void> _onShareActivityPressed() async {
    if (_selectedActivity != null) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          // ✅ Global Model'de 'activityId' yerine 'id' var
          builder: (_) => ShareActivityScreen(coordId: _selectedActivity!.id),
        ),
      );
    }
  }

  String _formatDate(String dateStr) {
    if (dateStr.isEmpty) return "";
    try {
      final date = DateTime.parse(dateStr);
      return DateFormat('dd MMM yyyy').format(date);
    } catch (e) {
      return dateStr;
    }
  }

  int? _getCountryIdByName(String countryName) {
    if (_countryNameToIdMap.containsKey(countryName)) {
      return _countryNameToIdMap[countryName];
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // 🗺️ HARİTA
          Positioned.fill(
            child: GoogleMap(
              mapType: MapType.normal,
              initialCameraPosition: CameraPosition(
                target:
                    cityNameToCoords['istanbul'] ?? const LatLng(39.1, 35.2),
                zoom: 5.0,
              ),
              markers: _markers,
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              mapToolbarEnabled: false,
              compassEnabled: false,
              onMapCreated: _onMapCreated,
              gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
                Factory<OneSequenceGestureRecognizer>(
                  () => EagerGestureRecognizer(),
                ),
              },
              onTap: (_) {
                if (_isSliderVisible) {
                  setState(() {
                    _isSliderVisible = false;
                    _selectedActivity = null;
                  });
                }
              },
            ),
          ),

          // KONUM SAYACI
          if (!_isSliderVisible)
            Positioned(
              bottom: MediaQuery.of(context).size.height * _sheetMinSize + 20,
              left: 20,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.7),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: Colors.white24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.public,
                        color: Colors.blueAccent, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      "${_markers.length} Konum",
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // 📂 LİSTE (Sheet)
          DraggableScrollableSheet(
            controller: _sheetController,
            initialChildSize: _sheetMinSize,
            minChildSize: _sheetMinSize,
            maxChildSize: _sheetMaxSize,
            builder: (BuildContext context, ScrollController scrollController) {
              return Container(
                decoration: BoxDecoration(
                  color: Colors.grey[50],
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(20)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 10,
                      spreadRadius: 2,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        margin: const EdgeInsets.only(top: 8, bottom: 8),
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey[300],
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                      child: Row(
                        children: [
                          const Icon(Icons.beenhere_rounded,
                              color: Colors.orange, size: 24),
                          const SizedBox(width: 10),
                          Text(
                            "Places I have been!",
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.blueGrey[800],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, indent: 20, endIndent: 20),
                    Expanded(
                      child: _groupedActivities.isEmpty
                          ? const Center(child: Text("Henüz bir aktivite yok."))
                          : ListView.builder(
                              controller: scrollController,
                              padding: EdgeInsets.zero,
                              itemCount: _groupedActivities.keys.length,
                              itemBuilder: (context, index) {
                                String countryName =
                                    _groupedActivities.keys.elementAt(index);
                                Map<String, List<ActivityModel>> cities =
                                    _groupedActivities[countryName]!;
                                int? countryId =
                                    _getCountryIdByName(countryName);
                                String assetPath =
                                    'assets/country_flags/$countryId.png';

                                return Theme(
                                  data: Theme.of(context).copyWith(
                                      dividerColor: Colors.transparent),
                                  child: ExpansionTile(
                                    initiallyExpanded: true,
                                    leading: ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: (countryId != null)
                                          ? Image.asset(assetPath,
                                              width: 32,
                                              height: 24,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) =>
                                                  Container(
                                                      width: 32,
                                                      height: 24,
                                                      color:
                                                          Colors.grey.shade300,
                                                      child: const Center(
                                                          child: Text("🏳️",
                                                              style: TextStyle(
                                                                  fontSize:
                                                                      14)))))
                                          : Container(
                                              width: 32,
                                              height: 24,
                                              color: Colors.grey.shade300,
                                              child: const Center(
                                                  child: Text("🏳️",
                                                      style: TextStyle(
                                                          fontSize: 14)))),
                                    ),
                                    title: Text(countryName,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16)),
                                    childrenPadding:
                                        const EdgeInsets.only(left: 10),
                                    children: cities.keys.map((city) {
                                      List<ActivityModel> acts = cities[city]!;
                                      return ExpansionTile(
                                        leading: const Icon(Icons.location_city,
                                            color: Colors.blueGrey, size: 20),
                                        title: Text(city,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 15)),
                                        children: acts.map((activity) {
                                          return Container(
                                            margin: const EdgeInsets.only(
                                                bottom: 8, right: 16, left: 16),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              boxShadow: [
                                                BoxShadow(
                                                    color: Colors.grey
                                                        .withOpacity(0.1),
                                                    blurRadius: 4,
                                                    offset: const Offset(0, 2)),
                                              ],
                                            ),
                                            child: ListTile(
                                              contentPadding:
                                                  const EdgeInsets.all(8),
                                              leading: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                child: Image.network(
                                                  // ✅ placeImageUrl kullanımı
                                                  activity.placeImageUrl
                                                          .isNotEmpty
                                                      ? activity.placeImageUrl
                                                      : "https://via.placeholder.com/150",
                                                  width: 60, height: 60,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) =>
                                                      Container(
                                                          width: 60,
                                                          height: 60,
                                                          color:
                                                              Colors.grey[200],
                                                          child: const Icon(Icons
                                                              .image_not_supported)),
                                                ),
                                              ),
                                              // ✅ placeName kullanımı
                                              title: Text(
                                                activity.placeName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 14),
                                              ),
                                              subtitle: Text(
                                                  _formatDate(
                                                      activity.createdAt),
                                                  style: const TextStyle(
                                                      fontSize: 12)),
                                              onTap: () {
                                                if (activity.latitude != null &&
                                                    activity.longitude !=
                                                        null) {
                                                  _mapController?.animateCamera(
                                                      CameraUpdate.newLatLngZoom(
                                                          LatLng(
                                                              activity
                                                                  .latitude!,
                                                              activity
                                                                  .longitude!),
                                                          16));
                                                  _sheetController
                                                      .animateTo(_sheetMinSize,
                                                          duration:
                                                              const Duration(
                                                                  milliseconds:
                                                                      300),
                                                          curve:
                                                              Curves.easeInOut)
                                                      .then((_) {
                                                    if (mounted) {
                                                      setState(() {
                                                        _selectedActivity =
                                                            activity;
                                                        _isSliderVisible = true;
                                                      });
                                                    }
                                                  });
                                                }
                                              },
                                            ),
                                          );
                                        }).toList(),
                                      );
                                    }).toList(),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              );
            },
          ),

          // 🎚️ SLIDER
          if (_isSliderVisible && _selectedActivity != null)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              top: 10,
              child: SliderWidget(
                isOpen: _isSliderVisible,
                // ✅ placeName kullanımı
                title: _selectedActivity!.placeName,
                activities: const ["Görüntülenen Aktivite"],
                description: "Bu aktivite hakkında detaylar...",
                // ✅ placeImageUrl kullanımı
                imageUrl: _selectedActivity!.placeImageUrl.isNotEmpty
                    ? _selectedActivity!.placeImageUrl
                    : 'lib/assets/defaultIcon.png',
                onClose: () {
                  setState(() {
                    _isSliderVisible = false;
                    _selectedActivity = null;
                  });
                },
                onShareActivity: _onShareActivityPressed,
              ),
            ),
        ],
      ),
    );
  }
}
