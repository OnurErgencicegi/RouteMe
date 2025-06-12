import 'package:google_maps_flutter/google_maps_flutter.dart';

Map<String, int> cityNameToId = {
  'istanbul': 1,
  'bruxelles': 9,
  'amsterdam': 10,
};
final Map<String, LatLng> cityNameToCoords = {
  'istanbul': LatLng(41.0082, 28.9784),
  'bruxelles': LatLng(50.8503, 4.3517),
  'amsterdam': LatLng(52.3676, 4.9041),
};
