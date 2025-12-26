import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:routeappyeni/map+directions/map/custom_markers.dart';
import 'package:routeappyeni/map+directions/map/marker_helper.dart';

import 'package:routeappyeni/profile/activities/activites_model.dart';

class ActivitiesTab extends StatefulWidget {
  /// 🔥 ARTIK HAM MAP DEĞİL, MODEL ALIYOR
  final List<ActivityModel> activities;
  // Check if activities list is non-empty at construction for debugging
  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    debugPrint("🔍 ActivitiesTab initialized! ");
    debugPrint("📦 Activities count: ${activities.length}");
    if (activities.isEmpty) {
      debugPrint("⚠️ No activities provided to ActivitiesTab!");
    } else {
      debugPrint("✅ First activity: ${activities.first.name}");
    }
  }

  const ActivitiesTab({
    super.key,
    required this.activities,
  });

  @override
  State<ActivitiesTab> createState() => _ActivitiesTabState();
}

class _ActivitiesTabState extends State<ActivitiesTab> {
  Set<Marker> _markers = {};

  @override
  void initState() {
    super.initState();
    _initMapMarkers();
  }

  @override
  void didUpdateWidget(covariant ActivitiesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    // If activities list changes (e.g., after async fetch), rebuild markers.
    if (widget.activities != oldWidget.activities) {
      _initMapMarkers();
    }
  }

  Future<void> _initMapMarkers() async {
    // Debug: verify activities and coordinate data coming from backend/model
    if (widget.activities.isEmpty) {
      debugPrint("⚠️ ActivitiesTab: no activities from get_user_profile.");
    } else {
      final a = widget.activities.first;
      debugPrint(
          "✅ ActivitiesTab sample -> id:${a.activityId}, name:${a.name}, lat:${a.latitude}, lng:${a.longitude}, type:${a.typeId}");
    }

    await CustomMarkers.loadIcons();

    if (!mounted) return;

    setState(() {
      _markers = MarkerHelper.createMarkersFromActivities(
        widget.activities,
        setState, // 🔥 EKSİK OLAN BUYDU
        onMarkerTap: (activity) {
          debugPrint("🟡 Tıklanan yer: ${activity.name}");
        },
      );
    });
  }

  void _onMapCreated(GoogleMapController controller) {}

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          GoogleMap(
            mapType: MapType.normal,
            initialCameraPosition: const CameraPosition(
              target: LatLng(39.1, 35.2),
              zoom: 5.2,
            ),
            markers: _markers,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            compassEnabled: false,
            onMapCreated: _onMapCreated,
          ),

          // --- Alt Bilgi ---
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
                      "${_markers.length} Konum İşaretlendi",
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
