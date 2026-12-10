// 📁 lib/must_see_page.dart
//
// Bir şehrin görülmesi gereken yerleri, ilçelere ayrılmış tam sayfa liste.
// Ana sayfadaki "Görülmesi gerekenler" başlığından açılır. Her ilçenin
// altında o ilçeye özel rota oluşturma tuşu vardır.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:routeappyeni/create_route/send_request_to_api.dart';
import 'package:routeappyeni/map+directions/map/map.dart';
import 'package:routeappyeni/theme/app_theme.dart';

class MustSeePage extends StatefulWidget {
  final int cityId;
  final String cityName;

  /// İlçe adı → o ilçedeki yerler (gösterilecek sırayla).
  final Map<String, List<Map<String, dynamic>>> byDistrict;

  /// Bir yere dokununca: haritada o yeri açar.
  /// Dokunulan yer ve içinde bulunduğu ilçe listesi.
  final void Function(
          Map<String, dynamic> place, List<Map<String, dynamic>> among)
      onOpenPlace;

  /// Liste görseli için küçültülmüş adres üretir.
  final String Function(String url) thumb;

  const MustSeePage({
    super.key,
    required this.cityId,
    required this.cityName,
    required this.byDistrict,
    required this.onOpenPlace,
    required this.thumb,
  });

  @override
  State<MustSeePage> createState() => _MustSeePageState();
}

class _MustSeePageState extends State<MustSeePage> {
  String? _busy; // rotası oluşturulmakta olan ilçe

  /// İlçedeki yerlerin ortasından başlayan 8 duraklı bir rota oluşturup açar.
  /// Başlangıç ilçe merkezi değil yerlerin ortanca konumudur: alan merkezi dağda
  /// kalabilir, gezilecek yerler ise bir arada durur.
  Future<void> _createRoute(String name) async {
    if (_busy != null) return;
    final places = widget.byDistrict[name] ?? const [];
    if (places.isEmpty) return;
    double median(String key) {
      final v = places.map((p) => (p[key] as num).toDouble()).toList()..sort();
      return v[v.length ~/ 2];
    }

    final lat = median('latitude'), lon = median('longitude');
    // Rota ilçede kalsın: en uzak yere kadar olan mesafe (4–25 km arası).
    var far = 0.0;
    for (final p in places) {
      final d = Geolocator.distanceBetween(
              lat,
              lon,
              (p['latitude'] as num).toDouble(),
              (p['longitude'] as num).toDouble()) /
          1000;
      if (d > far) far = d;
    }
    final radius = far.clamp(4.0, 25.0);
    setState(() => _busy = name);
    final result = await sendRouteRequestToApi(
      context: context,
      cityId: widget.cityId,
      latitude: lat,
      longitude: lon,
      locationCount: 8,
      mustIncludeIds: const [],
      routeName: '$name Rotası',
      maxRadiusKm: radius,
    );
    if (!mounted) return;
    setState(() => _busy = null);
    final id = result?.routeId;
    if (id != null && id > 0) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => MapScreen(routeId: id)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.byDistrict.entries.toList();
    return Scaffold(
      appBar: AppBar(title: Text('Görülmesi gerekenler · ${widget.cityName}')),
      body: ListView.builder(
        padding: const EdgeInsets.only(top: 4, bottom: 28),
        itemCount: entries.length,
        itemBuilder: (_, i) {
          final name = entries[i].key;
          final places = entries[i].value;
          return Padding(
            padding: const EdgeInsets.only(bottom: 26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${places.length} yer',
                        style: const TextStyle(
                            color: Color(0xFF8A9099), fontSize: 13.5),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 150,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: places.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, j) => _PlaceCard(
                      place: places[j],
                      thumb: widget.thumb,
                      onTap: () => widget.onOpenPlace(places[j], places),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: _RouteButton(
                    district: name,
                    busy: _busy == name,
                    disabled: _busy != null && _busy != name,
                    onTap: () => _createRoute(name),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PlaceCard extends StatelessWidget {
  final Map<String, dynamic> place;
  final String Function(String) thumb;
  final VoidCallback onTap;

  const _PlaceCard({
    required this.place,
    required this.thumb,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 132,
          child: Stack(fit: StackFit.expand, children: [
            CachedNetworkImage(
              imageUrl: thumb(place['imageUrl'] as String? ?? ''),
              fit: BoxFit.cover,
              memCacheWidth: 400,
              placeholder: (_, __) => const ColoredBox(color: AppColors.teal),
              errorWidget: (_, __, ___) =>
                  const ColoredBox(color: AppColors.teal),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.transparent, Colors.black.withOpacity(0.78)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.4, 1.0],
                ),
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Text(
                place['name'] as String? ?? '',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _RouteButton extends StatelessWidget {
  final String district;
  final bool busy;
  final bool disabled;
  final VoidCallback onTap;

  const _RouteButton({
    required this.district,
    required this.busy,
    required this.disabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: disabled ? 0.45 : 1,
      child: GestureDetector(
        onTap: (busy || disabled) ? null : onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.teal, width: 1.2),
          ),
          child: busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.2, color: AppColors.teal),
                )
              : Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.route_rounded,
                      color: AppColors.teal, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    '$district için rota oluştur',
                    style: const TextStyle(
                      color: AppColors.teal,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ]),
        ),
      ),
    );
  }
}
