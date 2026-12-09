// 📁 lib/map+directions/map/custom_markers.dart
//
// DEĞİŞİKLİK: google_maps_flutter tamamen kaldırıldı.
//   BitmapDescriptor cache yok — sadece ui.Image cache tutuluyor.
//   MicroMarkerPainter getRawImage() ile ui.Image alır, Uint8List üretir.

import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum CoordStatus { visited, unvisited, wishlist }

class CustomMarkers {
  static final Map<int, ui.Image> _rawImages = {};
  static bool _isLoaded = false;

  /// 1–71 arası icon asset'lerini yükler.
  /// 71 = user_coord (ShareActivity ile yaratılan konum)
  static Future<void> loadIcons() async {
    if (_isLoaded) return;
    debugPrint('🔄 CustomMarkers: yükleniyor...');
    for (int i = 1; i <= 71; i++) {
      try {
        _rawImages[i] = await _loadRawImage('assets/iconimages/icon$i.png');
      } catch (_) {
        // Eksik asset → MicroMarkerPainter defaultIcon.png fallback kullanır
      }
    }
    _isLoaded = true;
    debugPrint('✅ CustomMarkers: ${_rawImages.length} ikon hazır.');
  }

  static Future<ui.Image> _loadRawImage(String path) async {
    final data = await rootBundle.load(path);
    // Kaynak ikonlar 110 px. Eskiden 64 px'e küçültülüyordu; yoğun ekranlarda
    // (3x) pin ~150 fiziksel piksel çizildiği için ikon 2,4 kat büyütülüp
    // bulanıklaşıyordu. Artık özgün çözünürlükte tutuluyor.
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
    );
    return (await codec.getNextFrame()).image;
  }

  /// MicroMarkerPainter'ın canvas içine çizmesi için ham ui.Image döndürür.
  static ui.Image? getRawImage(int typeId) => _rawImages[typeId];

  static void clearAllCache() {
    _rawImages.clear();
    _isLoaded = false;
  }
}
