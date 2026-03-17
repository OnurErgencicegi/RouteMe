// ❌ import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:latlong2/latlong.dart' hide Path; // ✅
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';

LatLng getCoordsFromGlobalCityId(int? cityId) {
  if (cityId == null) return const LatLng(41.0082, 28.9784);

  final cityIdToName = {
    for (var entry in cityNameToId.entries) entry.value: entry.key,
  };

  final cityName = cityIdToName[cityId];
  if (cityName == null) return const LatLng(41.0082, 28.9784);
  return cityNameToCoords[cityName] ?? const LatLng(41.0082, 28.9784);
}
