// 📁 lib/map+directions/map/custom_markers.dart
// CoordStatus enum burada tanımlı — ayrı coord_status.dart'a gerek yok.

import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

// ─────────────────────────────────────────────
// Şimdilik sadece iki durum
// ─────────────────────────────────────────────

enum CoordStatus { visited, unvisited }

class CustomMarkers {
  // Ham ui.Image'lar — Canvas çiziminde kullanılır
  static final Map<int, ui.Image> _rawImages = {};

  // BitmapDescriptor cache: "${typeId}_${status.name}" → descriptor
  static final Map<String, BitmapDescriptor> _cache = {};

  static bool _isLoaded = false;

  // ─────────────────────────────────────────────
  // Renk şeması
  // ─────────────────────────────────────────────

  static const Color _visitedColor = Color(0xFF2C7A7B); // Koyu teal
  static const Color _unvisitedColor = Color(0xFF53D1B3); // Açık teal

  static Color _colorForStatus(CoordStatus status) =>
      status == CoordStatus.visited ? _visitedColor : _unvisitedColor;

  // ─────────────────────────────────────────────
  // PNG → ui.Image
  //
  // targetWidth 110px: canvas 180px içinde net durur,
  // 3x ekranda da bulanıklaşmaz.
  // ─────────────────────────────────────────────

  static Future<ui.Image> _loadRawImage(String path) async {
    final ByteData data = await rootBundle.load(path);
    final ui.Codec codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetWidth: 36,
    );
    final ui.FrameInfo fi = await codec.getNextFrame();
    return fi.image;
  }

  // ─────────────────────────────────────────────
  // Canvas: renkli daire + ikon
  //
  // Canvas 180px fiziksel piksel:
  //   → 2x ekranda ~90px logical
  //   → 3x ekranda ~60px logical
  // İkon daire içinde 90px olarak çizilir.
  // ─────────────────────────────────────────────

  static Future<BitmapDescriptor> _buildDescriptor(
    int typeId,
    CoordStatus status,
  ) async {
    final String key = '${typeId}_${status.name}';
    if (_cache.containsKey(key)) return _cache[key]!;

    final ui.Image? icon = _rawImages[typeId];
    if (icon == null) return BitmapDescriptor.defaultMarker;

    const double canvasSize = 60.0;
    const double circleR = 27.0;
    const double iconSize = 30.0;
    const double iconOffset = (canvasSize - iconSize) / 2;
    const Offset center = Offset(canvasSize / 2, canvasSize / 2);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // 1. Gölge
    canvas.drawCircle(
      center + const Offset(0, 2),
      circleR,
      Paint()
        ..color = Colors.black.withOpacity(0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );

    // 2. Beyaz border (3px)
    canvas.drawCircle(center, circleR, Paint()..color = Colors.white);

    // 3. Renkli daire
    canvas.drawCircle(
      center,
      circleR - 3,
      Paint()..color = _colorForStatus(status),
    );

    // 4. İkon
    canvas.drawImageRect(
      icon,
      Rect.fromLTWH(0, 0, icon.width.toDouble(), icon.height.toDouble()),
      Rect.fromLTWH(iconOffset, iconOffset, iconSize, iconSize),
      Paint(),
    );

    final ui.Picture picture = recorder.endRecording();
    final ui.Image img = await picture.toImage(
      canvasSize.toInt(),
      canvasSize.toInt(),
    );
    final ByteData? byteData =
        await img.toByteData(format: ui.ImageByteFormat.png);

    if (byteData == null) return BitmapDescriptor.defaultMarker;

    final descriptor =
        BitmapDescriptor.fromBytes(byteData.buffer.asUint8List());
    _cache[key] = descriptor;
    return descriptor;
  }

  // ─────────────────────────────────────────────
  // Public: uygulama açılışında bir kez çağrılır
  // ─────────────────────────────────────────────

  static Future<void> loadIcons() async {
    if (_isLoaded) return;
    debugPrint('🔄 CustomMarkers: yükleniyor (canvas:60px / raw:36px)...');

    for (int i = 1; i <= 70; i++) {
      try {
        _rawImages[i] = await _loadRawImage('assets/iconimages/icon$i.png');
      } catch (e) {
        debugPrint('⚠️ icon$i yüklenemedi: $e');
      }
    }

    _isLoaded = true;
    debugPrint('✅ CustomMarkers: ${_rawImages.length} ikon hazır.');
  }

  // ─────────────────────────────────────────────
  // Public: typeId + status → BitmapDescriptor
  // MarkerHelper içinde await ile çağrılır.
  // ─────────────────────────────────────────────

  static Future<BitmapDescriptor> getIcon(
      int typeId, CoordStatus status) async {
    if (!_isLoaded) return BitmapDescriptor.defaultMarker;
    return _buildDescriptor(typeId, status);
  }

  // ─────────────────────────────────────────────
  // Cache yönetimi
  // Kullanıcı bir yeri ziyaret ettiğinde sadece o marker'ı yenile:
  // CustomMarkers.invalidate(typeId, CoordStatus.unvisited)
  // ─────────────────────────────────────────────

  static void invalidate(int typeId, CoordStatus status) {
    _cache.remove('${typeId}_${status.name}');
  }

  static void clearAllCache() => _cache.clear();
}
