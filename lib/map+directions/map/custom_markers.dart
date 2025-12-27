import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class CustomMarkers {
  static final Map<int, BitmapDescriptor> _icons = {};
  static BitmapDescriptor? _defaultIcon;
  static bool _isLoaded = false;

  /// 🔥 RESİM BOYUTLANDIRMA FONKSİYONU
  static Future<BitmapDescriptor> _getResizedMarker(
      String path, int width) async {
    try {
      ByteData data = await rootBundle.load(path);
      // targetWidth: Genişliği zorla bu değere indirir
      ui.Codec codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        targetWidth: width,
      );
      ui.FrameInfo fi = await codec.getNextFrame();
      final byteData =
          await fi.image.toByteData(format: ui.ImageByteFormat.png);

      if (byteData == null) throw Exception("Resim dönüştürülemedi");

      return BitmapDescriptor.fromBytes(byteData.buffer.asUint8List());
    } catch (e) {
      debugPrint("❌ HATA ($path): $e");
      return BitmapDescriptor.defaultMarker;
    }
  }

  static Future<void> loadIcons() async {
    // Eğer daha önce yüklendiyse tekrar yükleme (Performans için)
    // AMA GELİŞTİRME AŞAMASINDA BUNU GEÇİCİ OLARAK KAPATABİLİRSİN:
    if (_isLoaded) return;

    // 🔥 BURASI ÇOK ÖNEMLİ:
    // 150 = Büyük
    // 100 = Orta
    // 75  = Küçük (İstediğin boyut muhtemelen bu)
    const int targetWidth = 75;

    debugPrint(
        "🔄 İkonlar yeniden boyutlandırılarak yükleniyor... (Hedef: $targetWidth px)");

    for (int i = 1; i <= 40; i++) {
      // Dosya yolunun doğru olduğundan emin ol
      String path = 'assets/iconimages/icon$i.png';
      _icons[i] = await _getResizedMarker(path, targetWidth);
    }

    _defaultIcon = BitmapDescriptor.defaultMarker;
    _isLoaded = true;
    debugPrint("✅ Tüm ikonlar başarıyla yüklendi!");
  }

  static BitmapDescriptor getIconByTypeId(int typeId) {
    if (!_isLoaded) {
      // Eğer yüklenmediyse default döndür ama log bas
      debugPrint("⚠️ İkonlar henüz hazır değil, varsayılan dönülüyor.");
      return BitmapDescriptor.defaultMarker;
    }
    return _icons[typeId] ?? _defaultIcon!;
  }
}
