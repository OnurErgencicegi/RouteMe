import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'custom_markers.dart';

typedef OnMarkerTap = void Function(Map<String, dynamic> location);
typedef SetStateCallback = void Function(void Function());

class MarkerHelper {
  // Bu fonksiyon StatefulWidget içinden setState yapman için bir callback alır.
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
            '_${loc['id']}_${loc['name']}_${loc['latitude']}_${loc['longitude']}'),
        position: LatLng(loc['latitude'], loc['longitude']),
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
}
