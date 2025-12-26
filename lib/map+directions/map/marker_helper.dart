import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'custom_markers.dart';

// 🔽 SADECE BURASI YENİ
import 'package:routeappyeni/profile/activities/activites_model.dart';

typedef OnMarkerTap = void Function(Map<String, dynamic> location);
typedef SetStateCallback = void Function(void Function());

class MarkerHelper {
  /// 🔥 MAP.DART VE ESKİ KULLANIM
  /// ❗ HİÇ DOKUNULMADI
  static Set<Marker> createMarkers(
    List<Map<String, dynamic>> locations,
    List<Map<String, dynamic>> cachedLocations,
    OnMarkerTap onMarkerTap,
    SetStateCallback setState,
  ) {
    List<Map<String, dynamic>> usedLocations;

    if (locations.isNotEmpty) {
      usedLocations = List<Map<String, dynamic>>.from(locations);
    } else if (cachedLocations.isEmpty) {
      debugPrint(
          "⚠️ Hem locations hem cachedLocations boş, marker oluşturulamadı");
      return {};
    } else {
      debugPrint(
          "ℹ️ Yeni location gelmedi, mevcut cachedLocations kullanılacak");
      usedLocations = cachedLocations;
    }

    return usedLocations.map((loc) {
      final dynamic rawTypeId = loc['type_id'];
      final int typeId = (rawTypeId is int) ? rawTypeId : 1;

      return Marker(
        markerId: MarkerId(
          '_${loc['id']}_${loc['name']}_${loc['latitude']}_${loc['longitude']}',
        ),
        position: LatLng(
          loc['latitude'],
          loc['longitude'],
        ),
        icon: CustomMarkers.getIconByTypeId(typeId),
        anchor: const Offset(0.5, 1.0),
        onTap: () {
          debugPrint("🟡 Marker tapped: id=${loc['id']}, name=${loc['name']}");
          setState(() {
            onMarkerTap(loc);
          });
        },
        infoWindow: InfoWindow.noText,
      );
    }).toSet();
  }

  // ============================================================
  // 🔥 YENİ: ACTIVITY MODEL ADAPTER (MAP.DART BOZULMAZ)
  // ============================================================

  static Set<Marker> createMarkersFromActivities(
    List<ActivityModel> activities,
    SetStateCallback setState, {
    required void Function(ActivityModel activity) onMarkerTap,
  }) {
    // Backend may omit coordinates; filter them out to avoid runtime crashes.
    final filtered = activities
        .where((a) => a.latitude != null && a.longitude != null)
        .toList();

    // ActivityModel → Map adapter
    final List<Map<String, dynamic>> mappedLocations = filtered.map((a) {
      return {
        'id': a.activityId,
        'name': a.name,
        'latitude': a.latitude,
        'longitude': a.longitude,
        'type_id': a.typeId,
        'raw_model': a, // 👈 geri dönüş için
      };
    }).toList();

    return createMarkers(
      mappedLocations,
      const [],
      (loc) {
        final ActivityModel activity = loc['raw_model'] as ActivityModel;
        onMarkerTap(activity);
      },
      setState,
    );
  }
}
