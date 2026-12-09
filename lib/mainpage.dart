// 📁 lib/mainpage.dart

import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:routeappyeni/social/custom_header.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/map/embedded_coords.dart';
import 'package:routeappyeni/map+directions/map/map.dart';
import 'package:routeappyeni/routes_page.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';

const _teal = Color(0xFF2BAE9A);
const _tealDark = Color(0xFF1E8C7E);
const _tealLight = Color(0xFFEAF7F5);
const _bg = Color(0xFFF7F5F2);
const _cardBg = Color(0xFFFFFFFF);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

enum _Scope { myCity, turkey, otherCity }

bool _isValidCityId(int? id) => id != null && id > 0;

/// Bir bölümün gösterilmesi için gereken en az kayıt. Daha azı boşluğu
/// vurguladığı için bölüm hiç çizilmez.
const int _minSectionItems = 2;

/// Türkiye kapsamında "Görülmesi gerekenler" için örnek alınan şehirler:
/// İstanbul, Antalya, İzmir, Nevşehir, Ankara, Muğla.
const List<int> _featuredCityIds = [34, 7, 35, 50, 6, 48];

double _rating(Map<String, dynamic> c) =>
    (c['coord_rating'] as num?)?.toDouble() ?? 0;

/// İki nokta arası yaklaşık mesafe (km).
double _distanceKm(double lat1, double lon1, double lat2, double lon2) {
  const rad = pi / 180;
  final x = (lon2 - lon1) * rad * cos((lat1 + lat2) / 2 * rad);
  final y = (lat2 - lat1) * rad;
  return 6371 * sqrt(x * x + y * y);
}

double _median(List<double> v) {
  if (v.isEmpty) return 0;
  final s = [...v]..sort();
  return s[s.length ~/ 2];
}

/// Aynı yerin veride birden çok kaydı olabiliyor; ad üzerinden tekilleştirir.
String _nameKey(Map<String, dynamic> c) => ((c['name'] as String?) ?? '')
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9ğüşıöç]+'), '');

/// Wikimedia'nın tam boy görsel bağlantısını https ve küçük boyuta çevirir.
String _thumbUrl(String url, {int width = 640}) {
  if (!url.contains('Special:FilePath')) return url;
  final https = url.replaceFirst('http://', 'https://');
  return https.contains('?') ? https : '$https?width=$width';
}

// ─────────────────────────────────────────────────────────────────────────────
// Responsive Helper
// ─────────────────────────────────────────────────────────────────────────────

class _R {
  final double screenW;
  final double screenH;

  const _R(this.screenW, this.screenH);

  factory _R.of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return _R(size.width, size.height);
  }

  bool get isTablet => screenW >= 600;
  bool get isSmallPhone => screenW < 360;

  double w(double fraction, {double min = 0, double max = double.infinity}) =>
      (screenW * fraction).clamp(min, max);

  double h(double fraction, {double min = 0, double max = double.infinity}) =>
      (screenH * fraction).clamp(min, max);

  double get fontAppTitle => isTablet ? 30 : (isSmallPhone ? 22 : 26);
  double get fontSubtitle => isTablet ? 15 : (isSmallPhone ? 11 : 13);
  double get fontSection => isTablet ? 18 : (isSmallPhone ? 14 : 16);
  double get fontSectionSub => isTablet ? 14 : 12;
  double get fontCard => isTablet ? 16 : (isSmallPhone ? 12 : 14);
  double get fontSmall => isTablet ? 13 : (isSmallPhone ? 10 : 11);
  double get fontPill => isTablet ? 14 : 12;
  double get fontLeaderNick => isTablet ? 17 : 15;
  double get fontLeaderCount => isTablet ? 15 : 13;

  double get hPad => isTablet ? 28 : (isSmallPhone ? 14 : 20);
  double get sectionGap => isTablet ? 40 : 32;
  double get cardGap => isTablet ? 18 : (isSmallPhone ? 10 : 14);

  double get appBarExpandedHeight =>
      isTablet ? 160 : (isSmallPhone ? 126 : 136);
  EdgeInsets get appBarPadding => isTablet
      ? const EdgeInsets.fromLTRB(28, 10, 28, 20)
      : (isSmallPhone
          ? const EdgeInsets.fromLTRB(16, 6, 16, 12)
          : const EdgeInsets.fromLTRB(22, 8, 22, 16));

  double get routeCardWidth =>
      isTablet ? w(0.26, min: 180, max: 260) : w(0.44, min: 145, max: 200);
  double get routeCardHeight =>
      isTablet ? h(0.20, min: 150, max: 200) : h(0.18, min: 130, max: 160);

  double get coordCardWidth =>
      isTablet ? w(0.27, min: 200, max: 280) : w(0.46, min: 160, max: 210);
  double get coordCardHeight =>
      isTablet ? h(0.26, min: 200, max: 280) : h(0.26, min: 200, max: 240);

  double get avatarRadius => isTablet ? 28 : 23;
  double get medalIconSize => isTablet ? 30 : 26;
}

// ─────────────────────────────────────────────────────────────────────────────
// MainPage — Reaktif wrapper
// ─────────────────────────────────────────────────────────────────────────────

class MainPage extends StatelessWidget {
  const MainPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int?>(
      valueListenable: cityIdNotifier,
      builder: (context, cityId, _) {
        return _MainPageContent(cityId: cityId ?? 0);
      },
    );
  }
}

class _MainPageContent extends StatefulWidget {
  final int cityId;
  const _MainPageContent({required this.cityId});

  @override
  State<_MainPageContent> createState() => _MainPageContentState();
}

class _MainPageContentState extends State<_MainPageContent> {
  final ApiProvider _api = ApiProvider();

  _Scope _scope = _Scope.turkey;
  int? _selectedCityId;
  String _selectedCityName = '';
  bool _locationPermissionGranted = false;

  bool _isLoading = true;
  List<Map<String, dynamic>> _recentRoutes = [];
  List<Map<String, dynamic>> _topCoords = [];
  List<Map<String, dynamic>> _topCoordsRecent = [];
  List<Map<String, dynamic>> _leaderboard = [];
  List<Map<String, dynamic>> _mustSee = [];
  bool _mustSeeNearUser = false;

  // ── Notification ──────────────────────────────────────────────────────────
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    _fetchUnreadCount();
    _initPermissionAndLoad();
  }

  @override
  void didUpdateWidget(_MainPageContent old) {
    super.didUpdateWidget(old);
    if (old.cityId != widget.cityId) {
      debugPrint(
          '🔔 MainPage: cityId değişti ${old.cityId} → ${widget.cityId}');
      if (_scope == _Scope.myCity) {
        _load();
      }
      if (!_locationPermissionGranted) return;
      if (_scope == _Scope.turkey) {
        setState(() => _scope = _Scope.myCity);
        _load();
      }
    }
  }

  // ── Notification fetch & show ─────────────────────────────────────────────

  Future<void> _fetchUnreadCount() async {
    try {
      final count = await _api.getUnreadNotificationCount();
      if (mounted) setState(() => _unreadCount = count);
    } catch (e) {
      debugPrint('❌ [MainPage] Unread count error: $e');
    }
  }

  void _showNotifications() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      builder: (_) => const NotificationPanel(),
    );
    // Panel kapandıktan sonra badge'i güncelle
    _fetchUnreadCount();
  }

  // ── Location & Load ───────────────────────────────────────────────────────

  Future<void> _initPermissionAndLoad() async {
    final granted = await _checkLocationPermission();

    if (!mounted) return;
    setState(() {
      _locationPermissionGranted = granted;
      _scope = (granted && _isValidCityId(globalCityId))
          ? _Scope.myCity
          : _Scope.turkey;
    });

    _load();

    if (!granted) {
      await _requestLocationPermission();
      final grantedNow = await _checkLocationPermission();
      if (!mounted) return;
      setState(() {
        _locationPermissionGranted = grantedNow;
        if (grantedNow && _isValidCityId(globalCityId)) {
          _scope = _Scope.myCity;
        }
      });
      if (grantedNow && _isValidCityId(globalCityId)) {
        _load();
      }
    }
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
          'Konum izni kalıcı olarak reddedildi.',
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

  bool get _myCityEnabled =>
      _locationPermissionGranted && _isValidCityId(globalCityId);

  int? get _activeCityId {
    switch (_scope) {
      case _Scope.myCity:
        return widget.cityId;
      case _Scope.turkey:
        return null;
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

  /// Uygulamayla gelen veriden görseli olan "görülmesi gereken" yerleri seçer.
  /// Sıra her gün değişir; ağ gerektirmez.
  Future<void> _loadMustSee() async {
    final cityId = _activeCityId;
    final single = _isValidCityId(cityId);
    final ids = single ? [cityId!] : _featuredCityIds;
    final perCity = single ? 12 : 3;
    final seed = DateTime.now().difference(DateTime(2024)).inDays;
    final picked = <Map<String, dynamic>>[];
    var nearUser = false;
    Position? userPos;
    if (single && _locationPermissionGranted) {
      try {
        userPos = await Geolocator.getLastKnownPosition();
      } catch (_) {}
    }
    try {
      for (final id in ids) {
        final all = await EmbeddedCoords.load(id);
        final withImage = all.where((c) {
          final img = (c['imageUrl'] as String?) ?? '';
          return img.isNotEmpty &&
              c['latitude'] is num &&
              c['longitude'] is num;
        }).toList();

        if (withImage.isEmpty) continue;

        // Referans nokta: kullanıcı bu şehirdeyse konumu, değilse şehrin
        // merkezi (mekânların yoğunlaştığı yer, yani ortanca koordinat).
        final cLat = _median(
            withImage.map((c) => (c['latitude'] as num).toDouble()).toList());
        final cLon = _median(
            withImage.map((c) => (c['longitude'] as num).toDouble()).toList());
        var refLat = cLat, refLon = cLon;
        if (single &&
            userPos != null &&
            _distanceKm(userPos.latitude, userPos.longitude, cLat, cLon) < 60) {
          refLat = userPos.latitude;
          refLon = userPos.longitude;
          nearUser = true;
        }

        // Yalnızca elle "görülmesi gereken" işaretlenmiş yerler aday olur.
        // Diğer kayıtların puanı işletme puanıdır (kafe, lokanta 4,5 alır)
        // ve değerlendirme sayısı olmadığı için ünü göstermez. İşaretli yeri
        // az olan şehirde tüm fotoğraflı yerlere dönülür.
        bool isMust(Map<String, dynamic> c) =>
            c['must_see'] == true || c['must_see'] == 1;
        final curated = withImage.where(isMust).toList();
        final pool = curated.length >= 3 ? curated : withImage;

        // Puan: yarısı mekânın kendi puanı, yarısı yakınlık. Uzaktaki ünlü
        // yer (ör. 30 km ötedeki antik kent) merkezdekilerin arkasına düşer.
        double score(Map<String, dynamic> c) {
          final d = _distanceKm(
              refLat,
              refLon,
              (c['latitude'] as num).toDouble(),
              (c['longitude'] as num).toDouble());
          final quality = ((_rating(c) - 2.5) / 2.5).clamp(0.0, 1.0);
          // Türkiye görünümünde yakınlık anlamsız: yalnızca puan sayılır.
          if (!single) return quality;
          return quality * 0.5 + exp(-d / 8) * 0.5;
        }

        pool.shuffle(Random(seed + id));
        final scores = {for (final c in pool) c['id']: score(c)};
        pool.sort((a, b) => scores[b['id']]!.compareTo(scores[a['id']]!));
        final seen = <String>{};
        for (final c in pool) {
          if (!seen.add(_nameKey(c))) continue;
          picked.add({
            ...c,
            if (nearUser)
              '_km': _distanceKm(
                  refLat,
                  refLon,
                  (c['latitude'] as num).toDouble(),
                  (c['longitude'] as num).toDouble()),
          });
          if (seen.length >= perCity) break;
        }
      }
      if (!single) {
        // En yüksek puanlılar başta; eşitler her gün farklı sırada.
        picked.shuffle(Random(seed));
        picked.sort((a, b) => _rating(b).compareTo(_rating(a)));
      }
    } catch (e) {
      debugPrint('❌ MainPage must-see error: $e');
    }
    if (mounted && _activeCityId == cityId) {
      setState(() {
        _mustSee = picked;
        _mustSeeNearUser = nearUser;
      });
    }
  }

  /// Bir mekânı kaç kişinin gezdiği (sunucunun "en çok ziyaret" listesinden).
  Map<dynamic, int> get _visitCounts => {
        for (final c in [..._topCoords, ..._topCoordsRecent])
          c['id']: (c['visit_count'] as num?)?.toInt() ?? 0,
      };

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    _loadMustSee();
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

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final r = _R.of(context);

    return Scaffold(
      backgroundColor: _bg,
      body: RefreshIndicator(
        color: _teal,
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            _buildAppBar(r),
            if (_isLoading)
              const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator(color: _teal)),
              )
            else
              SliverList(
                delegate: SliverChildListDelegate([
                  if (!_isValidCityId(widget.cityId))
                    _CityDetectingBanner(r: r),
                  SizedBox(height: r.isTablet ? 24 : 18),
                  if (_mustSee.length >= 3) ...[
                    _SectionHeader(
                      title: 'Görülmesi gerekenler',
                      icon: Icons.star_rounded,
                      subtitle: _mustSeeNearUser
                          ? 'Sana yakın, en yüksek puanlı yerler'
                          : (_scope == _Scope.turkey
                              ? 'Türkiye\'nin öne çıkan yerleri'
                              : 'Merkeze yakın, en yüksek puanlı yerler'),
                      r: r,
                    ),
                    SizedBox(height: r.isTablet ? 18 : 14),
                    _MustSeeRow(
                      coords: _mustSee,
                      visitCounts: _visitCounts,
                      onTap: _openCoordOnMap,
                      r: r,
                    ),
                  ],
                  if (_recentRoutes.isNotEmpty) ...[
                    SizedBox(height: r.sectionGap),
                    _SectionHeader(
                      title: 'Rotalar',
                      icon: Icons.route_rounded,
                      subtitle: 'En yeni ve en çok beğenilenler',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => RoutesPage(
                            routes: _recentRoutes,
                            cityId: _activeCityId,
                            scopeLabel: _scopeLabel,
                          ),
                        ),
                      ),
                      r: r,
                    ),
                    SizedBox(height: r.isTablet ? 18 : 14),
                    _RecentRoutesRow(
                      routes: _recentRoutes,
                      onTap: _openRouteOnMap,
                      r: r,
                    ),
                  ],
                  if (_topCoords.isNotEmpty) ...[
                    SizedBox(height: r.sectionGap),
                    _SectionHeader(
                      title: 'En çok ziyaret edilenler',
                      icon: Icons.emoji_events_rounded,
                      subtitle: 'Başkaları en çok nereye gitmiş?',
                      r: r,
                    ),
                    SizedBox(height: r.isTablet ? 18 : 14),
                    _HorizontalCoordsRow(
                      coords: _topCoords,
                      onTap: _openCoordOnMap,
                      r: r,
                    ),
                  ],
                  if (_topCoordsRecent.length >= _minSectionItems) ...[
                    SizedBox(height: r.sectionGap),
                    _SectionHeader(
                      title: 'Bu hafta popüler',
                      icon: Icons.local_fire_department_rounded,
                      r: r,
                    ),
                    SizedBox(height: r.isTablet ? 18 : 14),
                    _HorizontalCoordsRow(
                      coords: _topCoordsRecent,
                      onTap: _openCoordOnMap,
                      accentColor: const Color(0xFFFF6B35),
                      r: r,
                    ),
                  ],
                  if (_leaderboard.isNotEmpty) ...[
                    SizedBox(height: r.sectionGap),
                    _SectionHeader(
                      title: 'En çok gezenler',
                      icon: Icons.military_tech_rounded,
                      subtitle: _scope == _Scope.turkey
                          ? 'Türkiye geneli sıralama'
                          : '$_scopeLabel sıralaması',
                      r: r,
                    ),
                    SizedBox(height: r.isTablet ? 18 : 14),
                    _LeaderboardList(
                      users: _leaderboard,
                      onTap: _openUserProfile,
                      r: r,
                    ),
                  ],
                  SizedBox(height: r.isTablet ? 48 : 36),
                ]),
              ),
          ],
        ),
      ),
    );
  }

  // ── AppBar ────────────────────────────────────────────────────────────────

  SliverAppBar _buildAppBar(_R r) {
    return SliverAppBar(
      expandedHeight: r.appBarExpandedHeight,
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
            child: Stack(
              children: [
                // ── RouteApp başlık + scope pill'ler ──────────────────
                Padding(
                  padding: r.appBarPadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        'Rotala',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: r.fontAppTitle,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.8,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Keşfet · Gez · Paylaş',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.82),
                          fontSize: r.fontSubtitle,
                          fontWeight: FontWeight.w400,
                          letterSpacing: 0.2,
                        ),
                      ),
                      SizedBox(height: r.isTablet ? 16 : 12),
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
                            r: r,
                          ),
                          SizedBox(width: r.isTablet ? 10 : 8),
                          _ScopePill(
                            label: 'Türkiye',
                            icon: Icons.public_rounded,
                            active: _scope == _Scope.turkey,
                            onTap: () => _onScopeTap(_Scope.turkey),
                            r: r,
                          ),
                          SizedBox(width: r.isTablet ? 10 : 8),
                          _ScopePill(
                            label: _scope == _Scope.otherCity &&
                                    _selectedCityName.isNotEmpty
                                ? _selectedCityName
                                : 'Şehir Seç',
                            icon: Icons.location_city_rounded,
                            active: _scope == _Scope.otherCity,
                            onTap: () => _onScopeTap(_Scope.otherCity),
                            showChevron: true,
                            r: r,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // ── Notification Bell — sağ üst ───────────────────────
                Positioned(
                  top: r.isTablet ? 10 : 8,
                  right: r.hPad,
                  child: GestureDetector(
                    onTap: _showNotifications,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // Bell button
                        Container(
                          width: r.isTablet ? 44 : 38,
                          height: r.isTablet ? 44 : 38,
                          decoration: BoxDecoration(
                            color: _unreadCount > 0
                                ? Colors.white.withOpacity(0.25)
                                : Colors.white.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.35),
                              width: 1,
                            ),
                          ),
                          child: Icon(
                            _unreadCount > 0
                                ? Icons.notifications_rounded
                                : Icons.notifications_outlined,
                            color: Colors.white,
                            size: r.isTablet ? 22 : 19,
                          ),
                        ),
                        // Kırmızı badge
                        if (_unreadCount > 0)
                          Positioned(
                            right: -4,
                            top: -4,
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE53935),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: _tealDark,
                                  width: 1.5,
                                ),
                              ),
                              constraints: const BoxConstraints(
                                minWidth: 18,
                                minHeight: 18,
                              ),
                              child: Text(
                                _unreadCount > 99
                                    ? '99+'
                                    : _unreadCount.toString(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Görülmesi gerekenler — fotoğraflı yatay şerit
// ─────────────────────────────────────────────────────────────────────────────

class _MustSeeRow extends StatelessWidget {
  final List<Map<String, dynamic>> coords;
  final Map<dynamic, int> visitCounts;
  final void Function(Map<String, dynamic>) onTap;
  final _R r;

  const _MustSeeRow({
    required this.coords,
    required this.visitCounts,
    required this.onTap,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    final width = r.isTablet ? 190.0 : 148.0;
    return SizedBox(
      height: r.isTablet ? 240 : 196,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: r.hPad),
        itemCount: coords.length,
        separatorBuilder: (_, __) => SizedBox(width: r.cardGap),
        itemBuilder: (_, i) {
          final c = coords[i];
          final visits = visitCounts[c['id']] ?? 0;
          final rating = _rating(c);
          final km = c['_km'] as double?;
          return GestureDetector(
            onTap: () => onTap(c),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: SizedBox(
                width: width,
                child: Stack(fit: StackFit.expand, children: [
                  CachedNetworkImage(
                    imageUrl: _thumbUrl(c['imageUrl'] as String? ?? ''),
                    fit: BoxFit.cover,
                    memCacheWidth: 480,
                    placeholder: (_, __) =>
                        const _CoordPlaceholder(color: _teal),
                    errorWidget: (_, __, ___) =>
                        const _CoordPlaceholder(color: _teal),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.transparent,
                          Colors.black.withOpacity(0.78),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.45, 1.0],
                      ),
                    ),
                  ),
                  if (rating > 0)
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.55),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.star_rounded,
                              color: Color(0xFFFFC83D), size: 14),
                          const SizedBox(width: 3),
                          Text(
                            rating.toStringAsFixed(1).replaceAll('.', ','),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ]),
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
                        Text(
                          c['name'] as String? ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: r.fontCard,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                            letterSpacing: -0.2,
                          ),
                        ),
                        if (visits > 0 || km != null) ...[
                          const SizedBox(height: 5),
                          Row(children: [
                            Icon(
                                visits > 0
                                    ? Icons.people_alt_rounded
                                    : Icons.near_me_rounded,
                                color: Colors.white70,
                                size: 12),
                            const SizedBox(width: 4),
                            Text(
                              [
                                if (km != null)
                                  km < 1
                                      ? '${(km * 1000).round()} m'
                                      : '${km.toStringAsFixed(km < 10 ? 1 : 0).replaceAll('.', ',')} km',
                                if (visits > 0) '$visits kişi gezdi',
                              ].join(' · '),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ]),
                        ],
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          );
        },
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
  final _R r;

  const _ScopePill({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
    required this.r,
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

    final hPad = r.isTablet ? 16.0 : 12.0;
    final vPad = r.isTablet ? 8.0 : 6.0;
    final iconSize = r.isTablet ? 15.0 : 13.0;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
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
            Icon(icon, size: iconSize, color: fgColor()),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: r.fontPill,
                fontWeight: FontWeight.w700,
                color: fgColor(),
              ),
            ),
            if (showChevron) ...[
              const SizedBox(width: 2),
              Icon(Icons.keyboard_arrow_down_rounded,
                  size: r.isTablet ? 16 : 14, color: fgColor()),
            ],
            if (disabled) ...[
              const SizedBox(width: 3),
              Icon(Icons.lock_rounded,
                  size: r.isTablet ? 12 : 10,
                  color: Colors.white.withOpacity(0.28)),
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
    final r = _R.of(context);
    final sheetWidth = r.isTablet ? r.w(0.55, max: 480) : double.infinity;

    return Center(
      child: SizedBox(
        width: sheetWidth,
        child: DraggableScrollableSheet(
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
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: r.hPad),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Şehir Seç',
                      style: TextStyle(
                        fontSize: r.isTablet ? 22 : 18,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: r.hPad),
                  child: TextField(
                    autofocus: true,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: 'Şehir ara...',
                      hintStyle:
                          TextStyle(color: _textMuted, fontSize: r.fontCard),
                      prefixIcon: Icon(Icons.search_rounded,
                          color: _textMuted, size: r.isTablet ? 22 : 20),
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
                      ? const Center(
                          child: CircularProgressIndicator(color: _teal))
                      : ListView.builder(
                          controller: scrollController,
                          padding: EdgeInsets.symmetric(horizontal: r.hPad - 4),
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
                                    size: r.isTablet ? 22 : 18),
                              ),
                              title: Text(
                                name,
                                style: TextStyle(
                                  fontWeight: isSelected
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: isSelected ? _teal : _textPrimary,
                                  fontSize: r.isTablet ? 17 : 15,
                                ),
                              ),
                              trailing: isSelected
                                  ? Icon(Icons.check_circle_rounded,
                                      color: _teal, size: r.isTablet ? 24 : 20)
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
  final VoidCallback? onTap;
  final _R r;

  const _SectionHeader({
    required this.title,
    required this.icon,
    required this.r,
    this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: r.hPad),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(r.isTablet ? 11 : 9),
              decoration: BoxDecoration(
                color: _tealLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: _teal, size: r.isTablet ? 22 : 18),
            ),
            SizedBox(width: r.isTablet ? 14 : 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: r.fontSection,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                      letterSpacing: -0.3,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: r.fontSectionSub,
                        color: _textMuted,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // Ok yalnızca dokununca bir yere gidiyorsa görünür.
            if (onTap != null)
              Icon(Icons.chevron_right_rounded,
                  color: _textMuted, size: r.isTablet ? 26 : 22),
          ],
        ),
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
  final _R r;

  const _RecentRoutesRow({
    required this.routes,
    required this.onTap,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    if (routes.isEmpty) {
      return const _EmptyState(message: 'Bu şehirde henüz rota oluşturulmamış');
    }
    return SizedBox(
      height: r.routeCardHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: r.hPad),
        itemCount: routes.length,
        separatorBuilder: (_, __) => SizedBox(width: r.cardGap),
        itemBuilder: (_, i) => _RouteCard(
          route: routes[i],
          index: i,
          onTap: () {
            final id = routes[i]['id'] as int?;
            if (id != null) onTap(id);
          },
          r: r,
        ),
      ),
    );
  }
}

class _RouteCard extends StatelessWidget {
  final Map<String, dynamic> route;
  final int index;
  final VoidCallback onTap;
  final _R r;

  const _RouteCard({
    required this.route,
    required this.index,
    required this.onTap,
    required this.r,
  });

  static const _gradients = [
    [Color(0xFF2BAE9A), Color(0xFF1E8C7E)],
    [Color(0xFF2196B0), Color(0xFF176080)],
    [Color(0xFF35AE62), Color(0xFF1E8C46)],
    [Color(0xFF2B7DAE), Color(0xFF1E5C8C)],
  ];

  @override
  Widget build(BuildContext context) {
    final name = routeDisplayName(route['route_name'] as String? ?? 'Rota');
    final coverImage = route['cover_image'] as String? ?? '';
    final hasImage = coverImage.isNotEmpty;
    final colors = _gradients[index % _gradients.length];

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: r.routeCardWidth,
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
              padding: EdgeInsets.all(r.isTablet ? 20 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: EdgeInsets.all(r.isTablet ? 9 : 7),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.22),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.route_rounded,
                        color: Colors.white, size: r.isTablet ? 22 : 18),
                  ),
                  const Spacer(),
                  Text(
                    name,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: r.fontCard,
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: r.isTablet ? 10 : 8),
                  Row(children: [
                    Icon(Icons.map_rounded,
                        color: Colors.white.withOpacity(0.72),
                        size: r.isTablet ? 13 : 11),
                    const SizedBox(width: 4),
                    Text(
                      'Haritada Gör',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.72),
                        fontSize: r.fontSmall,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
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
            end: Alignment.bottomRight,
          ),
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
  final _R r;

  const _HorizontalCoordsRow({
    required this.coords,
    required this.onTap,
    required this.r,
    this.accentColor = _teal,
  });

  @override
  Widget build(BuildContext context) {
    if (coords.isEmpty) return const _EmptyState(message: 'Henüz veri yok');
    return SizedBox(
      height: r.coordCardHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: r.hPad),
        itemCount: coords.length,
        separatorBuilder: (_, __) => SizedBox(width: r.cardGap),
        itemBuilder: (_, i) => _HorizontalCoordCard(
          coord: coords[i],
          rank: i + 1,
          accentColor: accentColor,
          onTap: () => onTap(coords[i]),
          r: r,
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
  final _R r;

  const _HorizontalCoordCard({
    required this.coord,
    required this.rank,
    required this.accentColor,
    required this.onTap,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    final imageUrl = coord['imageUrl'] as String? ?? '';
    final name = coord['name'] as String? ?? 'Bilinmeyen Yer';
    final visitCount = coord['visit_count'] as int? ?? 0;
    final hasImage = imageUrl.isNotEmpty;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: r.coordCardWidth,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.14),
              blurRadius: 16,
              offset: const Offset(0, 5),
            )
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
              left: r.isTablet ? 16 : 12,
              right: r.isTablet ? 16 : 12,
              bottom: r.isTablet ? 16 : 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: r.fontCard,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      height: 1.2,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: r.isTablet ? 8 : 6),
                  Row(children: [
                    Icon(Icons.people_alt_rounded,
                        color: Colors.white70, size: r.isTablet ? 14 : 12),
                    const SizedBox(width: 4),
                    Text(
                      '$visitCount ziyaret',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: r.fontSmall,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.map_rounded,
                              color: Colors.white, size: r.isTablet ? 13 : 11),
                          const SizedBox(width: 3),
                          Text(
                            'Aç',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: r.fontSmall,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ]),
                ],
              ),
            ),
            Positioned(
              top: r.isTablet ? 12 : 10,
              left: r.isTablet ? 12 : 10,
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
                    Icon(Icons.star_rounded,
                        color: Colors.white, size: r.isTablet ? 13 : 11),
                    const SizedBox(width: 3),
                  ],
                  Text(
                    '#$rank',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: r.isTablet ? 13 : 11,
                    ),
                  ),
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
            end: Alignment.bottomRight,
          ),
        ),
        child: const Center(
          child: Icon(Icons.place_rounded, color: Colors.white30, size: 48),
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Leaderboard
// ─────────────────────────────────────────────────────────────────────────────

class _LeaderboardList extends StatelessWidget {
  final List<Map<String, dynamic>> users;
  final void Function(String nickName) onTap;
  final _R r;

  const _LeaderboardList({
    required this.users,
    required this.onTap,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    if (users.isEmpty) return const _EmptyState(message: 'Henüz veri yok');
    return Container(
      margin: EdgeInsets.symmetric(horizontal: r.hPad),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.07),
            blurRadius: 18,
            offset: const Offset(0, 4),
          )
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
                r: r,
              ),
              if (i < users.length - 1)
                const Divider(
                  height: 1,
                  thickness: 1,
                  indent: 72,
                  endIndent: 20,
                  color: Color(0xFFF0EEE9),
                ),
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
  final _R r;

  const _LeaderboardTile({
    required this.rank,
    required this.user,
    required this.onTap,
    required this.r,
  });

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

    final vPad = r.isTablet ? 18.0 : 14.0;
    final hPad = r.isTablet ? 20.0 : 16.0;

    return InkWell(
      onTap: onTap,
      splashColor: _tealLight,
      highlightColor: _tealLight.withOpacity(0.5),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
        child: Row(children: [
          SizedBox(
            width: r.isTablet ? 38 : 32,
            child: rank <= 3
                ? Icon(_medalIcon, color: _medalColor, size: r.medalIconSize)
                : Text(
                    '$rank',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _textMuted,
                      fontWeight: FontWeight.w800,
                      fontSize: r.isTablet ? 17 : 15,
                    ),
                  ),
          ),
          SizedBox(width: r.isTablet ? 14 : 12),
          CircleAvatar(
            radius: r.avatarRadius,
            backgroundColor: _tealLight,
            backgroundImage: pfp.isNotEmpty ? NetworkImage(pfp) : null,
            child: pfp.isEmpty
                ? Icon(Icons.person_rounded,
                    color: _teal, size: r.isTablet ? 26 : 22)
                : null,
          ),
          SizedBox(width: r.isTablet ? 16 : 14),
          Expanded(
            child: Text(
              nick.isNotEmpty ? nick : 'Kullanıcı',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: r.fontLeaderNick,
                color: _textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: r.isTablet ? 14 : 11,
              vertical: r.isTablet ? 8 : 6,
            ),
            decoration: BoxDecoration(
              color: _tealLight,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.location_on_rounded,
                  color: _teal, size: r.isTablet ? 16 : 13),
              const SizedBox(width: 4),
              Text(
                '$visitCount',
                style: TextStyle(
                  color: _teal,
                  fontWeight: FontWeight.w800,
                  fontSize: r.fontLeaderCount,
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// City Detecting Banner
// ─────────────────────────────────────────────────────────────────────────────

class _CityDetectingBanner extends StatelessWidget {
  final _R r;
  const _CityDetectingBanner({required this.r});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.fromLTRB(r.hPad, 14, r.hPad, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: _tealLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _teal.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: _teal,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'Şehrin tespit ediliyor… Türkiye geneli gösteriliyor.',
            style: TextStyle(
              fontSize: r.fontSmall,
              color: _teal,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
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
          child: Text(
            message,
            style: const TextStyle(color: _textMuted, fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ),
      );
}
