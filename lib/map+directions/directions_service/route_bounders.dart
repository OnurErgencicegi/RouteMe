import 'package:google_maps_flutter/google_maps_flutter.dart';
// route_bounders.dart helps to calculate the bounds of the route so it fits the route in your screen
class RouteBounders {
  // ------------------ (ROUTE LIMIT CALCULATION FUNCTION) ------------------
  // This function calculates the map boundaries for route coordinates.
  static LatLngBounds getRouteBounds(List<LatLng> routeCoordinates) {
    double minLat = routeCoordinates[0].latitude;
    double maxLat = routeCoordinates[0].latitude;
    double minLng = routeCoordinates[0].longitude;
    double maxLng = routeCoordinates[0].longitude;

    for (var point in routeCoordinates) {
      if (point.latitude < minLat) minLat = point.latitude;
      if (point.latitude > maxLat) maxLat = point.latitude;
      if (point.longitude < minLng) minLng = point.longitude;
      if (point.longitude > maxLng) maxLng = point.longitude;
    }

    double paddingFactor = 0.04; // Determines how far up the map will scroll
    minLat -= paddingFactor;

    return LatLngBounds(
      southwest: LatLng(minLat, minLng), // lower left corner
      northeast: LatLng(maxLat, maxLng), // upper right corner
    );
  }
}
