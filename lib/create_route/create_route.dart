// lib/create_route/create_route_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:routeappyeni/create_route/location_selector.dart';
import 'package:routeappyeni/map+directions/directions_service/city_coords_helper.dart';
import 'package:routeappyeni/create_route/locations_permissions.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/directions_service/tomtom_city_resolver.dart';
import 'custom_app_bar.dart' show CityPill;
import 'send_request_to_api.dart';
import 'package:routeappyeni/main.dart' show HomeScreen;
import 'package:routeappyeni/map+directions/map/map.dart' show MapScreen;
import 'package:routeappyeni/map+directions/map/routeme_tile_layer.dart';
import 'package:routeappyeni/map+directions/map/current_location_layer.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);

const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);
const _amber = Color(0xFFE0A21B);
const _amberPale = Color(0xFFFFF4D9);
const _purple = Color(0xFF8B78D9);
const _purplePale = Color(0xFFEEEAFB);
const _orange = Color(0xFFE0875A);
const _orangePale = Color(0xFFFFEDE3);
const _ink = Color(0xFF12201E);
const _soft = Color(0xFF8A9693);
const _panel = Color(0xFFF7F9F8);

const _minStops = 3;
const _maxStops = 15;

// ─────────────────────────────────────────────────────────────────────────────

class CreateRouteScreen extends StatefulWidget {
  const CreateRouteScreen({super.key});

  @override
  State<CreateRouteScreen> createState() => _CreateRouteScreenState();
}

class _CreateRouteScreenState extends State<CreateRouteScreen> {
  final MapController _mapController = MapController();

  LatLng? _startMarkerPos;
  LatLng? _destinationMarkerPos;

  bool _showEndLocationSelector = false;

  int? startCoordId;
  int? destinationCoordId;
  int lastClicked = 0;
  int _selectedInputMethod = 2;
  int _selectedDestinationInputMethod = 0;
  bool _isDestinationSelectionEnabled = false;

  // ── Must Include ──────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _mustIncludePlaces = [];
  int _mustIncludeTab = 0;

  // ── Must See ──────────────────────────────────────────────────────────────
  bool _mustSeeOnly = false;
  bool _skipVisited = true;

  // ── GPS şehir uyum kontrolü ───────────────────────────────────────────────
  bool _locationMatchesCity = true;
  bool _cityResolvedFromGps = false;

  // ─── DEĞİŞİKLİK ──────────────────────────────────────────────────────────
  // _currentCityId : Kullanıcının bu ekranda gezmeyi seçtiği şehir.
  //                  Dropdown'dan farklı bir şehir seçilince sadece bu değişir.
  // globalCityId   : Kullanıcının GPS şehri — bu ekranda ASLA değiştirilmez.
  // ─────────────────────────────────────────────────────────────────────────
  int? _currentCityId;

  int _locationCount = 8;

  // "Daha fazla seçenek" ve içindeki satırların açık/kapalı durumu
  bool _moreOpen = false;
  bool _mustOpen = false;
  bool _nameOpen = false;
  final TextEditingController _routeNameController = TextEditingController();
  final TextEditingController _latitudeController = TextEditingController();
  final TextEditingController _longitudeController = TextEditingController();
  final TextEditingController destinationLatController =
      TextEditingController();
  final TextEditingController destinationLngController =
      TextEditingController();

  bool _isButtonDisabled = false;

  // Haritanın ilk merkezi: seçili rota şehrine göre
  LatLng get _initialCenter => getCoordsFromGlobalCityId(_currentCityId);

  List<Marker> get _markers {
    final list = <Marker>[];
    // Başlangıç "Konumum" ise mavi nokta zaten orayı gösterir; pin yalnızca
    // konumdan farklı bir başlangıç seçildiğinde çizilir.
    if (_startMarkerPos != null && _selectedInputMethod != 2) {
      list.add(_buildMarker(_startMarkerPos!, _teal, Icons.location_on));
    }
    if (_destinationMarkerPos != null) {
      list.add(
          _buildMarker(_destinationMarkerPos!, _purple, Icons.flag_rounded));
    }
    return list;
  }

  Marker _buildMarker(LatLng pos, Color color, IconData icon) => Marker(
        point: pos,
        width: 40,
        height: 40,
        alignment: Alignment.bottomCenter,
        child: Icon(icon, color: color, size: 40),
      );

  @override
  void initState() {
    super.initState();
    // globalCityId bu ekranda değişmeyecek; _currentCityId rota şehrini tutar
    _currentCityId = globalCityId;
    _resolveInitialCity();
    _latitudeController
        .addListener(() => _updateMarkerFromControllers(isDestination: false));
    _longitudeController
        .addListener(() => _updateMarkerFromControllers(isDestination: false));
    destinationLatController
        .addListener(() => _updateMarkerFromControllers(isDestination: true));
  }

  @override
  void dispose() {
    _mapController.dispose();
    _routeNameController.dispose();
    _latitudeController.dispose();
    _longitudeController.dispose();
    destinationLatController.dispose();
    destinationLngController.dispose();
    super.dispose();
  }

  // ── globalCityId varsa GPS bekleme, anında aç ─────────────────────────────
  Future<void> _resolveInitialCity() async {
    final gpsCityId = await TomTomCityResolver.getCityIdFromGps();

    if (!mounted) return;

    if (gpsCityId != null && gpsCityId > 0) {
      // GPS başarılı → cache'i GPS ile ezerek senkronize et
      globalCityId = gpsCityId; // ← kirli cache temizlendi

      setState(() {
        _currentCityId = gpsCityId;
        _locationMatchesCity = true;
        _selectedInputMethod = 2;
        lastClicked = 0;
        _cityResolvedFromGps = true;
      });
      _tryFillGpsCoords();
    } else {
      // GPS çözülemedi → cache'e güven, harita modu
      final cityCenter = getCoordsFromGlobalCityId(globalCityId);

      setState(() {
        _currentCityId = globalCityId;
        _locationMatchesCity = false;
        _selectedInputMethod = 1;
        lastClicked = 1;
        _cityResolvedFromGps = true;
        _startMarkerPos = cityCenter;
        _latitudeController.text = cityCenter.latitude.toString();
        _longitudeController.text = cityCenter.longitude.toString();
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        _mapController.move(cityCenter, 13);
      });
    }
  }

  /// GPS koordinatını arka planda alıp marker'a yazar — donma olmaz
  Future<void> _tryFillGpsCoords() async {
    try {
      final pos = await determinePosition(context);
      if (pos == null || !mounted) return;

      // ← YENİ: Bu satır yoksa başka şehre geçince GPS pini geri gelir
      if (_currentCityId != globalCityId) return;

      setState(() {
        _latitudeController.text = pos.latitude.toString();
        _longitudeController.text = pos.longitude.toString();
        _startMarkerPos = LatLng(pos.latitude, pos.longitude);
      });
      _mapController.move(LatLng(pos.latitude, pos.longitude), 14);
    } catch (_) {}
  }

  // ─── DEĞİŞİKLİK ──────────────────────────────────────────────────────────
  // GPS konumu, globalCityId (kullanıcının gerçek şehri) ile değil,
  // _currentCityId (rota oluşturulacak şehir) ile kıyaslanır.
  // Böylece "İstanbul'dayım ama Antalya'da rota kuruyorum" durumunda
  // GPS uyuşmuyor uyarısı doğru çalışır.
  // ─────────────────────────────────────────────────────────────────────────
  Future<void> _checkGpsMatchesCity() async {
    final pos = await determinePosition(context);
    if (pos == null || !mounted) return;

    final gpsCityId = await TomTomCityResolver.getCityIdFromGps();
    if (!mounted) return;

    final matches = gpsCityId != null && gpsCityId == _currentCityId;
    setState(() {
      _locationMatchesCity = matches;
      if (!matches && _selectedInputMethod == 2) {
        _selectedInputMethod = 1;
        lastClicked = 1;
      } else if (matches) {
        _latitudeController.text = pos.latitude.toString();
        _longitudeController.text = pos.longitude.toString();
        _startMarkerPos = LatLng(pos.latitude, pos.longitude);
      }
    });
    if (matches) _mapController.move(LatLng(pos.latitude, pos.longitude), 14);
  }

  void _updateMarkerFromControllers({required bool isDestination}) {
    final lat = isDestination
        ? double.tryParse(destinationLatController.text)
        : double.tryParse(_latitudeController.text);
    final lng = isDestination
        ? double.tryParse(destinationLngController.text)
        : double.tryParse(_longitudeController.text);
    if (lat != null && lng != null) {
      setState(() {
        if (isDestination) {
          _destinationMarkerPos = LatLng(lat, lng);
        } else {
          _startMarkerPos = LatLng(lat, lng);
        }
      });
    }
  }

  void _handleMapTap(TapPosition _, LatLng pt) {
    setState(() {
      if (lastClicked == 1) {
        _latitudeController.text = pt.latitude.toString();
        _longitudeController.text = pt.longitude.toString();
        _startMarkerPos = pt;
      } else if (lastClicked == 2) {
        destinationLatController.text = pt.latitude.toString();
        destinationLngController.text = pt.longitude.toString();
        _destinationMarkerPos = pt;
      }
    });
  }

  void _clearStart() => setState(() {
        _latitudeController.clear();
        _longitudeController.clear();
        _startMarkerPos = null;
        lastClicked = 1;
      });

  void _clearDestination() => setState(() {
        destinationLatController.clear();
        destinationLngController.clear();
        _destinationMarkerPos = null;
        lastClicked = 2;
      });

  // ─── Reset ────────────────────────────────────────────────────────────────

  void _resetForm() {
    setState(() {
      _latitudeController.clear();
      _longitudeController.clear();
      destinationLatController.clear();
      destinationLngController.clear();
      _startMarkerPos = null;
      _destinationMarkerPos = null;

      _selectedInputMethod = 2;
      _selectedDestinationInputMethod = 0;
      _isDestinationSelectionEnabled = false;
      lastClicked = 0;

      _mustIncludePlaces = [];
      _mustIncludeTab = 0;
      _mustSeeOnly = false;
      _skipVisited = true;
      _showEndLocationSelector = false;
      startCoordId = null;
      destinationCoordId = null;

      _locationCount = 8;
      _moreOpen = false;
      _mustOpen = false;
      _nameOpen = false;
      _routeNameController.clear();
    });
  }

  // ─── API ──────────────────────────────────────────────────────────────────

  Future<void> _sendRequestToApi() async {
    setState(() => _isButtonDisabled = true);
    if (_latitudeController.text.isEmpty || _longitudeController.text.isEmpty) {
      _snack('Başlangıç konumu seçmelisiniz!');
      return _enableButton();
    }
    if (_selectedInputMethod == 2 && _locationMatchesCity) {
      final pos = await determinePosition(context);
      if (pos != null && mounted) {
        setState(() {
          _latitudeController.text = pos.latitude.toString();
          _longitudeController.text = pos.longitude.toString();
          _startMarkerPos = LatLng(pos.latitude, pos.longitude);
        });
      }
    }

    if (_selectedInputMethod == 0 &&
        (_latitudeController.text.isEmpty ||
            _longitudeController.text.isEmpty)) {
      _snack('Bir adres girmediniz veya adres tespit edilemedi!');
      return _enableButton();
    }
    if (_selectedInputMethod == 1 && _startMarkerPos == null) {
      _snack('Haritadan bir başlangıç noktası seçmelisiniz!');
      return _enableButton();
    }
    if (_selectedInputMethod == 2 && _latitudeController.text.isEmpty) {
      _snack('Mevcut konum alınamadı. İzinleri kontrol edin.');
      return _enableButton();
    }

    final destLat = destinationLatController.text.isNotEmpty
        ? double.tryParse(destinationLatController.text)
        : null;
    final destLng = destinationLngController.text.isNotEmpty
        ? double.tryParse(destinationLngController.text)
        : null;

    // ─── DEĞİŞİKLİK ──────────────────────────────────────────────────────
    // cityId olarak globalCityId değil _currentCityId kullanılır.
    // globalCityId = kullanıcının GPS şehri (İstanbul)
    // _currentCityId = rota kurulacak şehir (örn. Antalya)
    // ─────────────────────────────────────────────────────────────────────
    final result = await sendRouteRequestToApi(
      context: context,
      cityId: _currentCityId ?? 1,
      latitude: double.tryParse(_latitudeController.text) ?? 0.0,
      longitude: double.tryParse(_longitudeController.text) ?? 0.0,
      locationCount: _locationCount,
      mustIncludeIds: _mustIncludePlaces
          .map((p) => int.tryParse(p['id'].toString()) ?? 0)
          .toList(),
      destinationLat: destLat,
      destinationLng: destLng,
      startCoordId: startCoordId,
      destinationCoordId: destinationCoordId,
      mustSeeOnly: _mustSeeOnly,
      includeVisited: !_skipVisited,
      routeName: _routeNameController.text.trim().isEmpty
          ? null
          : _routeNameController.text.trim(),
    );

    if (result != null && mounted) {
      _snack('Rota başarıyla oluşturuldu!');
      final nav = Navigator.of(context);
      final routeId = result.routeId;
      _resetForm();
      // Alttaki sekme Profil > Rotalar olur: geri dönünce yeni rota listede.
      // (Eski kod kayıtlı olmayan '/profile' adresine gidip hata veriyordu.)
      HomeScreen.selectTab(context, HomeScreen.profileTab);
      // Oluşturulan rota sormadan, Rotalarım'daki gibi doğrudan açılır.
      if (routeId != null && routeId > 0) {
        nav.push(
          PageRouteBuilder(
            pageBuilder: (_, __, ___) => MapScreen(routeId: routeId),
            transitionsBuilder: (_, a, __, child) =>
                FadeTransition(opacity: a, child: child),
            transitionDuration: const Duration(milliseconds: 320),
          ),
        );
      }
    }

    _enableButton();
  }

  void _enableButton() {
    if (mounted) setState(() => _isButtonDisabled = false);
  }

  void _snack(String msg) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          behavior: SnackBarBehavior.floating,
          backgroundColor: _textPrimary,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );

  // ─── Build ────────────────────────────────────────────────────────────────

  /// Haritadan nokta seçiliyor mu (başlangıç ya da varış)? O zaman harita büyür.
  bool get _pickingOnMap =>
      _selectedInputMethod == 1 ||
      (_isDestinationSelectionEnabled && _selectedDestinationInputMethod == 1);

  bool get _canCreate =>
      !_isButtonDisabled &&
      _latitudeController.text.isNotEmpty &&
      _longitudeController.text.isNotEmpty;

  /// Tuşun altındaki özet: "Konumundan · 8 yer · gitmediğin yerler"
  String get _summary {
    final parts = <String>[
      switch (_selectedInputMethod) {
        2 => 'Konumundan',
        1 => 'Haritadaki noktadan',
        _ => 'Seçtiğin adresten',
      },
      '$_locationCount yer',
      if (_mustSeeOnly) 'simge yerler',
      if (_skipVisited) 'gitmediğin yerler',
      if (_mustIncludePlaces.isNotEmpty)
        '${_mustIncludePlaces.length} zorunlu durak',
      if (_destinationMarkerPos != null ||
          destinationLatController.text.isNotEmpty)
        'varış seçili',
    ];
    return parts.join(' · ');
  }

  void _onCityChanged(int cityId) {
    final isSameCity = cityId == globalCityId;

    setState(() {
      _currentCityId = cityId;
      // ── ANLIK kilit: async beklenmeden GPS seçeneği hemen kapanır ──
      _locationMatchesCity = isSameCity;
      _selectedInputMethod = isSameCity ? 2 : 1;
      lastClicked = isSameCity ? 0 : 1;
      _latitudeController.clear();
      _longitudeController.clear();
      _startMarkerPos = null;
    });

    final target = getCoordsFromGlobalCityId(cityId);
    _mapController.move(target, 12);

    if (isSameCity) {
      _tryFillGpsCoords();
    } else {
      setState(() {
        _startMarkerPos = target;
        _latitudeController.text = target.latitude.toString();
        _longitudeController.text = target.longitude.toString();
      });
    }
  }

  void _onStartMethodChanged(int v) {
    setState(() {
      _selectedInputMethod = v;
      if (v == 1) {
        lastClicked = 1;
        _startMarkerPos = null;
        _latitudeController.clear();
        _longitudeController.clear();
      } else {
        lastClicked = 0;
        if (v == 2) {
          _startMarkerPos = null;
          _latitudeController.clear();
          _longitudeController.clear();
          _checkGpsMatchesCity();
        }
      }
    });
  }

  void _onDestinationToggled(bool v) {
    if (v && _selectedInputMethod == 1 && _latitudeController.text.isEmpty) {
      _snack('Önce haritadan başlangıç noktasını seçin!');
      return;
    }
    setState(() {
      _isDestinationSelectionEnabled = v;
      if (v) {
        lastClicked = 2;
      } else {
        _clearDestination();
        lastClicked = 0;
      }
    });
  }

  void _onDestinationMethodChanged(int v) {
    setState(() {
      _selectedDestinationInputMethod = v;
      _showEndLocationSelector = (v == 0);
      if (v == 1) {
        destinationLatController.clear();
        destinationLngController.clear();
        _destinationMarkerPos = null;
        lastClicked = 2;
      } else if (v == 2) {
        determinePosition(context).then((pos) {
          if (pos != null && mounted) {
            setState(() {
              destinationLatController.text = pos.latitude.toString();
              destinationLngController.text = pos.longitude.toString();
              _destinationMarkerPos = LatLng(pos.latitude, pos.longitude);
            });
          }
        });
        lastClicked = 2;
      } else {
        lastClicked = 0;
        _clearDestination();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final mapHeight =
        media.size.height * (_pickingOnMap ? 0.40 : 0.20) + media.padding.top;
    final keyboardOpen = media.viewInsets.bottom > 0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: _cardColor,
        body: Stack(
          children: [
            // ── Harita: arkada, tam genişlikte ─────────────────────────────
            AnimatedPositioned(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              top: 0,
              left: 0,
              right: 0,
              height: mapHeight + 26,
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _initialCenter,
                  initialZoom: 11.5,
                  minZoom: 4,
                  maxZoom: 18,
                  backgroundColor: kMapBackgroundColor,
                  onTap: _handleMapTap,
                ),
                children: [
                  // Üstte saat/şehir seçimi var: kaynak yazısı sağ alta iner.
                  const RouteMeTileLayer(
                    attributionAlignment: Alignment.bottomRight,
                    attributionMargin: EdgeInsets.only(right: 6, bottom: 32),
                  ),
                  const CurrentLocationLayer(),
                  if (_markers.isNotEmpty) MarkerLayer(markers: _markers),
                ],
              ),
            ),

            // ── Şehir seçimi: haritanın üstünde ────────────────────────────
            Positioned(
              top: media.padding.top + 10,
              left: 14,
              right: 14,
              child: Align(
                alignment: Alignment.centerLeft,
                child: CityPill(
                  selectedCityId: _currentCityId,
                  onCityChanged: _onCityChanged,
                ),
              ),
            ),

            // ── Form: haritanın üstüne binen sayfa ─────────────────────────
            AnimatedPositioned(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              top: mapHeight,
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                decoration: BoxDecoration(
                  color: _cardColor,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(26)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.10),
                      blurRadius: 24,
                      offset: const Offset(0, -8),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                          16, 8, 16, keyboardOpen ? 24 : 118),
                      child: _buildForm(),
                    ),
                    if (!keyboardOpen)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: _buildCreateBar(),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Container(
            width: 38,
            height: 4,
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFDDE3E1),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),

        // ── Başlangıç ────────────────────────────────────────────────────
        const _Label('NEREDEN BAŞLIYORSUN?'),
        const SizedBox(height: 8),
        _InputMethodSelector(
          value: _selectedInputMethod,
          disabledIndices: _locationMatchesCity ? const [] : const [2],
          disabledTooltip: 'GPS konumunuz seçili şehirde değil',
          onChanged: _onStartMethodChanged,
        ),
        if (!_locationMatchesCity && _cityResolvedFromGps) ...[
          const SizedBox(height: 8),
          const _Note(
            icon: Icons.info_outline_rounded,
            text: 'Konumun seçili şehirde değil. Başlangıcı haritadan ya da '
                'adres girerek seç.',
            color: Color(0xFFB8660A),
            background: Color(0xFFFFF4D9),
          ),
        ],
        if (!_cityResolvedFromGps) ...[
          const SizedBox(height: 8),
          const _Note(
            loading: true,
            text: 'Konumun bulunuyor...',
            color: _teal,
            background: _tealPale,
          ),
        ],
        if (_selectedInputMethod == 1 && _startMarkerPos == null) ...[
          const SizedBox(height: 8),
          const _Note(
            icon: Icons.touch_app_rounded,
            text: 'Başlangıç için haritada bir noktaya dokun.',
            color: _teal,
            background: _tealPale,
          ),
        ],
        if (_latitudeController.text.isNotEmpty &&
            _longitudeController.text.isNotEmpty &&
            _startMarkerPos != null &&
            _selectedInputMethod == 1) ...[
          const SizedBox(height: 8),
          _LocationBadge(
            label: 'Başlangıç konumu seçildi',
            icon: Icons.location_on_rounded,
            color: _teal,
            onClear: _clearStart,
          ),
        ],
        if (_selectedInputMethod == 0) ...[
          const SizedBox(height: 10),
          LocationSelectorWidget(
            label: 'Başlangıç noktası:',
            multiSelect: false,
            onSelectionChanged: (places) {
              if (places.isNotEmpty) {
                final p = places.first;
                setState(() {
                  _latitudeController.text = p['latitude'].toString();
                  _longitudeController.text = p['longitude'].toString();
                  startCoordId = int.tryParse(p['id'].toString());
                });
              }
            },
          ),
        ],

        const SizedBox(height: 14),

        // ── Kaç yer? ─────────────────────────────────────────────────────
        _StopCountSlider(
          value: _locationCount,
          onChanged: (v) => setState(() => _locationCount = v),
        ),

        const SizedBox(height: 10),

        // ── Ayarlar ──────────────────────────────────────────────────────
        Container(
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              _ToggleRow(
                icon: Icons.star_rounded,
                iconColor: _amber,
                iconBackground: _amberPale,
                title: 'Mutlaka görülmeli',
                subtitle: _mustSeeOnly
                    ? 'Yalnızca simge yerler; yol uzayabilir'
                    : 'Yalnızca şehrin simge yerleri',
                value: _mustSeeOnly,
                activeColor: _amber,
                onChanged: (v) => setState(() => _mustSeeOnly = v),
              ),
              const Divider(height: 1, thickness: 1, color: Color(0xFFECF0EE)),
              _ToggleRow(
                icon: Icons.where_to_vote_rounded,
                iconColor: _teal,
                iconBackground: const Color(0xFFE3F6F2),
                title: 'Gittiğim yerleri kullanma',
                subtitle: _skipVisited
                    ? 'Yalnızca henüz gitmediğin yerler'
                    : 'Daha önce uğradığın yerler de olabilir',
                value: _skipVisited,
                onChanged: (v) => setState(() => _skipVisited = v),
              ),
            ],
          ),
        ),

        const SizedBox(height: 10),

        _buildMoreOptions(),
      ],
    );
  }

  // ── Daha fazla seçenek ──────────────────────────────────────────────────────

  Widget _buildMoreOptions() {
    final name = _routeNameController.text.trim();
    final hasDestination = _isDestinationSelectionEnabled;
    final setCount = (_mustIncludePlaces.isNotEmpty ? 1 : 0) +
        (hasDestination ? 1 : 0) +
        (name.isNotEmpty ? 1 : 0);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE9EEEC)),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() => _moreOpen = !_moreOpen),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Daha fazla seçenek',
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: _ink)),
                        if (!_moreOpen) ...[
                          const SizedBox(height: 2),
                          Text(
                            setCount > 0
                                ? '$setCount seçenek ayarlı'
                                : 'Uğranacak yer · Varış noktası · Rota adı',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: setCount > 0
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: setCount > 0 ? _teal : _soft,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: _moreOpen ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(Icons.keyboard_arrow_down_rounded,
                        color: _soft, size: 24),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !_moreOpen
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // ── Uğranacak yerler ─────────────────────────────
                        _OptionRow(
                          icon: Icons.push_pin_rounded,
                          iconColor: _orange,
                          iconBackground: _orangePale,
                          title: 'Uğranacak yer ekle',
                          subtitle: _mustIncludePlaces.isEmpty
                              ? 'Rotan mutlaka buradan geçsin'
                              : '${_mustIncludePlaces.length} yer seçili',
                          highlighted: _mustIncludePlaces.isNotEmpty,
                          trailing: _ChipButton(
                            label: _mustOpen ? 'Kapat' : 'Ekle',
                            onTap: () => setState(() => _mustOpen = !_mustOpen),
                          ),
                        ),
                        if (_mustOpen) ...[
                          _MustIncludeTabBar(
                            selected: _mustIncludeTab,
                            onChanged: (t) =>
                                setState(() => _mustIncludeTab = t),
                          ),
                          const SizedBox(height: 10),
                          if (_mustIncludeTab == 0)
                            LocationSelectorWidget(
                              label: 'Rotam mutlaka içersin:',
                              multiSelect: true,
                              initialSelected: _mustIncludePlaces,
                              onSelectionChanged: (places) =>
                                  setState(() => _mustIncludePlaces = places),
                            )
                          else
                            WishlistPickerWidget(
                              initialSelected: _mustIncludePlaces,
                              onSelectionChanged: (places) =>
                                  setState(() => _mustIncludePlaces = places),
                            ),
                          const SizedBox(height: 10),
                        ],
                        const Divider(
                            height: 1, thickness: 1, color: Color(0xFFF0F3F2)),

                        // ── Varış noktası ────────────────────────────────
                        _OptionRow(
                          icon: Icons.flag_rounded,
                          iconColor: _purple,
                          iconBackground: _purplePale,
                          title: 'Varış noktası',
                          subtitle: 'Rota burada bitsin',
                          trailing: _StyledSwitch(
                            value: _isDestinationSelectionEnabled,
                            activeColor: _purple,
                            onChanged: _onDestinationToggled,
                          ),
                        ),
                        if (_isDestinationSelectionEnabled) ...[
                          _InputMethodSelector(
                            value: _selectedDestinationInputMethod,
                            onChanged: _onDestinationMethodChanged,
                          ),
                          if (_selectedDestinationInputMethod == 1 &&
                              _destinationMarkerPos == null) ...[
                            const SizedBox(height: 8),
                            const _Note(
                              icon: Icons.touch_app_rounded,
                              text: 'Varış için haritada bir noktaya dokun.',
                              color: _purple,
                              background: _purplePale,
                            ),
                          ],
                          if (destinationLatController.text.isNotEmpty &&
                              destinationLngController.text.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            _LocationBadge(
                              label: 'Varış konumu seçildi',
                              icon: Icons.flag_rounded,
                              color: _purple,
                              onClear: _clearDestination,
                            ),
                          ],
                          if (_showEndLocationSelector) ...[
                            const SizedBox(height: 10),
                            LocationSelectorWidget(
                              label: 'Varış noktası:',
                              multiSelect: false,
                              onSelectionChanged: (places) {
                                if (places.isNotEmpty) {
                                  final p = places.first;
                                  setState(() {
                                    destinationLatController.text =
                                        p['latitude'].toString();
                                    destinationLngController.text =
                                        p['longitude'].toString();
                                    destinationCoordId =
                                        int.tryParse(p['id'].toString());
                                  });
                                }
                              },
                            ),
                          ],
                          const SizedBox(height: 10),
                        ],
                        const Divider(
                            height: 1, thickness: 1, color: Color(0xFFF0F3F2)),

                        // ── Rota adı ─────────────────────────────────────
                        _OptionRow(
                          icon: Icons.edit_rounded,
                          iconColor: _purple,
                          iconBackground: _purplePale,
                          title: 'Rota adı',
                          subtitle: name.isEmpty ? 'Örn. Sahil turu' : name,
                          highlighted: name.isNotEmpty,
                          trailing: _ChipButton(
                            label: _nameOpen ? 'Kapat' : 'Yaz',
                            onTap: () => setState(() => _nameOpen = !_nameOpen),
                          ),
                        ),
                        if (_nameOpen) ...[
                          _StyledTextField(
                            controller: _routeNameController,
                            hint: 'Örn: Sahil Turu veya Pazar Gezmesi',
                            keyboardType: TextInputType.text,
                            prefixIcon: Icons.edit_rounded,
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // ── Sabit "Rota Oluştur" çubuğu ─────────────────────────────────────────────

  Widget _buildCreateBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _cardColor.withOpacity(0),
            _cardColor,
            _cardColor,
          ],
          stops: const [0, 0.28, 1],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Opacity(
            opacity: _canCreate || _isButtonDisabled ? 1 : 0.5,
            child: Container(
              height: 54,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF34C3AD), Color(0xFF22A08D)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: _teal.withOpacity(0.36),
                    blurRadius: 20,
                    offset: const Offset(0, 9),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: _canCreate ? _sendRequestToApi : null,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_isButtonDisabled)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2.5),
                        )
                      else
                        const Icon(Icons.route_rounded,
                            size: 21, color: Colors.white),
                      const SizedBox(width: 9),
                      Text(
                        _isButtonDisabled ? 'Oluşturuluyor...' : 'Rota Oluştur',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            _summary,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: Color(0xFF7A8683)),
          ),
        ],
      ),
    );
  }
}

// ─── Küçük başlık ─────────────────────────────────────────────────────────────

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.2,
          color: _soft,
        ),
      );
}

// ─── Bilgi notu ───────────────────────────────────────────────────────────────

class _Note extends StatelessWidget {
  final IconData? icon;
  final bool loading;
  final String text;
  final Color color;
  final Color background;

  const _Note({
    this.icon,
    this.loading = false,
    required this.text,
    required this.color,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          if (loading)
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: color),
            )
          else
            Icon(icon, size: 16, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
          ),
        ],
      ),
    );
  }
}

// ─── Kaç yer? ─────────────────────────────────────────────────────────────────

class _StopCountSlider extends StatelessWidget {
  final int value;
  final void Function(int) onChanged;

  const _StopCountSlider({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 7),
              child: _Label('KAÇ YER?'),
            ),
            const Spacer(),
            Text(
              '$value',
              style: const TextStyle(
                fontSize: 32,
                height: 1,
                fontWeight: FontWeight.w900,
                letterSpacing: -1,
                color: _ink,
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 4),
              child: Text('yer',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF6B7673))),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 8,
            activeTrackColor: _teal,
            inactiveTrackColor: const Color(0xFFE7ECEA),
            activeTickMarkColor: Colors.white.withOpacity(0.55),
            inactiveTickMarkColor: const Color(0xFFC9D2CF),
            overlayColor: _teal.withOpacity(0.12),
            thumbShape: const _RingThumb(),
            trackShape: const _FullWidthTrack(),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 22),
          ),
          child: Slider(
            value: value
                .toDouble()
                .clamp(_minStops.toDouble(), _maxStops.toDouble()),
            min: _minStops.toDouble(),
            max: _maxStops.toDouble(),
            divisions: _maxStops - _minStops,
            onChanged: (v) {
              final next = v.round();
              if (next != value) {
                HapticFeedback.selectionClick();
                onChanged(next);
              }
            },
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('$_minStops · kısa tur',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF9AA5A2))),
              Text('$_maxStops · uzun tur',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF9AA5A2))),
            ],
          ),
        ),
      ],
    );
  }
}

/// Çizgi, üstündeki başlık ve altındaki yazılarla aynı hizada başlayıp biter.
class _FullWidthTrack extends RoundedRectSliderTrackShape {
  const _FullWidthTrack();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final height = sliderTheme.trackHeight ?? 8;
    const inset = 13.0; // düğmenin yarıçapı: uçlarda taşmasın
    return Rect.fromLTWH(
      offset.dx + inset,
      offset.dy + (parentBox.size.height - height) / 2,
      parentBox.size.width - inset * 2,
      height,
    );
  }
}

/// Beyaz, yeşil halkalı kaydırıcı düğmesi.
class _RingThumb extends SliderComponentShape {
  const _RingThumb();

  static const double _radius = 13;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size.fromRadius(_radius);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;
    canvas.drawCircle(
      center.translate(0, 2),
      _radius,
      Paint()
        ..color = _teal.withOpacity(0.30)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(center, _radius, Paint()..color = Colors.white);
    canvas.drawCircle(
      center,
      _radius - 1.5,
      Paint()
        ..color = _teal
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }
}

// ─── Ayar satırı (anahtarlı) ──────────────────────────────────────────────────

class _ToggleRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String subtitle;
  final bool value;
  final Color activeColor;
  final void Function(bool) onChanged;

  const _ToggleRow({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.activeColor = _teal,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(
          children: [
            _IconTile(icon: icon, color: iconColor, background: iconBackground),
            const SizedBox(width: 11),
            Expanded(child: _TitleSubtitle(title: title, subtitle: subtitle)),
            const SizedBox(width: 10),
            _StyledSwitch(
                value: value, onChanged: onChanged, activeColor: activeColor),
          ],
        ),
      ),
    );
  }
}

// ─── Seçenek satırı ───────────────────────────────────────────────────────────

class _OptionRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String subtitle;
  final bool highlighted;
  final Widget trailing;

  const _OptionRow({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          _IconTile(icon: icon, color: iconColor, background: iconBackground),
          const SizedBox(width: 11),
          Expanded(
            child: _TitleSubtitle(
              title: title,
              subtitle: subtitle,
              subtitleColor: highlighted ? _teal : _soft,
              subtitleBold: highlighted,
            ),
          ),
          const SizedBox(width: 10),
          trailing,
        ],
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color background;

  const _IconTile(
      {required this.icon, required this.color, required this.background});

  @override
  Widget build(BuildContext context) => Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(icon, color: color, size: 19),
      );
}

class _TitleSubtitle extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color subtitleColor;
  final bool subtitleBold;

  const _TitleSubtitle({
    required this.title,
    required this.subtitle,
    this.subtitleColor = _soft,
    this.subtitleBold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(
                fontSize: 14, fontWeight: FontWeight.w800, color: _ink)),
        const SizedBox(height: 1),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: subtitleBold ? FontWeight.w700 : FontWeight.w400,
            color: subtitleColor,
          ),
        ),
      ],
    );
  }
}

class _ChipButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _ChipButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _tealPale,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          child: Text(label,
              style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1E8E7D))),
        ),
      ),
    );
  }
}

// ─── Must Include Tab Bar ─────────────────────────────────────────────────────

class _MustIncludeTabBar extends StatelessWidget {
  final int selected;
  final void Function(int) onChanged;

  const _MustIncludeTabBar({required this.selected, required this.onChanged});

  static const _wishlistActive = Color(0xFFE91E8C);
  static const _wishlistPale = Color(0xFFFCE4F3);
  static const _wishlistMid = Color(0xFFF48FB1);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: () => onChanged(0),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 44,
              decoration: BoxDecoration(
                color: selected == 0 ? _tealPale : _cardColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected == 0 ? _tealMid : _border,
                  width: 1.5,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.search_rounded,
                      size: 16, color: selected == 0 ? _teal : _textMuted),
                  const SizedBox(width: 6),
                  Text(
                    'Ara',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          selected == 0 ? FontWeight.w700 : FontWeight.w500,
                      color: selected == 0 ? _teal : _textMuted,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: GestureDetector(
            onTap: () => onChanged(1),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 44,
              decoration: BoxDecoration(
                color: selected == 1 ? _wishlistPale : _cardColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected == 1 ? _wishlistMid : _border,
                  width: 1.5,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.bookmark_rounded,
                      size: 16,
                      color: selected == 1 ? _wishlistActive : _textMuted),
                  const SizedBox(width: 6),
                  Text(
                    'Listemden Seç',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          selected == 1 ? FontWeight.w700 : FontWeight.w500,
                      color: selected == 1 ? _wishlistActive : _textMuted,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Input Method Selector ────────────────────────────────────────────────────

/// Tek parça seçici: Adres / Haritadan / Konumum. Seçili olan beyaz ve gölgeli.
class _InputMethodSelector extends StatelessWidget {
  final int value;
  final void Function(int) onChanged;
  final List<int> disabledIndices;
  final String disabledTooltip;

  const _InputMethodSelector({
    required this.value,
    required this.onChanged,
    this.disabledIndices = const [],
    this.disabledTooltip = '',
  });

  static const _labels = [
    ('Adres', Icons.edit_location_alt_outlined),
    ('Haritadan', Icons.pin_drop_outlined),
    ('Konumum', Icons.my_location_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F4F3),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: List.generate(_labels.length, (i) {
          final selected = i == value;
          final disabled = disabledIndices.contains(i);
          final color = disabled
              ? const Color(0xFFB9C2BF)
              : selected
                  ? const Color(0xFF1E8E7D)
                  : const Color(0xFF6B7673);
          Widget cell = GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: disabled ? null : () => onChanged(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: selected && !disabled ? _cardColor : Colors.transparent,
                borderRadius: BorderRadius.circular(11),
                boxShadow: selected && !disabled
                    ? [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.10),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : const [],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(disabled ? Icons.lock_outline_rounded : _labels[i].$2,
                      size: 16, color: color),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _labels[i].$1,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
          if (disabled && disabledTooltip.isNotEmpty) {
            cell = Tooltip(message: disabledTooltip, child: cell);
          }
          return Expanded(child: cell);
        }),
      ),
    );
  }
}

// ─── Location Badge ───────────────────────────────────────────────────────────

class _LocationBadge extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onClear;

  const _LocationBadge({
    required this.label,
    required this.icon,
    required this.color,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.30), width: 1),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 10),
          Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: color))),
          GestureDetector(
            onTap: onClear,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(Icons.close_rounded, size: 14, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Styled TextField ─────────────────────────────────────────────────────────

class _StyledTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final TextInputType keyboardType;
  final IconData prefixIcon;
  final void Function(String)? onChanged;

  const _StyledTextField({
    required this.controller,
    required this.hint,
    required this.keyboardType,
    required this.prefixIcon,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        onChanged: onChanged,
        style: const TextStyle(
            fontSize: 15, color: _textPrimary, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle:
              const TextStyle(color: _textMuted, fontWeight: FontWeight.w400),
          prefixIcon: Icon(prefixIcon, color: _teal, size: 18),
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
      ),
    );
  }
}

// ─── Styled Switch ────────────────────────────────────────────────────────────

class _StyledSwitch extends StatelessWidget {
  final bool value;
  final void Function(bool) onChanged;
  final Color activeColor;

  const _StyledSwitch({
    required this.value,
    required this.onChanged,
    this.activeColor = _teal,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 48,
        height: 28,
        decoration: BoxDecoration(
          color: value ? activeColor : _border,
          borderRadius: BorderRadius.circular(14),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 200),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.all(3),
            width: 22,
            height: 22,
            decoration: const BoxDecoration(
                color: Colors.white, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }
}
