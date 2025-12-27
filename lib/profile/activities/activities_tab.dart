import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';

import 'package:routeappyeni/map+directions/map/custom_markers.dart';
import 'package:routeappyeni/map+directions/map/marker_helper.dart';
import 'package:routeappyeni/profile/activities/activites_model.dart';
import '/map+directions/slider.dart';
import 'package:routeappyeni/map+directions/map/share_activity.dart';

// 🔥 SENİN MODEL DOSYAN
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';

class ActivitiesTab extends StatefulWidget {
  final List<ActivityModel> activities;

  const ActivitiesTab({
    super.key,
    required this.activities,
  });

  @override
  State<ActivitiesTab> createState() => _ActivitiesTabState();
}

class _ActivitiesTabState extends State<ActivitiesTab> {
  Set<Marker> _markers = {};
  GoogleMapController? _mapController;

  bool _isSliderVisible = false;
  ActivityModel? _selectedActivity;

  Map<String, Map<String, List<ActivityModel>>> _groupedActivities = {};

  Map<int, String> _cityIdToNameMap = {};
  Map<int, String> _countryIdToNameMap = {};
  Map<String, int> _countryNameToIdMap = {};

  final DraggableScrollableController _sheetController =
      DraggableScrollableController();

  // 🔥 Panel Boyutları
  final double _sheetMinSize = 0.27;
  final double _sheetMaxSize = 0.6;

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
    _cityIdToNameMap =
        cityNameToId.map((key, value) => MapEntry(value, _capitalize(key)));
    _countryNameToIdMap =
        countryNameToId.map((key, value) => MapEntry(_capitalize(key), value));
    _countryIdToNameMap =
        countryNameToId.map((key, value) => MapEntry(value, _capitalize(key)));
  }

  String _capitalize(String s) {
    if (s.isEmpty) return s;
    return "${s[0].toUpperCase()}${s.substring(1).toLowerCase()}";
  }

  void _groupActivities() {
    Map<String, Map<String, List<ActivityModel>>> tempGroup = {};

    for (var activity in widget.activities) {
      String country =
          _countryIdToNameMap[activity.countryId] ?? "Bilinmeyen Ülke";
      String city = _cityIdToNameMap[activity.cityId] ?? "Bilinmeyen Şehir";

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

    setState(() {
      _markers = MarkerHelper.createMarkersFromActivities(
        widget.activities,
        setState,
        onMarkerTap: (activity) {
          debugPrint("🟡 Marker Tıklandı: ${activity.name}");
          setState(() {
            _selectedActivity = activity;
            _isSliderVisible = true;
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
          builder: (_) =>
              ShareActivityScreen(coordId: _selectedActivity!.activityId),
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

  void _toggleSheet() {
    if (_sheetController.size < 0.35) {
      _sheetController.animateTo(
        _sheetMaxSize,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      _sheetController.animateTo(
        _sheetMinSize,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // -------------------------------------------------------
          // 🗺️ KATMAN 1: TAM EKRAN HARİTA
          // -------------------------------------------------------
          Positioned.fill(
            child: GoogleMap(
              mapType: MapType.normal,
              // 🔥 Logoyu gizlemek için negatif padding veriyoruz veya
              // slider açıkken 0, kapalıyken çok aşağıda bırakıyoruz.
              // Google Maps logosunu tamamen kaldırmak yasal olarak mümkün değil
              // ama "padding: EdgeInsets.only(bottom: -50)" gibi hileler bazen işe yarar.
              // Ancak en temiz yöntem, panelin onu kapatmasıdır.
              // Burada panelin altına itmek yerine 0 vererek panelin üstüne binmesini engelliyoruz.
              padding: EdgeInsets.zero,
              initialCameraPosition: CameraPosition(
                target:
                    cityNameToCoords['istanbul'] ?? const LatLng(39.1, 35.2),
                zoom: 5.0,
              ),
              markers: _markers,
              myLocationButtonEnabled: false, // Konum butonu kapalı
              zoomControlsEnabled: false, // Zoom butonları kapalı
              mapToolbarEnabled: false, // Harita araç çubuğu kapalı
              compassEnabled: false, // Pusula kapalı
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

          // -------------------------------------------------------
          // 📂 KATMAN 2: PLACES I HAVE BEEN (Panel)
          // -------------------------------------------------------
          Visibility(
            visible: !_isSliderVisible,
            child: DraggableScrollableSheet(
              controller: _sheetController,
              initialChildSize: _sheetMinSize,
              minChildSize: _sheetMinSize,
              maxChildSize: _sheetMaxSize,
              snap: true,
              snapSizes: [_sheetMinSize, _sheetMaxSize],
              builder:
                  (BuildContext context, ScrollController scrollController) {
                return Container(
                  padding: const EdgeInsets.only(bottom: 60),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(24)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 10,
                        spreadRadius: 2,
                        offset: const Offset(0, -2),
                      ),
                    ],
                  ),
                  child: CustomScrollView(
                    controller: scrollController,
                    slivers: [
                      // Başlık
                      SliverToBoxAdapter(
                        child: GestureDetector(
                          onTap: _toggleSheet,
                          behavior: HitTestBehavior.opaque,
                          child: Column(
                            children: [
                              Center(
                                child: Container(
                                  margin:
                                      const EdgeInsets.only(top: 12, bottom: 8),
                                  width: 40,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: Colors.grey[300],
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 20, vertical: 8),
                                child: Row(
                                  children: [
                                    const Icon(Icons.beenhere_rounded,
                                        color: Colors.orange, size: 24),
                                    const SizedBox(width: 10),
                                    const Text(
                                      "Places I have been!",
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF37474F),
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      "${_markers.length} Yer",
                                      style: TextStyle(
                                        color: Colors.grey[600],
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Divider(height: 1),
                            ],
                          ),
                        ),
                      ),

                      // Liste
                      _groupedActivities.isEmpty
                          ? const SliverFillRemaining(
                              child: Center(
                                  child: Text("Henüz bir aktivite yok.")),
                            )
                          : SliverList(
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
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
                                      initiallyExpanded: false,
                                      leading: ClipRRect(
                                        borderRadius: BorderRadius.circular(4),
                                        child: (countryId != null)
                                            ? Image.asset(assetPath,
                                                width: 32,
                                                height: 24,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, __, ___) =>
                                                    const SizedBox())
                                            : const SizedBox(),
                                      ),
                                      title: Text(countryName,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 16)),
                                      children: cities.keys.map((city) {
                                        List<ActivityModel> acts =
                                            cities[city]!;
                                        return ExpansionTile(
                                          leading: const Icon(
                                              Icons.location_city,
                                              size: 18,
                                              color: Colors.blueGrey),
                                          title: Text(city,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 15)),
                                          children: acts.map((activity) {
                                            return ListTile(
                                              contentPadding:
                                                  const EdgeInsets.only(
                                                      left: 40, right: 16),
                                              leading: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                child: Image.network(
                                                  activity.imageUrl.isNotEmpty
                                                      ? activity.imageUrl
                                                      : "",
                                                  width: 40,
                                                  height: 40,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) =>
                                                      Container(
                                                          width: 40,
                                                          height: 40,
                                                          color:
                                                              Colors.grey[200]),
                                                ),
                                              ),
                                              title: Text(activity.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis),
                                              subtitle: Text(_formatDate(
                                                  activity.createdAt)),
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
                                                }
                                                setState(() {
                                                  _selectedActivity = activity;
                                                  _isSliderVisible = true;
                                                });
                                              },
                                            );
                                          }).toList(),
                                        );
                                      }).toList(),
                                    ),
                                  );
                                },
                                childCount: _groupedActivities.keys.length,
                              ),
                            ),
                    ],
                  ),
                );
              },
            ),
          ),

          // -------------------------------------------------------
          // 🎚️ KATMAN 3: SLIDER
          // -------------------------------------------------------
          if (_isSliderVisible && _selectedActivity != null)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              top: 10,
              child: SliderWidget(
                isOpen: _isSliderVisible,
                title: _selectedActivity!.name,
                activities: const ["Görüntülenen Aktivite"],
                description: "Bu aktivite hakkında detaylar...",
                imageUrl: _selectedActivity!.imageUrl.isNotEmpty
                    ? _selectedActivity!.imageUrl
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
