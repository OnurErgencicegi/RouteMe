import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart'; // model dosyan buraya import

LatLng getCoordsFromGlobalCityId(int? cityId) {
  if (cityId == null) return LatLng(41.0082, 28.9784); // default İstanbul
  // cityNameToId modelindeki ters map'i oluştur (runtime)
  final cityIdToName = {
    for (var entry in cityNameToId.entries) entry.value: entry.key,
  };

  final cityName = cityIdToName[cityId];
  if (cityName == null) return LatLng(41.0082, 28.9784);
  return cityNameToCoords[cityName] ?? LatLng(41.0082, 28.9784);
}
