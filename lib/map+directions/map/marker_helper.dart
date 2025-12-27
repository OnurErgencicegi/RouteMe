// 📁 lib/map+directions/map/marker_helper.dart

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'custom_markers.dart';

// ❌ ESKİ IMPORT GİTTİ:
// import 'package:routeappyeni/profile/activities/activites_model.dart';

// ✅ YENİ IMPORT (Global Model):
import 'package:routeappyeni/social/funciton/activity_model.dart';

typedef OnMarkerTap = void Function(Map<String, dynamic> location);
typedef SetStateCallback = void Function(void Function());

class MarkerHelper {
  static Set<Marker> createMarkers(
    List<Map<String, dynamic>> locations,
    List<Map<String, dynamic>> cachedLocations,
    OnMarkerTap onMarkerTap,
    SetStateCallback setState, {
    // 🔥 Varsayılan false, rota ekranında true yapacağız
    bool consumeTapEvents = false,
  }) {
    List<Map<String, dynamic>> usedLocations;

    if (locations.isNotEmpty) {
      usedLocations = List<Map<String, dynamic>>.from(locations);
    } else if (cachedLocations.isEmpty) {
      debugPrint("⚠️ Marker oluşturulamadı: Liste boş");
      return {};
    } else {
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

        // 🔥 KRİTİK AYAR: Tıklamayı haritaya geçirme
        consumeTapEvents: consumeTapEvents,

        onTap: () {
          debugPrint("🟡 Marker Helper Tapped: ${loc['name']}");
          // setState çağrıldığında içindeki fonksiyonu çalıştırır
          setState(() {
            onMarkerTap(loc);
          });
        },
        infoWindow: InfoWindow.noText,
      );
    }).toSet();
  }

  // 🔥 GÜNCELLENDİ: Global ActivityModel Adapter
  static Set<Marker> createMarkersFromActivities(
    List<ActivityModel> activities,
    SetStateCallback setState, {
    required void Function(ActivityModel activity) onMarkerTap,
  }) {
    final filtered = activities
        .where((a) => a.latitude != null && a.longitude != null)
        .toList();

    final List<Map<String, dynamic>> mappedLocations = filtered.map((a) {
      return {
        // ⚠️ GÜNCELLEME: activityId -> id
        'id': a.id,
        // ⚠️ GÜNCELLEME: name -> placeName
        'name': a.placeName,
        'latitude': a.latitude,
        'longitude': a.longitude,
        'type_id': a.typeId,
        'raw_model': a,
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
      consumeTapEvents: false, // Normal haritada false kalabilir
    );
  }
}
