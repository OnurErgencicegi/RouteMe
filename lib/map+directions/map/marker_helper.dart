// 📁 lib/map+directions/map/marker_helper.dart

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'custom_markers.dart'; // CoordStatus buradan geliyor
import 'package:routeappyeni/social/funciton/activity_model.dart';

typedef OnMarkerTap     = void Function(Map<String, dynamic> location);
typedef SetStateCallback = void Function(void Function());

class MarkerHelper {
  /// Async — her marker için canvas'ta renkli ikon üretir.
  ///
  /// [visitedIds]: backend'den gelen ziyaret edilmiş coord id seti.
  /// Bu set'te olan coord'lar visited rengiyle, olmayanlar unvisited rengiyle çizilir.
  static Future<Set<Marker>> createMarkers(
    List<Map<String, dynamic>> locations,
    List<Map<String, dynamic>> cachedLocations,
    OnMarkerTap onMarkerTap,
    SetStateCallback setStateCallback,
    Set<int> visitedIds, {
    bool consumeTapEvents = false,
  }) async {
    final List<Map<String, dynamic>> usedLocations = locations.isNotEmpty
        ? List<Map<String, dynamic>>.from(locations)
        : cachedLocations;

    if (usedLocations.isEmpty) {
      debugPrint('⚠️ createMarkers: liste boş');
      return {};
    }

    final markers = <Marker>{};

    for (final loc in usedLocations) {
      final int typeId  = (loc['type_id'] is int) ? loc['type_id'] as int : 1;
      final int coordId = (loc['id']      is int) ? loc['id']      as int : 0;

      final CoordStatus status = visitedIds.contains(coordId)
          ? CoordStatus.visited
          : CoordStatus.unvisited;

      final BitmapDescriptor icon = await CustomMarkers.getIcon(typeId, status);

      markers.add(Marker(
        markerId: MarkerId(
          '_${loc['id']}_${loc['name']}_${loc['latitude']}_${loc['longitude']}',
        ),
        position: LatLng(
          (loc['latitude']  as num).toDouble(),
          (loc['longitude'] as num).toDouble(),
        ),
        icon:             icon,
        anchor:           const Offset(0.5, 0.5), // daire → merkez
        consumeTapEvents: consumeTapEvents,
        onTap: () {
          debugPrint('🟡 Marker: ${loc['name']} | $status');
          setStateCallback(() => onMarkerTap(loc));
        },
        infoWindow: InfoWindow.noText,
      ));
    }

    return markers;
  }

  // ─────────────────────────────────────────────
  // Activity marker'ları (sosyal feed) — status yok
  // ─────────────────────────────────────────────

  static Future<Set<Marker>> createMarkersFromActivities(
    List<ActivityModel> activities,
    SetStateCallback setStateCallback, {
    required void Function(ActivityModel activity) onMarkerTap,
  }) async {
    final filtered = activities
        .where((a) => a.latitude != null && a.longitude != null)
        .toList();

    final List<Map<String, dynamic>> mapped = filtered.map((a) => {
          'id':        a.id,
          'name':      a.placeName,
          'latitude':  a.latitude,
          'longitude': a.longitude,
          'type_id':   a.typeId,
          'raw_model': a,
        }).toList();

    return createMarkers(
      mapped,
      const [],
      (loc) => onMarkerTap(loc['raw_model'] as ActivityModel),
      setStateCallback,
      const {}, // activity marker'larında visited kontrolü yok
    );
  }
}