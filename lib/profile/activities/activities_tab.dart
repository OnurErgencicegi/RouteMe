// 📁 lib/profile/activities/activities_tab.dart

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:sliding_up_panel/sliding_up_panel.dart';

import 'package:routeappyeni/map+directions/map/custom_markers.dart';
import 'package:routeappyeni/map+directions/map/marker_helper.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';

class ActivitiesTab extends StatefulWidget {
  final List<ActivityModel> activities;

  const ActivitiesTab({super.key, required this.activities});

  @override
  State<ActivitiesTab> createState() => _ActivitiesTabState();
}

class _ActivitiesTabState extends State<ActivitiesTab> {
  final PanelController _panelController = PanelController();
  GoogleMapController? _mapController;
  Set<Marker> _markers = {};

  static const double _collapsedHeight = 64;

  Map<String, Map<String, List<ActivityModel>>> _groupedActivities = {};
  Map<int, String> _cityIdToNameMap = {};
  Map<int, String> _countryIdToNameMap = {};
  Map<String, int> _countryNameToIdMap = {};

  @override
  void initState() {
    super.initState();
    _prepareDataMaps();
    _initMapMarkers(); // async, await gerekmez — fire and forget
    _groupActivities();
  }

  void _prepareDataMaps() {
    _cityIdToNameMap = cityNameToId.map((k, v) => MapEntry(v, _cap(k)));
    _countryNameToIdMap = countryNameToId.map((k, v) => MapEntry(_cap(k), v));
    _countryIdToNameMap = countryNameToId.map((k, v) => MapEntry(v, _cap(k)));
  }

  String _cap(String s) =>
      s.isEmpty ? s : "${s[0].toUpperCase()}${s.substring(1).toLowerCase()}";

  void _groupActivities() {
    final temp = <String, Map<String, List<ActivityModel>>>{};

    for (final a in widget.activities) {
      final country =
          _countryIdToNameMap[a.countryId ?? 0] ?? "Unknown Country";
      final city = _cityIdToNameMap[a.cityId ?? 0] ?? "Unknown City";

      temp.putIfAbsent(country, () => {});
      temp[country]!.putIfAbsent(city, () => []);
      temp[country]![city]!.add(a);
    }

    setState(() => _groupedActivities = temp);
  }

  Future<void> _initMapMarkers() async {
    if (widget.activities.isEmpty) return;

    await CustomMarkers.loadIcons();
    if (!mounted) return;

    // ✅ createMarkersFromActivities artık async — await gerekiyor
    final markers = await MarkerHelper.createMarkersFromActivities(
      widget.activities,
      setState,
      onMarkerTap: (_) => _panelController.open(),
    );

    if (!mounted) return;
    setState(() => _markers = markers);

    _fitBounds();
  }

  void _fitBounds() {
    if (_mapController == null || widget.activities.isEmpty) return;

    final valid = widget.activities
        .where((a) => a.latitude != null && a.longitude != null)
        .toList();

    if (valid.isEmpty) return;

    double? minLat, maxLat, minLng, maxLng;
    for (final a in valid) {
      final lat = a.latitude!;
      final lng = a.longitude!;
      if (minLat == null || lat < minLat) minLat = lat;
      if (maxLat == null || lat > maxLat) maxLat = lat;
      if (minLng == null || lng < minLng) minLng = lng;
      if (maxLng == null || lng > maxLng) maxLng = lng;
    }

    _mapController!.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(minLat!, minLng!),
          northeast: LatLng(maxLat!, maxLng!),
        ),
        50.0,
      ),
    );
  }

  String _formatDate(String d) {
    try {
      return DateFormat('dd MMM yyyy').format(DateTime.parse(d));
    } catch (_) {
      return d;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FAFB),
      body: SlidingUpPanel(
        controller: _panelController,
        minHeight: _collapsedHeight,
        maxHeight: MediaQuery.of(context).size.height * 0.8,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        parallaxEnabled: true,
        parallaxOffset: 0.25,
        body: GoogleMap(
          padding: EdgeInsets.only(
            bottom: _collapsedHeight + kBottomNavigationBarHeight + 65,
          ),
          initialCameraPosition: CameraPosition(
            target: cityNameToCoords['istanbul'] ?? const LatLng(39.1, 35.2),
            zoom: 5,
          ),
          markers: _markers,
          onMapCreated: (c) {
            _mapController = c;
            Future.delayed(const Duration(milliseconds: 200), _fitBounds);
          },
          zoomControlsEnabled: false,
          myLocationButtonEnabled: false,
          mapToolbarEnabled: false,
          compassEnabled: false,
          gestureRecognizers: {
            Factory<OneSequenceGestureRecognizer>(
              () => EagerGestureRecognizer(),
            ),
          },
        ),
        collapsed: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: _collapsedHeader(),
          ),
        ),
        panel: _panelContent(),
      ),
    );
  }

  Widget _collapsedHeader() {
    return SizedBox(
      height: _collapsedHeight,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 32,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade400,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            "Places I have been",
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _panelContent() {
    return Padding(
      padding: const EdgeInsets.only(top: _collapsedHeight),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: _groupedActivities.entries.map((country) {
          final countryId = _countryNameToIdMap[country.key];

          return ExpansionTile(
            initiallyExpanded: true,
            leading: countryId != null
                ? Image.asset(
                    'assets/country_flags/$countryId.png',
                    width: 32,
                  )
                : const Icon(Icons.flag),
            title: Text(
              country.key,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            children: country.value.entries.map((city) {
              return ExpansionTile(
                title: Text(city.key),
                children: city.value.map((a) {
                  return ListTile(
                    leading: const Icon(Icons.place_outlined),
                    title: Text(a.placeName),
                    subtitle: Text(_formatDate(a.createdAt)),
                    onTap: () {
                      _panelController.close();
                      _mapController?.animateCamera(
                        CameraUpdate.newLatLngZoom(
                          LatLng(a.latitude!, a.longitude!),
                          16,
                        ),
                      );
                    },
                  );
                }).toList(),
              );
            }).toList(),
          );
        }).toList(),
      ),
    );
  }
}
