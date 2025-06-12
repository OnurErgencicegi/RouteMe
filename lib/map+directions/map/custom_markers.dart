import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class CustomMarkers {
  static final Map<int, BitmapDescriptor> _icons = {};
  static BitmapDescriptor? _defaultIcon;
  static bool _isLoaded = false;

  static Future<void> loadIcons() async {
    if (_isLoaded) return;

    // Yükle ikonları 1'den 40'a kadar
    for (int i = 1; i <= 40; i++) {
      try {
        debugPrint("Loading icon$i.png...");
        _icons[i] = await BitmapDescriptor.fromAssetImage(
          const ImageConfiguration(size: Size(4, 4)),
          'assets/iconimages/icon$i.png',
        );
        debugPrint("Loaded icon$i.png successfully");
      } catch (e) {
        debugPrint("Failed to load icon$i.png: $e");
      }
    }

    _defaultIcon = BitmapDescriptor.defaultMarker;
    _isLoaded = true;
  }

  static BitmapDescriptor getIconByTypeId(int typeId) {
    if (!_isLoaded) {
      debugPrint("⚠️ Icons not loaded yet, returning default marker.");
      return BitmapDescriptor.defaultMarker;
    }

    return _icons[typeId] ?? _defaultIcon!;
  }
}
