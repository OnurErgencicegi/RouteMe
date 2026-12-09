// 📁 lib/routes_page.dart
//
// Bir kapsamdaki (şehir ya da Türkiye) rotaların tam sayfa listesi.
// Ana sayfadaki "Rotalar" başlığından açılır.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/map+directions/map/map.dart';
import 'package:routeappyeni/theme/app_theme.dart';

enum _RouteSort { newest, mostLiked, nearest }

/// Otomatik verilen "X - Varış Noktası" adını sade hale getirir.
String routeDisplayName(String name) {
  final cleaned =
      name.replaceAll(RegExp(r'\s*-\s*Varış Noktası\s*$'), '').trim();
  if (cleaned.isEmpty || cleaned == name.trim()) return name;
  return '$cleaned rotası';
}

String _timeAgo(String? iso) {
  final t = DateTime.tryParse(iso ?? '')?.toLocal();
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 60) return 'az önce';
  if (d.inHours < 24) return '${d.inHours} saat önce';
  if (d.inDays < 7) return '${d.inDays} gün önce';
  if (d.inDays < 30) return '${d.inDays ~/ 7} hafta önce';
  if (d.inDays < 365) return '${d.inDays ~/ 30} ay önce';
  return '${d.inDays ~/ 365} yıl önce';
}

class RoutesPage extends StatefulWidget {
  /// Ana sayfanın zaten yüklediği rotalar; sayfa bunlarla anında açılır,
  /// tam liste gelince yerini ona bırakır.
  final List<Map<String, dynamic>> routes;

  /// Listelenen şehir; null ise tüm Türkiye.
  final int? cityId;

  /// Başlıkta gösterilen kapsam adı ("Şehrim", "Türkiye", şehir adı).
  final String scopeLabel;

  /// "Rota oluştur" çağrısına basılınca: rota oluşturma sekmesini açar.
  final VoidCallback onCreateRoute;

  const RoutesPage({
    super.key,
    required this.routes,
    required this.cityId,
    required this.scopeLabel,
    required this.onCreateRoute,
  });

  @override
  State<RoutesPage> createState() => _RoutesPageState();
}

class _RoutesPageState extends State<RoutesPage> {
  final ApiProvider _api = ApiProvider();
  _RouteSort _sort = _RouteSort.newest;
  late List<Map<String, dynamic>> _routes = widget.routes;
  bool _loading = true;
  bool _failed = false;
  Position? _pos;

  @override
  void initState() {
    super.initState();
    _load();
    _loadPosition();
  }

  Future<void> _loadPosition() async {
    try {
      final perm = await Geolocator.checkPermission();
      if (perm != LocationPermission.always &&
          perm != LocationPermission.whileInUse) return;
      final pos = await Geolocator.getLastKnownPosition();
      if (mounted && pos != null) setState(() => _pos = pos);
    } catch (_) {}
  }

  Future<void> _load() async {
    final sort = _sort;
    setState(() {
      _loading = true;
      _failed = false;
    });
    final list = await _api.fetchRoutesList(
      cityId: widget.cityId,
      sort: sort == _RouteSort.mostLiked ? 'liked' : 'newest',
    );
    if (!mounted || sort != _sort) return;
    setState(() {
      _loading = false;
      _failed = list == null;
      if (list != null) _routes = list;
    });
  }

  void _setSort(_RouteSort s) {
    if (s == _sort) return;
    final refetch =
        (s == _RouteSort.mostLiked) != (_sort == _RouteSort.mostLiked);
    setState(() => _sort = s);
    if (refetch || _failed) _load();
  }

  double? _km(Map<String, dynamic> r) {
    final lat = (r['latitude'] as num?)?.toDouble();
    final lon = (r['longitude'] as num?)?.toDouble();
    final p = _pos;
    if (p == null || lat == null || lon == null) return null;
    return Geolocator.distanceBetween(p.latitude, p.longitude, lat, lon) / 1000;
  }

  List<Map<String, dynamic>> get _sorted {
    if (_sort != _RouteSort.nearest) return _routes;
    final list = [..._routes];
    list.sort((a, b) =>
        (_km(a) ?? double.infinity).compareTo(_km(b) ?? double.infinity));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final routes = _sorted;
    return Scaffold(
      appBar: AppBar(title: Text('Rotalar · ${widget.scopeLabel}')),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(children: [
              _SortChip(
                label: 'En yeni',
                icon: Icons.schedule_rounded,
                active: _sort == _RouteSort.newest,
                onTap: () => _setSort(_RouteSort.newest),
              ),
              const SizedBox(width: 8),
              _SortChip(
                label: 'En çok beğenilen',
                icon: Icons.favorite_rounded,
                active: _sort == _RouteSort.mostLiked,
                onTap: () => _setSort(_RouteSort.mostLiked),
              ),
              // Konum yoksa "yakın" sıralaması bir şey ifade etmez.
              if (_pos != null) ...[
                const SizedBox(width: 8),
                _SortChip(
                  label: 'Sana yakın',
                  icon: Icons.near_me_rounded,
                  active: _sort == _RouteSort.nearest,
                  onTap: () => _setSort(_RouteSort.nearest),
                ),
              ],
            ]),
          ),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          if (_failed)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(children: [
                const Expanded(
                    child: Text('Rotalar yenilenemedi.',
                        style: TextStyle(color: AppColors.ink))),
                TextButton(onPressed: _load, child: const Text('Tekrar dene')),
              ]),
            ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              // Son öğe her zaman "kendi rotanı oluştur" kartıdır.
              itemCount: routes.length + (_loading && routes.isEmpty ? 0 : 1),
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (_, i) {
                if (i == routes.length) {
                  return _CreateRouteCard(
                    count: routes.length,
                    onTap: () {
                      Navigator.of(context).pop();
                      widget.onCreateRoute();
                    },
                  );
                }
                return _RouteTile(
                  route: routes[i],
                  km: _km(routes[i]),
                  onTap: () {
                    final id = routes[i]['id'] as int?;
                    if (id == null) return;
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => MapScreen(routeId: id)),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Listenin sonunda duran çağrı: hazır rotalar uymadıysa kendi rotanı kur.
class _CreateRouteCard extends StatelessWidget {
  final int count;
  final VoidCallback onTap;

  const _CreateRouteCard({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final title = count == 0
        ? 'Burada henüz rota yok'
        : (count == 1
            ? 'Bu rota sana uymadı mı?'
            : 'Bu rotalar sana uymadı mı?');
    final body = count == 0
        ? 'İlk rotayı sen oluştur. Bulunduğun yerden başlayıp en yakın '
            'yerleri sırayla gezdiren bir rota hazırlayalım.'
        : 'Kendi rotanı oluştur. Bulunduğun yerden başlayıp en yakın '
            'yerleri sırayla gezdiren bir rota hazırlayalım.';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: const TextStyle(
                color: Color(0xFF6E6E6E), fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onTap,
              icon: const Icon(Icons.add_location_alt_rounded, size: 18),
              label: const Text('Rota oluştur'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SortChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  const _SortChip({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = active ? Colors.white : AppColors.ink;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: active ? AppColors.teal : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: active ? AppColors.teal : AppColors.border),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 6),
          Text(label,
              style: TextStyle(
                  color: fg, fontSize: 14, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
}

class _RouteTile extends StatelessWidget {
  final Map<String, dynamic> route;
  final double? km;
  final VoidCallback onTap;

  const _RouteTile(
      {required this.route, required this.km, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final name = routeDisplayName(route['route_name'] as String? ?? 'Rota');
    final cover = route['cover_image'] as String? ?? '';
    final ago = _timeAgo(route['created_at'] as String?);
    final stops = (route['stop_count'] as num?)?.toInt() ?? 0;
    final likes = (route['like_count'] as num?)?.toInt() ?? 0;
    final creator = route['creator'] as Map?;
    final nick = creator?['nick_name'] as String? ?? '';
    final pfp = creator?['pfp_image_url'] as String? ?? '';
    final d = km;

    final facts = [
      if (stops > 0) '$stops durak',
      if (d != null)
        d < 1
            ? '${(d * 1000).round()} m uzakta'
            : '${d.toStringAsFixed(d < 10 ? 1 : 0).replaceAll('.', ',')} km uzakta',
      if (ago.isNotEmpty) ago,
    ].join(' · ');

    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: 190,
          child: Stack(fit: StackFit.expand, children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.teal, AppColors.tealDark],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
            if (cover.isNotEmpty)
              CachedNetworkImage(
                imageUrl: cover,
                fit: BoxFit.cover,
                memCacheWidth: 900,
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withOpacity(0.35),
                    Colors.transparent,
                    Colors.black.withOpacity(0.8),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.4, 1.0],
                ),
              ),
            ),
            if (nick.isNotEmpty)
              Positioned(
                left: 14,
                top: 12,
                right: 90,
                child: Row(children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: Colors.white,
                    backgroundImage:
                        pfp.isNotEmpty ? CachedNetworkImageProvider(pfp) : null,
                    child: pfp.isEmpty
                        ? const Icon(Icons.person,
                            size: 16, color: AppColors.teal)
                        : null,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      nick,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ]),
              ),
            if (likes > 0)
              Positioned(
                right: 12,
                top: 12,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(
                      Icons.favorite_rounded,
                      size: 14,
                      color: route['liked'] == true
                          ? const Color(0xFFFF5A6E)
                          : Colors.white,
                    ),
                    const SizedBox(width: 4),
                    Text('$likes',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      height: 1.2,
                    ),
                  ),
                  if (facts.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      facts,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: Colors.white.withOpacity(0.9), fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
