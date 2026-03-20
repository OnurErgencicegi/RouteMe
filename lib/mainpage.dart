// 📁 lib/mainpage.dart

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/map/map.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';

const _teal = Color(0xFF2BAE9A);
const _tealDark = Color(0xFF1E8C7E);
const _tealLight = Color(0xFFEAF7F5);
const _bg = Color(0xFFF7F5F2);
const _cardBg = Color(0xFFFFFFFF);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

enum _Scope { myCity, turkey, otherCity }

// city_id null veya <= 0 ise geçersiz sayılır.
// ÖNEMLİ: globals.dart'taki detectCityIdFromLocation fonksiyonunda
// şehir bulunamazsa "globalCityId = 1" yerine "globalCityId = null" set edilmeli!
bool _isValidCityId(int? id) => id != null && id > 0;

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  final ApiProvider _api = ApiProvider();

  // Varsayılan her zaman Türkiye.
  // "Şehrim" ancak: izin VE geçerli globalCityId (>0) varsa aktif olur.
  _Scope _scope = _Scope.turkey;
  int? _selectedCityId;
  String _selectedCityName = '';

  bool _locationPermissionGranted = false;

  bool _isLoading = true;
  List<Map<String, dynamic>> _recentRoutes = [];
  List<Map<String, dynamic>> _topCoords = [];
  List<Map<String, dynamic>> _topCoordsRecent = [];
  List<Map<String, dynamic>> _leaderboard = [];

  @override
  void initState() {
    super.initState();
    _initPermissionAndLoad();
  }

  Future<void> _initPermissionAndLoad() async {
    final granted = await _checkLocationPermission();
    if (mounted) {
      setState(() {
        _locationPermissionGranted = granted;
        // Şehrim: izin VAR ve geçerli bir city_id tespit edilmiş (null değil, > 0)
        if (granted && _isValidCityId(globalCityId)) {
          _scope = _Scope.myCity;
        } else {
          // İzin yok VEYA city tespit başarısız → Türkiye (city_id=null)
          _scope = _Scope.turkey;
        }
      });
    }
    _load();
  }

  Future<bool> _checkLocationPermission() async {
    try {
      final status = await Geolocator.checkPermission();
      return status == LocationPermission.always ||
          status == LocationPermission.whileInUse;
    } catch (_) {
      return false;
    }
  }

  Future<void> _requestLocationPermission() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _showSnackbar(
          'GPS kapalı. Lütfen cihazınızın konum servisini açın.',
          actionLabel: 'Ayarlar',
          onAction: () => Geolocator.openLocationSettings(),
        );
        return;
      }

      final status = await Geolocator.requestPermission();
      final granted = status == LocationPermission.always ||
          status == LocationPermission.whileInUse;

      if (!mounted) return;
      setState(() => _locationPermissionGranted = granted);

      if (granted) {
        if (_isValidCityId(globalCityId)) {
          setState(() => _scope = _Scope.myCity);
          _load();
        } else {
          _showSnackbar(
            'Konum izni verildi ancak şehriniz tespit edilemedi. Türkiye geneli gösteriliyor.',
          );
        }
      } else if (status == LocationPermission.deniedForever) {
        _showSnackbar(
          'Konum izni kalıcı olarak reddedildi. Uygulama ayarlarından izin verebilirsiniz.',
          actionLabel: 'Ayarlar',
          onAction: () => Geolocator.openAppSettings(),
        );
      }
    } catch (e) {
      debugPrint('❌ Permission request error: $e');
    }
  }

  void _showSnackbar(String message,
      {String? actionLabel, VoidCallback? onAction}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF1C1C1C),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 4),
        action: (actionLabel != null && onAction != null)
            ? SnackBarAction(
                label: actionLabel,
                textColor: _teal,
                onPressed: onAction,
              )
            : null,
      ),
    );
  }

  // "Şehrim" pill'i ancak izin VE geçerli city_id varsa aktif
  bool get _myCityEnabled =>
      _locationPermissionGranted && _isValidCityId(globalCityId);

  int? get _activeCityId {
    switch (_scope) {
      case _Scope.myCity:
        return globalCityId; // buraya gelindiyse geçerli olduğu garanti
      case _Scope.turkey:
        return null; // city_id yok → backend tüm Türkiye'yi döner
      case _Scope.otherCity:
        return _selectedCityId;
    }
  }

  String get _scopeLabel {
    switch (_scope) {
      case _Scope.myCity:
        return 'Şehrim';
      case _Scope.turkey:
        return 'Türkiye';
      case _Scope.otherCity:
        return _selectedCityName.isNotEmpty ? _selectedCityName : 'Şehir';
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final data = await _api.fetchMainpageData(cityId: _activeCityId);
      if (!mounted) return;
      if (data != null) {
        setState(() {
          _recentRoutes =
              List<Map<String, dynamic>>.from(data['recent_routes'] ?? []);
          _topCoords =
              List<Map<String, dynamic>>.from(data['top_coords'] ?? []);
          _topCoordsRecent =
              List<Map<String, dynamic>>.from(data['top_coords_recent'] ?? []);
          _leaderboard =
              List<Map<String, dynamic>>.from(data['leaderboard'] ?? []);
        });
      }
    } catch (e) {
      debugPrint('❌ MainPage load error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onScopeTap(_Scope scope) async {
    if (scope == _Scope.myCity) {
      if (!_locationPermissionGranted) {
        _showSnackbar(
          '📍 "Şehrim" için GPS konum iznini aktif etmelisiniz.',
          actionLabel: 'İzin Ver',
          onAction: _requestLocationPermission,
        );
        return;
      }
      if (!_isValidCityId(globalCityId)) {
        _showSnackbar(
            'Şehriniz tespit edilemedi. Konum servisinin açık olduğundan emin olun.');
        return;
      }
    }

    if (scope == _Scope.otherCity) {
      await _showCityPicker();
      return;
    }

    if (_scope == scope) return;
    setState(() => _scope = scope);
    _load();
  }

  Future<void> _showCityPicker() async {
    List<Map<String, dynamic>> cities = [];
    try {
      final resp = await Supabase.instance.client
          .from('cities')
          .select('id, name')
          .order('name');
      cities = List<Map<String, dynamic>>.from(resp);
    } catch (e) {
      debugPrint('❌ cities fetch error: $e');
    }
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CityPickerSheet(
        cities: cities,
        selectedId: _selectedCityId,
        onSelect: (id, name) {
          setState(() {
            _scope = _Scope.otherCity;
            _selectedCityId = id;
            _selectedCityName = name;
          });
          _load();
        },
      ),
    );
  }

  void _openCoordOnMap(Map<String, dynamic> coord) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MapScreen(
          singleCoordData: {
            'id': coord['id'],
            'latitude': (coord['latitude'] as num).toDouble(),
            'longitude': (coord['longitude'] as num).toDouble(),
            'type_id': coord['type_id'] ?? 1,
            'imageUrl': coord['imageUrl'] ?? '',
            'name': coord['name'] ?? '',
          },
        ),
      ),
    );
  }

  void _openRouteOnMap(int routeId) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => MapScreen(routeId: routeId)),
    );
  }

  void _openUserProfile(String nickName) {
    if (nickName.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => VisitProfileScreen(nickName: nickName)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: RefreshIndicator(
        color: _teal,
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            _buildAppBar(),
            if (_isLoading)
              const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator(color: _teal)),
              )
            else
              SliverList(
                delegate: SliverChildListDelegate([
                  const SizedBox(height: 24),
                  _SectionHeader(
                    title: '$_scopeLabel\'deki Son Rotalar',
                    icon: Icons.route_rounded,
                  ),
                  const SizedBox(height: 14),
                  _RecentRoutesRow(
                      routes: _recentRoutes, onTap: _openRouteOnMap),
                  const SizedBox(height: 32),
                  _SectionHeader(
                    title: 'Tüm Zamanların En Çok Ziyaret Edilenleri',
                    icon: Icons.emoji_events_rounded,
                    subtitle: 'En fazla ziyaretten en aza',
                  ),
                  const SizedBox(height: 14),
                  _HorizontalCoordsRow(
                      coords: _topCoords, onTap: _openCoordOnMap),
                  const SizedBox(height: 32),
                  _SectionHeader(
                    title: 'Şu Sıralar Popüler',
                    icon: Icons.local_fire_department_rounded,
                    subtitle: 'Son 1 haftada en çok ziyaret edilenler',
                  ),
                  const SizedBox(height: 14),
                  _HorizontalCoordsRow(
                    coords: _topCoordsRecent,
                    onTap: _openCoordOnMap,
                    accentColor: const Color(0xFFFF6B35),
                  ),
                  const SizedBox(height: 32),
                  _SectionHeader(
                    title: 'En Çok Gezenler',
                    icon: Icons.military_tech_rounded,
                    subtitle: _scope == _Scope.turkey
                        ? 'Türkiye geneli sıralama'
                        : '$_scopeLabel sıralaması',
                  ),
                  const SizedBox(height: 14),
                  _LeaderboardList(
                      users: _leaderboard, onTap: _openUserProfile),
                  const SizedBox(height: 36),
                ]),
              ),
          ],
        ),
      ),
    );
  }

  SliverAppBar _buildAppBar() {
    return SliverAppBar(
      expandedHeight: 130,
      floating: true,
      snap: true,
      pinned: false,
      backgroundColor: _teal,
      elevation: 0,
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [_teal, _tealDark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  const Text(
                    'RouteApp',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.8,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Keşfet · Gez · Paylaş',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.82),
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _ScopePill(
                        label: 'Şehrim',
                        icon: _myCityEnabled
                            ? Icons.home_rounded
                            : Icons.location_off_rounded,
                        active: _scope == _Scope.myCity,
                        onTap: () => _onScopeTap(_Scope.myCity),
                        disabled: !_myCityEnabled,
                      ),
                      const SizedBox(width: 8),
                      _ScopePill(
                        label: 'Türkiye',
                        icon: Icons.public_rounded,
                        active: _scope == _Scope.turkey,
                        onTap: () => _onScopeTap(_Scope.turkey),
                      ),
                      const SizedBox(width: 8),
                      _ScopePill(
                        label: _scope == _Scope.otherCity &&
                                _selectedCityName.isNotEmpty
                            ? _selectedCityName
                            : 'Şehir Seç',
                        icon: Icons.location_city_rounded,
                        active: _scope == _Scope.otherCity,
                        onTap: () => _onScopeTap(_Scope.otherCity),
                        showChevron: true,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Scope Pill
// ─────────────────────────────────────────────────────────────────────────────

class _ScopePill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  final bool showChevron;
  final bool disabled;

  const _ScopePill({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
    this.showChevron = false,
    this.disabled = false,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveActive = active && !disabled;

    Color fgColor() {
      if (effectiveActive) return _teal;
      if (disabled) return Colors.white.withOpacity(0.28);
      return Colors.white;
    }

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: effectiveActive
              ? Colors.white
              : disabled
                  ? Colors.white.withOpacity(0.07)
                  : Colors.white.withOpacity(0.18),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: effectiveActive
                ? Colors.white
                : disabled
                    ? Colors.white.withOpacity(0.14)
                    : Colors.white.withOpacity(0.35),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: fgColor()),
            const SizedBox(width: 5),
            Text(label,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: fgColor())),
            if (showChevron) ...[
              const SizedBox(width: 2),
              Icon(Icons.keyboard_arrow_down_rounded,
                  size: 14, color: fgColor()),
            ],
            if (disabled) ...[
              const SizedBox(width: 3),
              Icon(Icons.lock_rounded,
                  size: 10, color: Colors.white.withOpacity(0.28)),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// City Picker Bottom Sheet
// ─────────────────────────────────────────────────────────────────────────────

class _CityPickerSheet extends StatefulWidget {
  final List<Map<String, dynamic>> cities;
  final int? selectedId;
  final void Function(int id, String name) onSelect;

  const _CityPickerSheet({
    required this.cities,
    required this.selectedId,
    required this.onSelect,
  });

  @override
  State<_CityPickerSheet> createState() => _CityPickerSheetState();
}

class _CityPickerSheetState extends State<_CityPickerSheet> {
  String _query = '';

  List<Map<String, dynamic>> get _filtered => widget.cities
      .where((c) =>
          (c['name'] as String).toLowerCase().contains(_query.toLowerCase()))
      .toList();

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (_, scrollController) => Container(
        decoration: const BoxDecoration(
          color: _bg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _textMuted.withOpacity(0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Şehir Seç',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                        letterSpacing: -0.4)),
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Şehir ara...',
                  hintStyle: const TextStyle(color: _textMuted, fontSize: 14),
                  prefixIcon: const Icon(Icons.search_rounded,
                      color: _textMuted, size: 20),
                  filled: true,
                  fillColor: _cardBg,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: widget.cities.isEmpty
                  ? const Center(child: CircularProgressIndicator(color: _teal))
                  : ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _filtered.length,
                      itemBuilder: (_, i) {
                        final city = _filtered[i];
                        final id = city['id'] as int;
                        final name = city['name'] as String;
                        final isSelected = id == widget.selectedId;
                        return ListTile(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isSelected ? _tealLight : _cardBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(Icons.location_city_rounded,
                                color: isSelected ? _teal : _textMuted,
                                size: 18),
                          ),
                          title: Text(name,
                              style: TextStyle(
                                  fontWeight: isSelected
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: isSelected ? _teal : _textPrimary,
                                  fontSize: 15)),
                          trailing: isSelected
                              ? const Icon(Icons.check_circle_rounded,
                                  color: _teal, size: 20)
                              : null,
                          onTap: () {
                            Navigator.pop(context);
                            widget.onSelect(id, name);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Section Header
// ─────────────────────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  final String? subtitle;

  const _SectionHeader(
      {required this.title, required this.icon, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
                color: _tealLight, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: _teal, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                        letterSpacing: -0.3)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!,
                      style: const TextStyle(
                          fontSize: 12,
                          color: _textMuted,
                          fontWeight: FontWeight.w400)),
                ],
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: _textMuted, size: 22),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Recent Routes
// ─────────────────────────────────────────────────────────────────────────────

class _RecentRoutesRow extends StatelessWidget {
  final List<Map<String, dynamic>> routes;
  final void Function(int routeId) onTap;

  const _RecentRoutesRow({required this.routes, required this.onTap});

  @override
  Widget build(BuildContext context) {
    if (routes.isEmpty) {
      return const _EmptyState(message: 'Bu şehirde henüz rota oluşturulmamış');
    }
    return SizedBox(
      height: 148,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: routes.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) => _RouteCard(
          route: routes[i],
          index: i,
          onTap: () {
            final id = routes[i]['id'] as int?;
            if (id != null) onTap(id);
          },
        ),
      ),
    );
  }
}

class _RouteCard extends StatelessWidget {
  final Map<String, dynamic> route;
  final int index;
  final VoidCallback onTap;

  const _RouteCard(
      {required this.route, required this.index, required this.onTap});

  static const _gradients = [
    [Color(0xFF2BAE9A), Color(0xFF1E8C7E)],
    [Color(0xFF2196B0), Color(0xFF176080)],
    [Color(0xFF35AE62), Color(0xFF1E8C46)],
    [Color(0xFF2B7DAE), Color(0xFF1E5C8C)],
  ];

  @override
  Widget build(BuildContext context) {
    final name = route['route_name'] as String? ?? 'Rota';
    final coverImage = route['cover_image'] as String? ?? '';
    final hasImage = coverImage.isNotEmpty;
    final colors = _gradients[index % _gradients.length];

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 175,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: hasImage
                  ? Colors.black.withOpacity(0.25)
                  : colors[0].withOpacity(0.32),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(fit: StackFit.expand, children: [
            if (hasImage)
              CachedNetworkImage(
                imageUrl: coverImage,
                fit: BoxFit.cover,
                placeholder: (_, __) => _RouteGradientBg(colors: colors),
                errorWidget: (_, __, ___) => _RouteGradientBg(colors: colors),
              )
            else
              _RouteGradientBg(colors: colors),
            if (hasImage)
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      Colors.black.withOpacity(0.68)
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.3, 1.0],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.22),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.route_rounded,
                        color: Colors.white, size: 18),
                  ),
                  const Spacer(),
                  Text(name,
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          height: 1.25),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 8),
                  Row(children: [
                    Icon(Icons.map_rounded,
                        color: Colors.white.withOpacity(0.72), size: 11),
                    const SizedBox(width: 4),
                    Text('Haritada Gör',
                        style: TextStyle(
                            color: Colors.white.withOpacity(0.72),
                            fontSize: 11,
                            fontWeight: FontWeight.w600)),
                  ]),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _RouteGradientBg extends StatelessWidget {
  final List<Color> colors;
  const _RouteGradientBg({required this.colors});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
              colors: colors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight),
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Horizontal Coords Row
// ─────────────────────────────────────────────────────────────────────────────

class _HorizontalCoordsRow extends StatelessWidget {
  final List<Map<String, dynamic>> coords;
  final void Function(Map<String, dynamic>) onTap;
  final Color accentColor;

  const _HorizontalCoordsRow(
      {required this.coords, required this.onTap, this.accentColor = _teal});

  @override
  Widget build(BuildContext context) {
    if (coords.isEmpty) return const _EmptyState(message: 'Henüz veri yok');
    return SizedBox(
      height: 220,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: coords.length,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (_, i) => _HorizontalCoordCard(
          coord: coords[i],
          rank: i + 1,
          accentColor: accentColor,
          onTap: () => onTap(coords[i]),
        ),
      ),
    );
  }
}

class _HorizontalCoordCard extends StatelessWidget {
  final Map<String, dynamic> coord;
  final int rank;
  final Color accentColor;
  final VoidCallback onTap;

  const _HorizontalCoordCard(
      {required this.coord,
      required this.rank,
      required this.accentColor,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final imageUrl = coord['imageUrl'] as String? ?? '';
    final name = coord['name'] as String? ?? 'Bilinmeyen Yer';
    final visitCount = coord['visit_count'] as int? ?? 0;
    final hasImage = imageUrl.isNotEmpty;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 190,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.14),
                blurRadius: 16,
                offset: const Offset(0, 5))
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(fit: StackFit.expand, children: [
            if (hasImage)
              CachedNetworkImage(
                imageUrl: imageUrl,
                fit: BoxFit.cover,
                placeholder: (_, __) => _CoordPlaceholder(color: accentColor),
                errorWidget: (_, __, ___) =>
                    _CoordPlaceholder(color: accentColor),
              )
            else
              _CoordPlaceholder(color: accentColor),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.transparent, Colors.black.withOpacity(0.75)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.4, 1.0],
                ),
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(name,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                          height: 1.2),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 6),
                  Row(children: [
                    const Icon(Icons.people_alt_rounded,
                        color: Colors.white70, size: 12),
                    const SizedBox(width: 4),
                    Text('$visitCount ziyaret',
                        style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.w500)),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8)),
                      child:
                          const Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.map_rounded, color: Colors.white, size: 11),
                        SizedBox(width: 3),
                        Text('Aç',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ]),
                ],
              ),
            ),
            Positioned(
              top: 10,
              left: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: rank <= 3
                      ? Colors.amber.shade700
                      : Colors.black.withOpacity(0.45),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (rank <= 3) ...[
                    const Icon(Icons.star_rounded,
                        color: Colors.white, size: 11),
                    const SizedBox(width: 3),
                  ],
                  Text('#$rank',
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 11)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _CoordPlaceholder extends StatelessWidget {
  final Color color;
  const _CoordPlaceholder({this.color = _teal});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
              colors: [color, color.withOpacity(0.7)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight),
        ),
        child: const Center(
            child: Icon(Icons.place_rounded, color: Colors.white30, size: 48)),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Leaderboard
// ─────────────────────────────────────────────────────────────────────────────

class _LeaderboardList extends StatelessWidget {
  final List<Map<String, dynamic>> users;
  final void Function(String nickName) onTap;

  const _LeaderboardList({required this.users, required this.onTap});

  @override
  Widget build(BuildContext context) {
    if (users.isEmpty) return const _EmptyState(message: 'Henüz veri yok');
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.07),
              blurRadius: 18,
              offset: const Offset(0, 4))
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Column(
          children: [
            for (int i = 0; i < users.length; i++) ...[
              _LeaderboardTile(
                rank: i + 1,
                user: users[i],
                onTap: () => onTap(users[i]['nick_name'] as String? ?? ''),
              ),
              if (i < users.length - 1)
                const Divider(
                    height: 1,
                    thickness: 1,
                    indent: 72,
                    endIndent: 20,
                    color: Color(0xFFF0EEE9)),
            ],
          ],
        ),
      ),
    );
  }
}

class _LeaderboardTile extends StatelessWidget {
  final int rank;
  final Map<String, dynamic> user;
  final VoidCallback onTap;

  const _LeaderboardTile(
      {required this.rank, required this.user, required this.onTap});

  Color get _medalColor {
    switch (rank) {
      case 1:
        return Colors.amber.shade600;
      case 2:
        return Colors.blueGrey.shade400;
      case 3:
        return Colors.brown.shade400;
      default:
        return _textMuted;
    }
  }

  IconData get _medalIcon {
    switch (rank) {
      case 1:
        return Icons.emoji_events_rounded;
      case 2:
        return Icons.military_tech_rounded;
      case 3:
        return Icons.workspace_premium_rounded;
      default:
        return Icons.circle;
    }
  }

  @override
  Widget build(BuildContext context) {
    final nick = user['nick_name'] as String? ?? '';
    final pfp = user['pfp_image_url'] as String? ?? '';
    final visitCount = user['visit_count'] as int? ?? 0;

    return InkWell(
      onTap: onTap,
      splashColor: _tealLight,
      highlightColor: _tealLight.withOpacity(0.5),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          SizedBox(
            width: 32,
            child: rank <= 3
                ? Icon(_medalIcon, color: _medalColor, size: 26)
                : Text('$rank',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: _textMuted,
                        fontWeight: FontWeight.w800,
                        fontSize: 15)),
          ),
          const SizedBox(width: 12),
          CircleAvatar(
            radius: 23,
            backgroundColor: _tealLight,
            backgroundImage: pfp.isNotEmpty ? NetworkImage(pfp) : null,
            child: pfp.isEmpty
                ? const Icon(Icons.person_rounded, color: _teal, size: 22)
                : null,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              nick.isNotEmpty ? nick : 'Kullanıcı',
              style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: _textPrimary),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
                color: _tealLight, borderRadius: BorderRadius.circular(14)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.location_on_rounded, color: _teal, size: 13),
              const SizedBox(width: 4),
              Text('$visitCount',
                  style: const TextStyle(
                      color: _teal, fontWeight: FontWeight.w800, fontSize: 13)),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty State
// ─────────────────────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final String message;
  const _EmptyState({required this.message});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Center(
          child: Text(message,
              style: const TextStyle(color: _textMuted, fontSize: 14),
              textAlign: TextAlign.center),
        ),
      );
}
