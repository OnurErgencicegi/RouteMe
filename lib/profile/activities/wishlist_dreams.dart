import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/map/current_location_layer.dart';
import 'package:routeappyeni/profile/profile/wishlist/wishlist_item_model.dart';

/// "Burada olsam" listesi.
///
/// - Bulunduğun şehirde (yakınında) bir yer varsa en yakını büyük kartta çıkar.
///   Yakında yer yoksa büyük kart hiç gösterilmez.
/// - Diğerleri düz satırlar hâlinde, konum biliniyorsa yakından uzağa.
/// - Daha önce uğradığın yerler listeden çıkar ve altta tek satırda toplanır.

const _red = Color(0xFFFF4757);
const _teal = Color(0xFF2BAE9A);
const _ink = Color(0xFF161616);
const _muted = Color(0xFF9BA3A0);
const _divider = Color(0xFFF0F1F2);

// "Aynı şehir" kararı uzaklık hesabıyla değil şehir kimliğiyle verilir:
// uygulama açılışta kullanıcının şehrini bir kez bulur (globalCityId), her
// yerin şehri de veride var (city_id). Karşılaştırma iki tam sayıdır; konum
// servisi burada hiç çağrılmaz. Uzaklık yalnızca yazı ve sıralama içindir,
// o da hâlihazırda bilinen son konumdan hesaplanır.

class _Entry {
  final WishlistItemModel item;
  final double? meters;
  const _Entry(this.item, this.meters);
}

class WishlistDreams extends StatefulWidget {
  final List<WishlistItemModel> items;

  /// Kullanıcının uğradığı yerlerin coord id'leri.
  final Set<int> visitedCoordIds;
  final String Function(int? cityId) cityNameOf;
  final void Function(WishlistItemModel) onTap;
  final bool isOwnProfile;
  final ScrollController? controller;

  const WishlistDreams({
    super.key,
    required this.items,
    required this.visitedCoordIds,
    required this.cityNameOf,
    required this.onTap,
    required this.isOwnProfile,
    this.controller,
  });

  @override
  State<WishlistDreams> createState() => _WishlistDreamsState();
}

class _WishlistDreamsState extends State<WishlistDreams> {
  bool _showDone = false;

  String _city(int? id) {
    final n = widget.cityNameOf(id);
    return switch (n) {
      'Istanbul' => 'İstanbul',
      'Izmir' => 'İzmir',
      _ => n,
    };
  }

  static String _km(double m) {
    if (m < 1000) return '${m.round()} m';
    final km = m / 1000;
    if (km < 10) return '${km.toStringAsFixed(1).replaceAll('.', ',')} km';
    return '${km.round()} km';
  }

  String _subtitle(_Entry e) {
    final parts = <String>[
      if (_city(e.item.cityId).isNotEmpty) _city(e.item.cityId),
      if (e.meters != null) _km(e.meters!),
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final pos = CurrentLocationLayer.lastPosition;

    _Entry entry(WishlistItemModel w) => _Entry(
          w,
          (pos != null && w.hasCoords)
              ? Geolocator.distanceBetween(
                  pos.latitude, pos.longitude, w.latitude!, w.longitude!)
              : null,
        );

    final open = <_Entry>[];
    final done = <_Entry>[];
    for (final w in widget.items) {
      (widget.visitedCoordIds.contains(w.coordId) ? done : open).add(entry(w));
    }
    if (pos != null) {
      open.sort((a, b) =>
          (a.meters ?? double.infinity).compareTo(b.meters ?? double.infinity));
    }

    // Büyük kart: kullanıcının şehrindeki ilk yer (liste yakından uzağa
    // sıralıysa en yakını). O şehirde yer yoksa büyük kart yok.
    _Entry? hero;
    final myCity = globalCityId;
    final hi = open.indexWhere(
        (e) => e.item.cityId != null && e.item.cityId == myCity);
    if (hi >= 0) hero = open.removeAt(hi);

    return ListView(
      controller: widget.controller,
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 32),
      children: [
        if (hero != null) _hero(hero),
        if (open.isNotEmpty) ...[
          Padding(
            padding: EdgeInsets.only(top: hero != null ? 16 : 2, bottom: 2),
            child: Row(
              children: [
                Text(hero != null ? 'DİĞERLERİ' : 'HEPSİ',
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.4,
                        color: _red)),
                const Spacer(),
                Text('${open.length} yer',
                    style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFA3ABA8))),
              ],
            ),
          ),
          for (final e in open) _row(e),
        ],
        if (done.isNotEmpty) _doneBox(done),
      ],
    );
  }

  Widget _hero(_Entry e) {
    final city = _city(e.item.cityId);
    final url = e.item.imageUrl.trim();
    return GestureDetector(
      onTap: () => widget.onTap(e.item),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: 190,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (url.isEmpty)
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFF8A98), _red],
                    ),
                  ),
                )
              else
                CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.cover,
                  placeholder: (_, __) =>
                      Container(color: const Color(0xFFFFE9EC)),
                  errorWidget: (_, __, ___) =>
                      Container(color: const Color(0xFFFFB3BC)),
                ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.35, 1.0],
                    colors: [Color(0x0D000000), Color(0xB3000000)],
                  ),
                ),
              ),
              Positioned(
                left: 12,
                top: 12,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _red,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text('BULUNDUĞUN ŞEHİRDE',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.3)),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                            height: 1.15)),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (city.isNotEmpty) city,
                        if (e.meters != null) '${_km(e.meters!)} uzağında',
                      ].join(' · '),
                      style: TextStyle(
                          color: Colors.white.withOpacity(0.9),
                          fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _thumb(WishlistItemModel w, {bool faded = false}) {
    final url = w.imageUrl.trim();
    Widget box(Widget child) => ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: SizedBox(width: 50, height: 50, child: child),
        );
    final fallback = Container(
      color: const Color(0xFFFFEEF0),
      child: const Icon(Icons.favorite_rounded, color: _red, size: 20),
    );
    final img = url.isEmpty
        ? fallback
        : CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            placeholder: (_, __) => Container(color: const Color(0xFFFFEEF0)),
            errorWidget: (_, __, ___) => fallback,
          );
    return Opacity(opacity: faded ? 0.6 : 1, child: box(img));
  }

  Widget _row(_Entry e, {bool done = false}) {
    final sub = _subtitle(e);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.onTap(e.item),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: _divider, width: 1)),
        ),
        child: Row(
          children: [
            _thumb(e.item, faded: done),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: done ? _muted : _ink)),
                  if (sub.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(sub,
                        style: const TextStyle(fontSize: 12, color: _muted)),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              done ? Icons.check_circle_rounded : Icons.favorite_rounded,
              size: 18,
              color: done ? _teal : _red,
            ),
          ],
        ),
      ),
    );
  }

  Widget _doneBox(List<_Entry> done) {
    final title = widget.isOwnProfile
        ? '${done.length} hayalin gerçek oldu'
        : '${done.length} hayali gerçek oldu';
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _showDone = !_showDone),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF1FAF8),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    decoration: const BoxDecoration(
                        color: _teal, shape: BoxShape.circle),
                    child: const Icon(Icons.check_rounded,
                        size: 17, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: _ink)),
                        const SizedBox(height: 2),
                        Text(done.map((e) => e.item.name).join(', '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFF7C8884))),
                      ],
                    ),
                  ),
                  Icon(
                    _showDone
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: const Color(0xFF9BB8B2),
                  ),
                ],
              ),
            ),
          ),
          if (_showDone)
            for (final e in done) _row(e, done: true),
        ],
      ),
    );
  }
}
