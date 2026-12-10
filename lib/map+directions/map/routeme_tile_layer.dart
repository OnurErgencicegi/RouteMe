// 📁 lib/map+directions/map/routeme_tile_layer.dart
//
// Tüm harita ekranlarının (harita, rota oluştur, profil aktiviteleri) ortak
// zemin katmanı.
//   • Sıra: CARTO → MapTiler → TomTom. Anahtarı .env'de olan ilk sağlayıcı
//     kullanılır; sağlayıcı reddederse (anahtar geçersiz, kota doldu) o
//     oturumda sıradakine geçilir. TomTom her zaman son yedektir.
//   • CARTO ve MapTiler sade zemin verir: işletme adı ve yol levhası yok.
//   • 512 px karo + zoomOffset -1: 256 px karoya göre ~4 kat daha az istek.
//   • Karolar cihazda saklanır ve 30 gün taze sayılır: uygulama kapatılıp
//     açılsa da daha önce görülen bölge için yeniden istek gitmez.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;

/// Karo gelene kadar görünen zemin rengi; flutter_map'in varsayılan gri
/// zemininden daha az rahatsız edici.
const Color kMapBackgroundColor = Color(0xFFF3F3F1);

/// Gerçekten ağa giden karo isteklerini sayar (önbellekten gelenler buraya
/// hiç uğramaz). Hata ayıklama derlemesinde her isteği günlüğe yazar.
class _CountingClient extends http.BaseClient {
  final http.Client _inner = http.Client();
  static int sent = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    sent++;
    if (kDebugMode) {
      debugPrint('🧾 karo isteği #$sent → ${request.url.host}');
    }
    return _inner.send(request);
  }
}

class RouteMeTileLayer extends StatelessWidget {
  const RouteMeTileLayer({
    super.key,
    this.attributionAlignment = Alignment.topLeft,
    this.attributionMargin = const EdgeInsets.only(left: 6, top: 6),
  });

  /// Kaynak yazısının haritadaki yeri (üstü başka bir şeyle kaplıysa değişir).
  final Alignment attributionAlignment;
  final EdgeInsets attributionMargin;

  /// MapTiler stili. Kendi stilimiz hazır olunca kimliği buraya yazılır.
  static const String _mapTilerStyle =
      String.fromEnvironment('MAP_STYLE', defaultValue: 'dataviz');

  static bool _warned = false;

  /// CARTO zemini: 'voyager_nolabels' (yazısız) ya da 'voyager' (sokak adlı).
  static const String _cartoStyle =
      String.fromEnvironment('CARTO_STYLE', defaultValue: 'voyager_nolabels');

  /// Bu oturumda reddeden sağlayıcılar ('carto', 'maptiler').
  static final ValueNotifier<Set<String>> _down =
      ValueNotifier<Set<String>>(<String>{});

  static String get _cartoKey => dotenv.env['CARTO_API_KEY'] ?? '';

  static void _markDown(String name, int status) {
    if (_down.value.contains(name)) return;
    debugPrint('🗺️ $name reddetti (HTTP $status) → sıradaki zemine geçiliyor');
    _down.value = <String>{..._down.value, name};
  }

  static String get _tomTomKey => dotenv.env['TOMTOM_API_KEY'] ?? '';
  static String get _mapTilerKey => dotenv.env['MAPTILER_API_KEY'] ?? '';

  // Tek istemci ve tek önbellek: tüm harita ekranları paylaşır.
  static final NetworkTileProvider _provider = NetworkTileProvider(
    httpClient: _CountingClient(),
    cachingProvider: BuiltInMapCachingProvider.getOrCreateInstance(
      overrideFreshAge: const Duration(days: 30),
      // Saklanan karolar en fazla 150 MB yer tutar (varsayılan 1 GB'tı).
      maxCacheSize: 150 * 1000 * 1000,
      // Anahtar karonun içeriğini değiştirmez: önbellek kimliğine girmesin.
      tileKeyGenerator: (String url) =>
          BuiltInMapCachingProvider.uuidTileKeyGenerator(
              url.replaceAll(RegExp(r'[?&]key=[^&]*'), '')),
    ),
  );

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
    return ValueListenableBuilder<Set<String>>(
      valueListenable: _down,
      builder: (BuildContext context, Set<String> down, _) {
        final String source;
        if (_cartoKey.isNotEmpty && !down.contains('carto')) {
          source = 'carto';
        } else if (_mapTilerKey.isNotEmpty && !down.contains('maptiler')) {
          source = 'maptiler';
        } else {
          source = 'tomtom';
        }
        return Stack(
          children: [
            switch (source) {
              'carto' => _carto(context),
              'maptiler' => _mapTiler(context),
              _ => _tomTom(context),
            },
            _Attribution(
              source: source,
              alignment: attributionAlignment,
              margin: attributionMargin,
            ),
          ],
        );
      },
    );
  }

  Widget _carto(BuildContext context) {
    return TileLayer(
      key: const ValueKey<String>('carto'),
      urlTemplate: 'https://basemaps.cartocdn.com/rastertiles/$_cartoStyle'
          '/{z}/{x}/{y}{r}.png?key={apiKey}',
      additionalOptions: {'apiKey': _cartoKey},
      retinaMode: RetinaMode.isHighDensity(context),
      maxNativeZoom: 20,
      userAgentPackageName: 'com.routeme.app',
      tileProvider: _provider,
      errorTileCallback: (tile, error, stackTrace) {
        if (error is NetworkImageLoadException &&
            const {401, 402, 403, 429}.contains(error.statusCode)) {
          _markDown('carto', error.statusCode);
        }
      },
    );
  }

  Widget _mapTiler(BuildContext context) {
    return TileLayer(
      key: const ValueKey<String>('maptiler'),
      urlTemplate: 'https://api.maptiler.com/maps/$_mapTilerStyle'
          '/{z}/{x}/{y}{r}.png?key={apiKey}',
      additionalOptions: {'apiKey': _mapTilerKey},
      tileDimension: 512,
      zoomOffset: -1,
      retinaMode: RetinaMode.isHighDensity(context),
      userAgentPackageName: 'com.routeme.app',
      tileProvider: _provider,
      errorTileCallback: (tile, error, stackTrace) {
        // Anahtar geçersiz (401/403) ya da kota doldu (402/429): TomTom'a geç.
        if (error is NetworkImageLoadException &&
            const {401, 402, 403, 429}.contains(error.statusCode)) {
          _markDown('maptiler', error.statusCode);
        }
      },
    );
  }

  Widget _tomTom(BuildContext context) {
    final String key = _tomTomKey;
    if (key.isEmpty) {
      _warnOnce(context, '.env içinde TOMTOM_API_KEY yok.');
    }
    return TileLayer(
      key: const ValueKey<String>('tomtom'),
      urlTemplate:
          'https://api.tomtom.com/map/1/tile/basic/main/{z}/{x}/{y}.png'
          '?key={apiKey}&tileSize=512',
      additionalOptions: {'apiKey': key},
      tileDimension: 512,
      zoomOffset: -1,
      userAgentPackageName: 'com.routeme.app',
      tileProvider: _provider,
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

/// Harita verisinin kaynağı (sağlayıcı koşulu gereği her zaman görünür).
class _Attribution extends StatelessWidget {
  final String source;
  final Alignment alignment;
  final EdgeInsets margin;
  const _Attribution({
    required this.source,
    required this.alignment,
    required this.margin,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: IgnorePointer(
        child: Container(
          margin: margin,
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.75),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            switch (source) {
              'carto' => '© OpenStreetMap contributors\n© CARTO',
              'maptiler' => '© MapTiler\n© OpenStreetMap contributors',
              _ => '© TomTom',
            },
            textAlign: alignment.x > 0 ? TextAlign.right : TextAlign.left,
            style: const TextStyle(
              fontSize: 9,
              height: 1.2,
              color: Color(0xFF5F6770),
              decoration: TextDecoration.none,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
