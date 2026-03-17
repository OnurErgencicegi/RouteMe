// 📁 lib/map+directions/directions_service/route_bounders.dart
//
// google_maps_flutter → latlong2 + flutter_map
//   LatLng       → latlong2.LatLng
//   LatLngBounds → flutter_map.LatLngBounds

import 'package:flutter_map/flutter_map.dart' show LatLngBounds;
import 'package:latlong2/latlong.dart';

class RouteBounders {
  static LatLngBounds getRouteBounds(List<LatLng> routeCoordinates) {
    double minLat = routeCoordinates[0].latitude;
    double maxLat = routeCoordinates[0].latitude;
    double minLng = routeCoordinates[0].longitude;
    double maxLng = routeCoordinates[0].longitude;

    for (final point in routeCoordinates) {
      if (point.latitude < minLat) minLat = point.latitude;
      if (point.latitude > maxLat) maxLat = point.latitude;
      if (point.longitude < minLng) minLng = point.longitude;
      if (point.longitude > maxLng) maxLng = point.longitude;
    }

    const double paddingFactor = 0.04;
    minLat -= paddingFactor;

    return LatLngBounds(
      LatLng(minLat, minLng), // southwest — sol alt
      LatLng(maxLat, maxLng), // northeast — sağ üst
    );
  }
}
