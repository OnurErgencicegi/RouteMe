// 📁 lib/mainpage.dart

import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:routeappyeni/social/custom_header.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/map/fetch_coords.dart'
    show loadCityCoords, syncCityCoords;
import 'package:routeappyeni/map+directions/map/map.dart';
import 'package:routeappyeni/main.dart' show HomeScreen;
import 'package:routeappyeni/routes_page.dart';
import 'package:routeappyeni/must_see_page.dart';
import 'package:routeappyeni/theme/districts.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';

const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFFEAF7F5);
const _bg = Color(0xFFF4F6F8);
const _cardBg = Color(0xFFFFFFFF);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

enum _Scope { myCity, turkey, otherCity }

bool _isValidCityId(int? id) => id != null && id > 0;

/// Bir bölümün gösterilmesi için gereken en az kayıt. Daha azı boşluğu
/// vurguladığı için bölüm hiç çizilmez.
const int _minSectionItems = 2;

/// Sayfanın yuvarlak köşeli üst kenarı: kapağın üstüne binen pay ve köşe
/// (Buradaydım ve Rota oluştur sayfalarındaki köşeyle aynı).
const double _sheetLip = 24;

/// Açılışta beliren parçaların eğrisi.
const Curve _riseCurve = Cubic(0.2, 0.7, 0.2, 1);

/// Türkiye kapsamında "Görülmeye değer" için örnek alınan şehirler:
/// İstanbul, Antalya, İzmir, Nevşehir, Ankara, Muğla.
const List<int> _featuredCityIds = [34, 7, 35, 50, 6, 48];

/// Plaka koduna göre il adları (şehir kimliği plaka kodudur).
const List<String> _plateNames = [
  'Adana',
  'Adıyaman',
  'Afyonkarahisar',
  'Ağrı',
  'Amasya',
  'Ankara',
  'Antalya',
  'Artvin',
  'Aydın',
  'Balıkesir',
  'Bilecik',
  'Bingöl',
  'Bitlis',
  'Bolu',
  'Burdur',
  'Bursa',
  'Çanakkale',
  'Çankırı',
  'Çorum',
  'Denizli',
  'Diyarbakır',
  'Edirne',
  'Elazığ',
  'Erzincan',
  'Erzurum',
  'Eskişehir',
  'Gaziantep',
  'Giresun',
  'Gümüşhane',
  'Hakkâri',
  'Hatay',
  'Isparta',
  'Mersin',
  'İstanbul',
  'İzmir',
  'Kars',
  'Kastamonu',
  'Kayseri',
  'Kırklareli',
  'Kırşehir',
  'Kocaeli',
  'Konya',
  'Kütahya',
  'Malatya',
  'Manisa',
  'Kahramanmaraş',
  'Mardin',
  'Muğla',
  'Muş',
  'Nevşehir',
  'Niğde',
  'Ordu',
  'Rize',
  'Sakarya',
  'Samsun',
  'Siirt',
  'Sinop',
  'Sivas',
  'Tekirdağ',
  'Tokat',
  'Trabzon',
  'Tunceli',
  'Şanlıurfa',
  'Uşak',
  'Van',
  'Yozgat',
  'Zonguldak',
  'Aksaray',
  'Bayburt',
  'Karaman',
  'Kırıkkale',
  'Batman',
  'Şırnak',
  'Bartın',
  'Ardahan',
  'Iğdır',
  'Yalova',
  'Karabük',
  'Kilis',
  'Osmaniye',
  'Düzce',
];

/// Plaka koduna göre il adı (harita ekranı da kullanır).
String? cityDisplayName(int? id) => _plateName(id);

String? _plateName(int? id) =>
    (id != null && id >= 1 && id <= _plateNames.length)
        ? _plateNames[id - 1]
        : null;

/// Verideki tür kimliklerinden yalnızca adı güvenilir olanlar. Listede
/// olmayan türde etiket gösterilmez (yanlış etiket, etiketsizlikten kötüdür).
const Map<int, String> _typeLabels = {
  1: 'Müze',
  7: 'Tarihi alan',
  8: 'Antik kent',
  9: 'İbadethane',
  10: 'Meydan',
  11: 'Park',
  18: 'Plaj',
  25: 'Mağara',
  27: 'Anıt',
  28: 'Anıt',
  39: 'Seyir noktası',
};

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

class _MainPageContentState extends State<_MainPageContent>
    with SingleTickerProviderStateMixin {
  final ApiProvider _api = ApiProvider();
  final ScrollController _scroll = ScrollController();

  /// Açılış: şehir adı ve fotoğraf satırı belirir, sayfa yerine oturur.
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );
  bool _introStarted = false;
  late final Animation<double> _sheetIn = CurvedAnimation(
      parent: _intro, curve: const Interval(0, 0.7, curve: _riseCurve));
  late final Animation<double> _nameIn = CurvedAnimation(
      parent: _intro, curve: const Interval(0.12, 0.82, curve: _riseCurve));
  late final Animation<double> _captionIn = CurvedAnimation(
      parent: _intro, curve: const Interval(0.3, 1, curve: _riseCurve));

  /// Şehir seçme sayfasının listesi; ilk açılışta bir kez indirilir.
  List<Map<String, dynamic>>? _cities;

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

  /// İlçe adı → o ilçedeki fotoğraflı görülmesi gereken yerler (çoktan aza).
  Map<String, List<Map<String, dynamic>>> _districtMustSee = {};
  List<Map<String, dynamic>> _coverPool = [];
  int _coverIndex = 0;

  // ── Notification ──────────────────────────────────────────────────────────
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    _fetchUnreadCount();
    _initPermissionAndLoad();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_introStarted) return;
    _introStarted = true;
    // Cihazda hareket azaltma açıksa açılış hareketi yapılmaz.
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.value = 1;
    } else {
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _scroll.dispose();
    super.dispose();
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

  /// Başlıkta görünen ad: kapsamın gerçek adı.
  String get _scopeTitle {
    switch (_scope) {
      case _Scope.myCity:
        return _plateName(widget.cityId) ?? 'Şehrim';
      case _Scope.turkey:
        return 'Türkiye';
      case _Scope.otherCity:
        return _selectedCityName.isNotEmpty ? _selectedCityName : 'Şehir';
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
  Future<void> _loadMustSee({bool sync = true}) async {
    final cityId = _activeCityId;
    final single = _isValidCityId(cityId);
    // Sunucuya yeni mekân eklendiyse indir ve listeyi bir kez daha kur.
    if (sync && single) {
      syncCityCoords(cityId!).then((changed) {
        if (changed && mounted && _activeCityId == cityId) {
          _loadMustSee(sync: false);
        }
      });
    }
    final ids = single ? [cityId!] : _featuredCityIds;
    final perCity = single ? 12 : 3;
    final seed = DateTime.now().difference(DateTime(2024)).inDays;
    final picked = <Map<String, dynamic>>[];
    var nearUser = false;
    // Kapak için: tek şehirde o şehrin tüm işaretli yerleri, Türkiye'de
    // seçkiye giren yerler.
    final coverSource = <Map<String, dynamic>>[];
    final byDistrict = <String, List<Map<String, dynamic>>>{};
    Position? userPos;
    if (single && _locationPermissionGranted) {
      try {
        userPos = await Geolocator.getLastKnownPosition();
      } catch (_) {}
    }
    try {
      for (final id in ids) {
        final all = await loadCityCoords(id);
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
        if (single) {
          coverSource.addAll(curated);
          final names = <String>{};
          for (final c in curated) {
            if (!names.add(_nameKey(c))) continue;
            final d = nearestDistrict(id, (c['latitude'] as num).toDouble(),
                (c['longitude'] as num).toDouble());
            if (d != null) byDistrict.putIfAbsent(d.name, () => []).add(c);
          }
        }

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
            // Türkiye görünümünde kapaktaki yerin hangi şehirde olduğu.
            '_cityId': id,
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
        coverSource.addAll(picked);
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
        final entries = byDistrict.entries.toList()
          ..sort((a, b) => b.value.length.compareTo(a.value.length));
        _districtMustSee = {for (final e in entries) e.key: e.value};
        // Yeni yerler indirilip liste yeniden kurulunca (sync: false) kapak
        // birkaç saniye sonra başka fotoğrafa atlamasın: eskisi duruyorsa kalır.
        final prevId = sync || _coverPool.isEmpty
            ? null
            : _coverPool[_coverIndex % _coverPool.length]['id'];
        _coverPool = _buildCoverPool(coverSource);
        final kept = prevId == null
            ? -1
            : _coverPool.indexWhere((c) => c['id'] == prevId);
        // Her açılışta ve yenilemede havuzdan bir fotoğraf seçilir.
        _coverIndex =
            kept >= 0 ? kept : Random().nextInt(max(1, _coverPool.length));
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

  /// "Şehrim" seçilemiyorsa nedenini söyler (bugünkü uyarılar). İzin verilir
  /// ve şehir bulunursa ana sayfa Şehrim'e geçer ve [onReady] çağrılır.
  void _explainMyCity({VoidCallback? onReady}) {
    if (!_locationPermissionGranted) {
      _showSnackbar(
        '📍 "Şehrim" için GPS konum iznini aktif etmelisiniz.',
        actionLabel: 'İzin Ver',
        onAction: () async {
          await _requestLocationPermission();
          if (!mounted || !_myCityEnabled) return;
          if (_scroll.hasClients) _scroll.jumpTo(0);
          onReady?.call();
        },
      );
      return;
    }
    _showSnackbar(
        'Şehriniz tespit edilemedi. Konum servisinin açık olduğundan emin olun.');
  }

  /// Şehir seçme sayfasında yapılan seçim: ana sayfa o yere göre yenilenir
  /// ve en üste döner.
  void _selectScope(_Scope scope, {int? cityId, String? cityName}) {
    if (scope == _Scope.myCity && !_myCityEnabled) {
      _explainMyCity();
      return;
    }
    if (_scroll.hasClients) _scroll.jumpTo(0);
    final same = _scope == scope &&
        (scope != _Scope.otherCity || _selectedCityId == cityId);
    if (same) return;
    setState(() {
      _scope = scope;
      if (scope == _Scope.otherCity) {
        _selectedCityId = cityId;
        _selectedCityName = cityName ?? '';
      }
    });
    _load();
  }

  Future<List<Map<String, dynamic>>> _fetchCities() async {
    if (_cities != null) return _cities!;
    try {
      final resp = await Supabase.instance.client
          .from('cities')
          .select('id, name')
          .order('name');
      final list = List<Map<String, dynamic>>.from(resp);
      if (list.isNotEmpty) _cities = list;
      return list;
    } catch (e) {
      debugPrint('❌ cities fetch error: $e');
      return [];
    }
  }

  /// "Şehir seç" düğmesi: alttan gelen tam sayfa.
  void _openCityPicker() {
    Navigator.of(context).push(_CityPickerRoute(
      page: _CityPickerPage(
        cities: _fetchCities(),
        scope: _scope,
        selectedCityId: _selectedCityId,
        myCityName: _plateName(widget.cityId) ?? '',
        myCityEnabled: _myCityEnabled,
        myCityHint: _locationPermissionGranted
            ? 'Şehrin tespit ediliyor…'
            : 'Konum izni gerekli',
        onPick: _selectScope,
        onMyCityUnavailable: (close) => _explainMyCity(onReady: close),
      ),
    ));
  }

  /// [among]: yerin içinden seçildiği liste. Verilirse açılan sayfada yana
  /// kaydırarak listedeki diğer yerlere geçilir.
  void _openCoordOnMap(Map<String, dynamic> coord,
      {List<Map<String, dynamic>>? among}) {
    Map<String, dynamic> pack(Map<String, dynamic> c) => {
          'id': c['id'],
          'latitude': (c['latitude'] as num).toDouble(),
          'longitude': (c['longitude'] as num).toDouble(),
          'type_id': c['type_id'] ?? 1,
          'imageUrl': _thumbUrl((c['imageUrl'] ?? '').toString()),
          'name': c['name'] ?? '',
        };
    final list = among
        ?.where((c) => c['latitude'] is num && c['longitude'] is num)
        .map(pack)
        .toList();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MapScreen(
          singleCoordData: pack(coord),
          singleCoordList: (list != null && list.length > 1) ? list : null,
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

  /// Görülmesi gerekenlerin ilçelere ayrılmış tam listesini açar.
  void _openMustSeePage() {
    final cityId = _activeCityId;
    if (cityId == null || _districtMustSee.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MustSeePage(
          cityId: cityId,
          cityName: _scopeTitle,
          byDistrict: _districtMustSee,
          onOpenPlace: (p, among) => _openCoordOnMap(p, among: among),
          thumb: _thumbUrl,
        ),
      ),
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
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            _buildAppBar(r),
            // Uygulamayla gelen liste hazırsa sunucu beklenmez; diğer bölümler
            // geldikçe eklenir.
            if (_isLoading && _mustSee.length < 3)
              const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator(color: _teal)),
              )
            else
              SliverList(
                // Sayfanın yuvarlak köşeli üst kenarı kapakta çizilir; içerik
                // açılışta onunla birlikte aşağıdan yerine oturur.
                delegate: SliverChildListDelegate([
                  if (!_isValidCityId(widget.cityId)) ...[
                    _CityDetectingBanner(r: r),
                    const SizedBox(height: 24),
                  ],
                  // Telefonda boşluk kapaktaki 24'lük kenarın içinde.
                  if (r.isTablet) const SizedBox(height: 6),
                  if (_mustSee.length >= 3) ...[
                    _SectionHeader(
                      title: 'Görülmeye değer',
                      icon: Icons.star_rounded,
                      // İlçe verisi olan şehirde başlık tam listeyi açar.
                      onTap: _districtMustSee.isEmpty ? null : _openMustSeePage,
                      r: r,
                    ),
                    SizedBox(height: r.isTablet ? 18 : 14),
                    _MustSeeRow(
                      coords: _mustSee,
                      visitCounts: _visitCounts,
                      onTap: (c) => _openCoordOnMap(c, among: _mustSee),
                      r: r,
                    ),
                  ],
                  if (_recentRoutes.isNotEmpty) ...[
                    SizedBox(height: r.sectionGap),
                    _SectionHeader(
                      title: 'Rotalar',
                      icon: Icons.route_rounded,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => RoutesPage(
                            routes: _recentRoutes,
                            cityId: _activeCityId,
                            scopeLabel: _scopeLabel,
                            onCreateRoute: () =>
                                HomeScreen.selectTab(this.context, 2),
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
                      r: r,
                    ),
                    SizedBox(height: r.isTablet ? 18 : 14),
                    _HorizontalCoordsRow(
                      coords: _topCoords,
                      onTap: (c) => _openCoordOnMap(c, among: _topCoords),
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
                      onTap: (c) => _openCoordOnMap(c, among: _topCoordsRecent),
                      accentColor: const Color(0xFFFF6B35),
                      r: r,
                    ),
                  ],
                  if (_leaderboard.isNotEmpty) ...[
                    SizedBox(height: r.sectionGap),
                    _SectionHeader(
                      title: 'En çok gezenler',
                      icon: Icons.military_tech_rounded,
                      r: r,
                    ),
                    SizedBox(height: r.isTablet ? 18 : 14),
                    _LeaderboardList(
                      users: _leaderboard,
                      onTap: _openUserProfile,
                      r: r,
                    ),
                  ],
                  SizedBox(
                      height: (r.isTablet ? 48 : 36) +
                          MediaQuery.paddingOf(context).bottom),
                ].map((w) => _Rise(anim: _sheetIn, child: w)).toList()),
              ),
          ],
        ),
      ),
    );
  }

  // ── AppBar ────────────────────────────────────────────────────────────────

  /// Kapak fotoğrafı adayları: yalnızca en üst puan basamağındaki işaretli
  /// yerler (şehrin simgeleri). En üst basamakta üçten az yer varsa bir alt
  /// basamak da eklenir. Aynı adlı kayıtlar teke indirilir.
  List<Map<String, dynamic>> _buildCoverPool(List<Map<String, dynamic>> c) {
    if (c.isEmpty) return [];
    final sorted = [...c]..sort((a, b) => _rating(b).compareTo(_rating(a)));
    final top = _rating(sorted.first);
    final seen = <String>{};
    final pool = <Map<String, dynamic>>[];
    for (final limit in [top, top - 0.5]) {
      for (final x in sorted) {
        // Aynı yerin farklı adlı kayıtları aynı fotoğrafı taşır; onlar da
        // teke iner.
        if (_rating(x) >= limit &&
            !seen.contains(_nameKey(x)) &&
            seen.add((x['imageUrl'] as String?) ?? '')) {
          seen.add(_nameKey(x));
          pool.add(x);
        }
      }
      if (pool.length >= 3) break;
    }
    return pool;
  }

  Map<String, dynamic>? get _coverPlace =>
      _coverPool.isEmpty ? null : _coverPool[_coverIndex % _coverPool.length];

  /// Kapaktaki fotoğrafın altındaki satır: yerin adı ve nerede olduğu.
  /// Şehirde ilçe, Türkiye görünümünde şehir yazılır.
  String _coverCaption(Map<String, dynamic> cover) {
    final name = (cover['name'] as String? ?? '').trim();
    String? where;
    if (_scope == _Scope.turkey) {
      where = _plateName(cover['_cityId'] as int?);
    } else {
      final cityId = _activeCityId;
      final lat = cover['latitude'], lon = cover['longitude'];
      if (_isValidCityId(cityId) && lat is num && lon is num) {
        where =
            nearestDistrict(cityId!, lat.toDouble(), lon.toDouble())?.name;
      }
    }
    return (where == null || where.isEmpty) ? name : '$name · $where';
  }

  SliverAppBar _buildAppBar(_R r) {
    const toolbar = 48.0;
    // Kapağın görünen boyu 268; sayfanın yuvarlak kenarı kapağın altına 24
    // biner, yani fotoğraf o köşelerin arkasında da vardır.
    const expanded = 268.0 + _sheetLip;
    final cover = _coverPlace;
    final coverUrl = cover == null
        ? ''
        : _thumbUrl(cover['imageUrl'] as String? ?? '', width: 1080);
    final hasCaption = cover != null && coverUrl.isNotEmpty;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return SliverAppBar(
      pinned: true,
      stretch: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      toolbarHeight: toolbar,
      expandedHeight: expanded,
      flexibleSpace: LayoutBuilder(
        builder: (context, cons) {
          final top = MediaQuery.paddingOf(context).top;
          final full = top + expanded;
          final range = expanded - toolbar;
          // Kaydırılan miktar: 0 = tam açık.
          final shrink = (full - cons.maxHeight).clamp(0.0, range);
          // Önce yazı kaybolur (150'de); üst şerit en son, sayfanın kenarı
          // şeride vardığında gelir.
          final fade = (1 - shrink / 150).clamp(0.0, 1.0);
          final bar = ((shrink - (range - 58)) / 36).clamp(0.0, 1.0);
          final onPhoto = bar < 0.5;
          final coverH = max(full, cons.maxHeight);
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness:
                  onPhoto ? Brightness.light : Brightness.dark,
              statusBarBrightness: onPhoto ? Brightness.dark : Brightness.light,
            ),
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Kapak: fotoğraf kendi renginde; üstte hafif koyuluk,
                  // teal yalnızca altta yazının arkasında.
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: coverH,
                    child: Opacity(
                      opacity: 1 - bar,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          // Fotoğraf yoksa bugünkü teal zemin
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [_teal, Color(0xFF14665C)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                            ),
                          ),
                          if (coverUrl.isNotEmpty)
                            // Fotoğraf sayfadan yavaş kayar.
                            Positioned(
                              top: -shrink * 0.22,
                              left: 0,
                              right: 0,
                              height: coverH,
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 900),
                                layoutBuilder: (current, previous) => Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    ...previous,
                                    if (current != null) current,
                                  ],
                                ),
                                child: _BreathingPhoto(
                                  key: ValueKey(coverUrl),
                                  url: coverUrl,
                                  still: reduceMotion || bar >= 1,
                                ),
                              ),
                            ),
                          const _CoverTint(),
                        ],
                      ),
                    ),
                  ),
                  // Büyük şehir adı, altında fotoğraftaki yer. Alt kenarı
                  // sayfanın kenarından 16 yukarıda; fotoğraftan biraz hızlı
                  // kayar ve sayfanın altına girer.
                  if (fade > 0)
                    Positioned(
                      left: r.hPad,
                      right: r.hPad,
                      bottom: _sheetLip +
                          16 -
                          shrink * 0.7 -
                          (hasCaption ? _captionTapPad : 0),
                      child: IgnorePointer(
                        ignoring: fade < 0.5,
                        child: Opacity(
                          opacity: fade,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _Rise(
                                anim: _nameIn,
                                from: 10,
                                fade: true,
                                // Uzun şehir adı sığmazsa küçülür.
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    _scopeTitle,
                                    maxLines: 1,
                                    softWrap: false,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 42,
                                      height: 46 / 42,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -1.6,
                                      shadows: [
                                        Shadow(
                                          color: Color(0x7304322C),
                                          offset: Offset(0, 2),
                                          blurRadius: 16,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              if (cover != null && hasCaption)
                                _Rise(
                                  anim: _captionIn,
                                  from: 10,
                                  fade: true,
                                  child: _CoverCaption(
                                    text: _coverCaption(cover),
                                    onTap: () => _openCoordOnMap(cover),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  // Sayfanın yuvarlak köşeli üst kenarı. Şerit gelirken köşe
                  // düzleşir ve gölge kaybolur.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: _sheetLip,
                    child: _Rise(
                      anim: _sheetIn,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: _bg,
                          borderRadius: BorderRadius.vertical(
                              top: Radius.circular(_sheetLip * (1 - bar))),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF043C35)
                                  .withOpacity(0.2 * (1 - bar)),
                              offset: const Offset(0, -10),
                              blurRadius: 22,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Kaydırınca gelen şeridin zemini: bulanık cam, alt çizgi.
                  if (bar > 0)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: top + toolbar,
                      child: ClipRect(
                        child: BackdropFilter(
                          filter: ImageFilter.blur(
                              sigmaX: 22 * bar, sigmaY: 22 * bar),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: _bg.withOpacity(0.8 * bar),
                              border: Border(
                                bottom: BorderSide(
                                    color:
                                        Colors.black.withOpacity(0.08 * bar)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Şeritte solda şehir adı; sağda iki hâlde de aynı yerde
                  // duran "Şehir seç" ve zil.
                  Positioned(
                    top: top + 2,
                    left: 17,
                    right: 17,
                    height: 44,
                    child: Row(
                      children: [
                        Expanded(
                          child: IgnorePointer(
                            child: Opacity(
                              opacity: bar,
                              child: Row(
                                children: [
                                  const Icon(Icons.location_on_rounded,
                                      size: 18, color: _teal),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      _scopeTitle,
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: _textPrimary,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.1,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _TopButton(
                          glass: 1 - bar,
                          icon: Icons.location_city_rounded,
                          label: 'Şehir seç',
                          onTap: _openCityPicker,
                        ),
                        const SizedBox(width: 10),
                        _TopButton(
                          glass: 1 - bar,
                          icon: _unreadCount > 0
                              ? Icons.notifications_rounded
                              : Icons.notifications_none_rounded,
                          badge: _unreadCount,
                          onTap: _showNotifications,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Kapak parçaları
// ─────────────────────────────────────────────────────────────────────────────

/// Fotoğraf satırının dokunma alanını 44'e tamamlamak için altına eklenen pay.
const double _captionTapPad = 18;

/// Kapağın perdesi: üstte hafif koyuluk (durum çubuğu ve düğmeler okunsun),
/// ortada perde yok, altta yazının arkasında teal.
class _CoverTint extends StatelessWidget {
  const _CoverTint();

  @override
  Widget build(BuildContext context) => const Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x5C062834), Color(0x00062834)],
                stops: [0, 0.26],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x000E6E62),
                  Color(0x8F0E6E62),
                  Color(0xED0D685D),
                  Color(0xFF0E6E62),
                ],
                stops: [0.41, 0.57, 0.74, 0.91],
              ),
            ),
          ),
        ],
      );
}

/// Kapak fotoğrafı: çok yavaş yaklaşıp uzaklaşır (26 sn'de 1,0 → 1,1).
/// [still] ise durur: cihazda hareket azaltma açıkken ya da kapak örtülünce.
class _BreathingPhoto extends StatefulWidget {
  final String url;
  final bool still;

  const _BreathingPhoto({super.key, required this.url, required this.still});

  @override
  State<_BreathingPhoto> createState() => _BreathingPhotoState();
}

class _BreathingPhotoState extends State<_BreathingPhoto>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 26),
  );
  late final Animation<double> _scale = Tween(begin: 1.0, end: 1.1)
      .animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_BreathingPhoto old) {
    super.didUpdateWidget(old);
    if (old.still != widget.still) _sync();
  }

  void _sync() {
    if (widget.still) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: ScaleTransition(
          scale: _scale,
          alignment: const Alignment(0.24, -0.24),
          child: CachedNetworkImage(
            imageUrl: widget.url,
            fit: BoxFit.cover,
            alignment: const Alignment(0, -0.2),
            memCacheWidth: 1080,
            fadeInDuration: const Duration(milliseconds: 350),
            placeholder: (_, __) => const SizedBox.shrink(),
            errorWidget: (_, __, ___) => const SizedBox.shrink(),
          ),
        ),
      );
}

/// Büyük şehir adının altındaki satır: kamera, "yer · ilçe", ok. Basınca o
/// yer açılır. Dokunma alanı alttaki payla 44 yüksekliğindedir.
class _CoverCaption extends StatelessWidget {
  final String text;
  final VoidCallback onTap;

  const _CoverCaption({required this.text, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _Pressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(top: 4, bottom: _captionTapPad),
        child: SizedBox(
          height: 22,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.photo_camera_rounded,
                  size: 15, color: Colors.white.withOpacity(0.9)),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.9),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 1),
              Icon(Icons.chevron_right_rounded,
                  size: 17, color: Colors.white.withOpacity(0.72)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sağ üstteki düğme ("Şehir seç" ya da zil). [glass] 1 iken fotoğrafın
/// üstünde camdır, 0 iken kaydırılmış şeritte beyazdır.
class _TopButton extends StatelessWidget {
  final IconData icon;
  final String? label;
  final int badge;
  final double glass;
  final VoidCallback onTap;

  const _TopButton({
    required this.icon,
    required this.glass,
    required this.onTap,
    this.label,
    this.badge = 0,
  });

  @override
  Widget build(BuildContext context) {
    final fg = Color.lerp(_textPrimary, Colors.white, glass)!;
    final shadow = 1 - glass;
    Widget surface = Container(
      height: 44,
      width: label == null ? 44 : null,
      padding: label == null ? null : const EdgeInsets.fromLTRB(13, 0, 16, 0),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Color.lerp(Colors.white, Colors.white.withOpacity(0.17), glass),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withOpacity(0.4 * glass)),
      ),
      child: label == null
          ? Icon(icon, size: 21, color: fg)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon,
                    size: 19, color: Color.lerp(_teal, Colors.white, glass)),
                const SizedBox(width: 7),
                Text(
                  label!,
                  maxLines: 1,
                  style: TextStyle(
                    color: fg,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.1,
                  ),
                ),
              ],
            ),
    );
    if (glass > 0) {
      surface = ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: surface,
        ),
      );
    }
    surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: shadow <= 0
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF12201E).withOpacity(0.06 * shadow),
                  offset: const Offset(0, 1),
                  blurRadius: 1,
                ),
                BoxShadow(
                  color: const Color(0xFF12201E).withOpacity(0.06 * shadow),
                  offset: const Offset(0, 4),
                  blurRadius: 11,
                ),
              ],
      ),
      child: surface,
    );
    return _Pressable(
      onTap: onTap,
      child: badge <= 0
          ? surface
          : Stack(
              clipBehavior: Clip.none,
              children: [
                surface,
                // Okunmamış bildirim sayısı
                Positioned(
                  right: -3,
                  top: -3,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                      color: Color(0xFFE53935),
                      shape: BoxShape.circle,
                    ),
                    constraints:
                        const BoxConstraints(minWidth: 18, minHeight: 18),
                    child: Text(
                      badge > 99 ? '99+' : badge.toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Açılışta aşağıdan yerine oturan parça ([from] kadar aşağıdan başlar).
/// [fade] ise aynı anda belirir.
class _Rise extends StatelessWidget {
  final Animation<double> anim;
  final double from;
  final bool fade;
  final Widget child;

  const _Rise({
    required this.anim,
    required this.child,
    this.from = 16,
    this.fade = false,
  });

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: anim,
        child: child,
        builder: (_, c) {
          final v = anim.value;
          final moved = Transform.translate(
              offset: Offset(0, from * (1 - v)), child: c);
          return fade ? Opacity(opacity: v.clamp(0.0, 1.0), child: moved) : moved;
        },
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Görülmeye değer — fotoğraflı yatay şerit
// ─────────────────────────────────────────────────────────────────────────────

class _MustSeeRow extends StatelessWidget {
  final List<Map<String, dynamic>> coords;
  final Map<dynamic, int> visitCounts;
  final void Function(Map<String, dynamic>) onTap;
  final _R r;

  const _MustSeeRow({
    super.key,
    required this.coords,
    required this.visitCounts,
    required this.onTap,
    required this.r,
  });

  @override
  Widget build(BuildContext context) {
    final width = r.isTablet ? 200.0 : 164.0;
    return SizedBox(
      height: r.isTablet ? 260 : 216,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: r.hPad),
        itemCount: coords.length,
        separatorBuilder: (_, __) => SizedBox(width: r.cardGap),
        itemBuilder: (_, i) {
          final c = coords[i];
          final visits = visitCounts[c['id']] ?? 0;
          final km = c['_km'] as double?;
          final type = _typeLabels[c['type_id']];
          return _Pressable(
            onTap: () => onTap(c),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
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
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (type != null) ...[
                          Text(
                            type.toUpperCase(),
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.85),
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 3),
                        ],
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
// Şehir seçme sayfası
// ─────────────────────────────────────────────────────────────────────────────

/// Çizimdeki gri yazı ve arama kutusunun soluk rengi.
const _pickMuted = Color(0xFF7C8884);
const _pickHint = Color(0xFF98A39F);
const _pickLine = Color(0x1212201E);

/// "Şehir seç" düğmesinin açtığı sayfa: alttan gelir, alttaki menüyü de örter.
class _CityPickerRoute extends PageRouteBuilder<void> {
  _CityPickerRoute({required Widget page})
      : super(
          transitionDuration: const Duration(milliseconds: 340),
          reverseTransitionDuration: const Duration(milliseconds: 340),
          pageBuilder: (_, __, ___) => page,
          transitionsBuilder: (_, anim, __, child) => SlideTransition(
            position: Tween(begin: const Offset(0, 1), end: Offset.zero)
                .animate(CurvedAnimation(
                    parent: anim, curve: const Cubic(0.2, 0.8, 0.2, 1))),
            child: child,
          ),
        );
}

class _CityPickerPage extends StatefulWidget {
  final Future<List<Map<String, dynamic>>> cities;
  final _Scope scope;
  final int? selectedCityId;
  final String myCityName;
  final bool myCityEnabled;

  /// Şehrim seçilemezken adın altında yazan: izin yok ya da şehir aranıyor.
  final String myCityHint;
  final void Function(_Scope scope, {int? cityId, String? cityName}) onPick;

  /// Şehrim seçilemiyorken basılınca: uyarıyı gösterir; izin gelirse sayfayı
  /// kapatmak için verilen işlevi çağırır.
  final void Function(VoidCallback close) onMyCityUnavailable;

  const _CityPickerPage({
    required this.cities,
    required this.scope,
    required this.selectedCityId,
    required this.myCityName,
    required this.myCityEnabled,
    required this.myCityHint,
    required this.onPick,
    required this.onMyCityUnavailable,
  });

  @override
  State<_CityPickerPage> createState() => _CityPickerPageState();
}

class _CityPickerPageState extends State<_CityPickerPage> {
  late _Scope _scope = widget.scope;
  late int? _cityId =
      widget.scope == _Scope.otherCity ? widget.selectedCityId : null;
  String _query = '';
  bool _closing = false;

  /// Türkçe harfleri sadeleştirir: "istanbul" yazınca "İstanbul" bulunur.
  static String _fold(String s) {
    const from = 'İIıŞşĞğÜüÖöÇçÂâ';
    const to = 'iiissgguuooccaa';
    final b = StringBuffer();
    for (final ch in s.split('')) {
      final i = from.indexOf(ch);
      b.write(i >= 0 ? to[i] : ch.toLowerCase());
    }
    return b.toString();
  }

  /// A'dan Z'ye; arama varsa adı aramayla başlayanlar önce.
  List<Map<String, dynamic>> _filter(List<Map<String, dynamic>> all) {
    final q = _fold(_query.trim());
    final list =
        all.where((c) => _fold(c['name'] as String).contains(q)).toList();
    list.sort((a, b) {
      final x = _fold(a['name'] as String), y = _fold(b['name'] as String);
      if (q.isNotEmpty && x.startsWith(q) != y.startsWith(q)) {
        return x.startsWith(q) ? -1 : 1;
      }
      return x.compareTo(y);
    });
    return list;
  }

  void _close() {
    if (!mounted) return;
    // Klavye açıksa sayfayla birlikte aşağı kaymasın.
    FocusManager.instance.primaryFocus?.unfocus();
    if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop();
  }

  /// Satır işaretlenir, ana sayfa o yere göre yenilenir, sayfa kısa bir an
  /// sonra kapanır.
  void _pick(_Scope scope, {int? cityId, String? cityName}) {
    if (_closing) return;
    if (scope == _Scope.myCity && !widget.myCityEnabled) {
      widget.onMyCityUnavailable(_close);
      return;
    }
    _closing = true;
    FocusManager.instance.primaryFocus?.unfocus();
    HapticFeedback.selectionClick();
    setState(() {
      _scope = scope;
      _cityId = cityId;
    });
    widget.onPick(scope, cityId: cityId, cityName: cityName);
    Future.delayed(const Duration(milliseconds: 240), _close);
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: _bg,
        body: Stack(
          children: [
            // İçerik durum çubuğunun altında kalır.
            Positioned.fill(
              top: pad.top,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(16, 59, 16, pad.bottom + 24),
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'KEŞFET',
                              style: TextStyle(
                                color: _teal,
                                fontSize: 11.5,
                                height: 14 / 11.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 2.2,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Nereyi gezelim?',
                              style: TextStyle(
                                color: _textPrimary,
                                fontSize: 30,
                                height: 36 / 30,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -1,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      _PickCard(children: [
                        _ScopeRow(
                          icon: widget.myCityEnabled
                              ? Icons.home_rounded
                              : Icons.location_off_rounded,
                          title: 'Şehrim',
                          subtitle: widget.myCityEnabled
                              ? widget.myCityName
                              : widget.myCityHint,
                          selected: _scope == _Scope.myCity,
                          enabled: widget.myCityEnabled,
                          onTap: () => _pick(_Scope.myCity),
                        ),
                        _ScopeRow(
                          icon: Icons.public_rounded,
                          title: 'Türkiye',
                          subtitle: 'Bütün şehirler',
                          selected: _scope == _Scope.turkey,
                          onTap: () => _pick(_Scope.turkey),
                        ),
                      ]),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(4, 26, 4, 10),
                        child: Text(
                          'BAŞKA ŞEHİR',
                          style: TextStyle(
                            color: _pickMuted,
                            fontSize: 12,
                            height: 16 / 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.8,
                          ),
                        ),
                      ),
                      Container(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(23),
                          border: Border.all(color: _pickLine),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.search_rounded,
                                size: 20, color: _pickHint),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                // Klavye kendiliğinden açılmaz: liste önce
                                // görünür.
                                textInputAction: TextInputAction.search,
                                onChanged: (v) => setState(() => _query = v),
                                cursorColor: _teal,
                                style: const TextStyle(
                                    fontSize: 15, color: _textPrimary),
                                decoration: const InputDecoration.collapsed(
                                  hintText: 'Şehir ara',
                                  hintStyle:
                                      TextStyle(fontSize: 15, color: _pickHint),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      FutureBuilder<List<Map<String, dynamic>>>(
                        future: widget.cities,
                        builder: (_, snap) {
                          final all = snap.data ?? const [];
                          if (all.isEmpty) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 32),
                              child: Center(
                                child: CircularProgressIndicator(color: _teal),
                              ),
                            );
                          }
                          final list = _filter(all);
                          if (list.isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 24),
                              child: Center(
                                child: Text(
                                  '"${_query.trim()}" bulunamadı',
                                  style: const TextStyle(
                                      color: _pickMuted, fontSize: 14),
                                ),
                              ),
                            );
                          }
                          return _PickCard(children: [
                            for (final c in list)
                              _CityRow(
                                name: c['name'] as String,
                                selected: _scope == _Scope.otherCity &&
                                    _cityId == c['id'],
                                onTap: () => _pick(_Scope.otherCity,
                                    cityId: c['id'] as int,
                                    cityName: c['name'] as String),
                              ),
                          ]);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: pad.top + 2,
              right: 17,
              child: Semantics(
                button: true,
                label: 'Kapat',
                child: _Pressable(
                  onTap: _close,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x0F12201E),
                          offset: Offset(0, 1),
                          blurRadius: 1,
                        ),
                        BoxShadow(
                          color: Color(0x0F12201E),
                          offset: Offset(0, 4),
                          blurRadius: 11,
                        ),
                      ],
                    ),
                    child: const Icon(Icons.close_rounded,
                        size: 22, color: _textPrimary),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Beyaz, köşesi 20 kart; satırlar arasında ince çizgi.
class _PickCard extends StatelessWidget {
  final List<Widget> children;
  const _PickCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A12201E),
            offset: Offset(0, 1),
            blurRadius: 1,
          ),
          BoxShadow(
            color: Color(0x0D12201E),
            offset: Offset(0, 6),
            blurRadius: 16,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Material(
          color: Colors.white,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const Divider(height: 1, thickness: 1, color: _pickLine),
                children[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Seçili satırın sağındaki teal daire içinde beyaz tik.
class _PickTick extends StatelessWidget {
  final bool on;
  const _PickTick({required this.on});

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: on ? _teal : _teal.withOpacity(0),
        ),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: on ? 1 : 0,
          child: const Icon(Icons.check_rounded, size: 16, color: Colors.white),
        ),
      );
}

/// Şehrim ve Türkiye satırı: simge kutusu, ad, altında kısa yazı.
class _ScopeRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _ScopeRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: SizedBox(
          height: 72,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 16, 0),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: _tealLight,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, size: 22, color: _teal),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _textPrimary,
                          fontSize: 17,
                          height: 22 / 17,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _pickMuted,
                            fontSize: 14,
                            height: 19 / 14,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                _PickTick(on: selected),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Şehir listesindeki satır.
class _CityRow extends StatelessWidget {
  final String name;
  final bool selected;
  final VoidCallback onTap;

  const _CityRow({
    required this.name,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 54,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              _PickTick(on: selected),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Section Header
// ─────────────────────────────────────────────────────────────────────────────

/// Basınca hafifçe küçülen ve dokunuşta titreşim veren sarmalayıcı.
class _Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;

  const _Pressable({required this.child, this.onTap});

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _set(true),
      onTapCancel: () => _set(false),
      onTapUp: (_) => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _down ? 0.96 : 1,
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Bölüm başlığı: tek satır, ad ve (dokununca bir yere gidiyorsa) "Tümü".
class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  final VoidCallback? onTap;
  final _R r;

  const _SectionHeader({
    required this.title,
    required this.icon,
    required this.r,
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
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: r.fontSection + 5,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                  letterSpacing: -0.6,
                ),
              ),
            ),
            // Yalnızca dokununca bir yere gidiyorsa görünür: "Tümü ›"
            if (onTap != null)
              Container(
                padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                decoration: BoxDecoration(
                  color: _teal.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(
                    'Tümü',
                    style: TextStyle(
                      color: _teal,
                      fontSize: r.isTablet ? 15 : 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded,
                      color: _teal, size: r.isTablet ? 22 : 19),
                ]),
              ),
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
    return _CardStrip(
      height: r.routeCardHeight,
      r: r,
      itemCount: routes.length,
      itemBuilder: (_, i) => _RouteCard(
        route: routes[i],
        index: i,
        onTap: () {
          final id = routes[i]['id'] as int?;
          if (id != null) onTap(id);
        },
        r: r,
      ),
    );
  }
}

/// Yatay kart şeridi. Liste kendi sınırında keser; kartların gölgesi düz bir
/// çizgiyle kesilmesin diye liste üstte ve altta gölge kadar taşar. Yerleşim
/// değişmez: şeridin yüksekliği kartın yüksekliğidir.
class _CardStrip extends StatelessWidget {
  final double height;
  final _R r;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  const _CardStrip({
    required this.height,
    required this.r,
    required this.itemCount,
    required this.itemBuilder,
  });

  static const double _shadowTop = 14;
  static const double _shadowBottom = 30;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: -_shadowTop,
            bottom: -_shadowBottom,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.fromLTRB(
                  r.hPad, _shadowTop, r.hPad, _shadowBottom),
              itemCount: itemCount,
              separatorBuilder: (_, __) => SizedBox(width: r.cardGap),
              itemBuilder: itemBuilder,
            ),
          ),
        ],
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

    return _Pressable(
      onTap: onTap,
      child: Container(
        width: r.routeCardWidth,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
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
          borderRadius: BorderRadius.circular(12),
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
    return _CardStrip(
      height: r.coordCardHeight,
      r: r,
      itemCount: coords.length,
      itemBuilder: (_, i) => _HorizontalCoordCard(
        coord: coords[i],
        rank: i + 1,
        accentColor: accentColor,
        onTap: () => onTap(coords[i]),
        r: r,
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

    return _Pressable(
      onTap: onTap,
      child: Container(
        width: r.coordCardWidth,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.14),
              blurRadius: 16,
              offset: const Offset(0, 5),
            )
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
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
                  borderRadius: BorderRadius.circular(12),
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
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.07),
            blurRadius: 18,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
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
