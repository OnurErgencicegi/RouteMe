// 📁 lib/map+directions/map/routeme_tile_layer.dart
//
// Tüm harita ekranlarının (harita, rota oluştur, profil aktiviteleri) ortak
// TomTom zemin katmanı.
//   • 512 px karo + zoomOffset -1: aynı görüntü, 256 px karoya göre ~4 kat daha
//     az istek → zemin daha hızlı dolar.
//   • flutter_map 8 karoları cihazda önbelleğe alır (BuiltInMapCachingProvider).
//   • Anahtar yoksa ya da TomTom reddederse (401/403) gri ekranda sessizce
//     beklemek yerine bir kez uyarı gösterilir.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_map/flutter_map.dart';

/// Karo gelene kadar görünen zemin rengi (TomTom "basic" kara rengine yakın);
/// flutter_map'in varsayılan gri zemininden daha az rahatsız edici.
const Color kMapBackgroundColor = Color(0xFFEFEDE8);

class RouteMeTileLayer extends StatelessWidget {
  const RouteMeTileLayer({super.key});

  static bool _warned = false;

  static String get _apiKey => dotenv.env['TOMTOM_API_KEY'] ?? '';

  static void _warnOnce(BuildContext context, String debugReason) {
    debugPrint('🗺️ Harita zemini yüklenemiyor: $debugReason');
    if (_warned) return;
    _warned = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(kDebugMode
              ? 'Harita zemini yüklenemiyor: $debugReason'
              : 'Harita şu an yüklenemiyor. Lütfen daha sonra tekrar deneyin.'),
          duration: const Duration(seconds: 5),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final String key = _apiKey;
    if (key.isEmpty) {
      _warnOnce(context, '.env içinde TOMTOM_API_KEY yok.');
    }
    return TileLayer(
      urlTemplate: 'https://api.tomtom.com/map/1/tile/basic/main/{z}/{x}/{y}.png'
          '?key={apiKey}&tileSize=512',
      additionalOptions: {'apiKey': key},
      tileDimension: 512,
      zoomOffset: -1,
      userAgentPackageName: 'com.routeme.app',
      errorTileCallback: (tile, error, stackTrace) {
        if (error is NetworkImageLoadException &&
            (error.statusCode == 401 || error.statusCode == 403)) {
          _warnOnce(context,
              'TomTom anahtarı geçersiz ya da yetkisiz (HTTP ${error.statusCode}).');
        }
      },
    );
  }
}
