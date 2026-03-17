// lib/create_route/create_route_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:routeappyeni/create_route/location_selector.dart';
import 'package:routeappyeni/map+directions/directions_service/city_coords_helper.dart';
import 'package:routeappyeni/create_route/locations_permissions.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/directions_service/tomtom_city_resolver.dart';
import 'custom_app_bar.dart';
import 'send_request_to_api.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF7F5F2);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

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

  final String _travelMode = 'walking';
  int? startCoordId;
  int? destinationCoordId;
  int lastClicked = 0;
  int _selectedInputMethod = 2;
  int _selectedDestinationInputMethod = 0;
  bool _isDestinationSelectionEnabled = false;

  List<Map<String, dynamic>> _mustIncludePlaces = [];

  // ── GPS şehir uyum kontrolü ───────────────────────────────────────────────
  // GPS konumu seçili şehrin 100km dışındaysa "Konum Kullan" disabled olur
  bool _locationMatchesCity = true;

  final TextEditingController _locationCountController =
      TextEditingController(text: '8');
  final TextEditingController _latitudeController = TextEditingController();
  final TextEditingController _longitudeController = TextEditingController();
  final TextEditingController destinationLatController =
      TextEditingController();
  final TextEditingController destinationLngController =
      TextEditingController();

  bool _isButtonDisabled = false;

  String get _tomtomKey => dotenv.env['TOMTOM_API_KEY'] ?? '';

  LatLng get _initialCenter => getCoordsFromGlobalCityId(globalCityId);

  List<Marker> get _markers {
    final list = <Marker>[];
    if (_startMarkerPos != null) {
      list.add(_buildMarker(_startMarkerPos!, Colors.red, Icons.location_on));
    }
    if (_destinationMarkerPos != null) {
      list.add(_buildMarker(
          _destinationMarkerPos!, Colors.blue, Icons.flag_rounded));
    }
    return list;
  }

  Marker _buildMarker(LatLng pos, Color color, IconData icon) {
    return Marker(
      point: pos,
      width: 40,
      height: 40,
      alignment: Alignment.bottomCenter,
      child: Icon(icon, color: color, size: 40),
    );
  }

  @override
  void initState() {
    super.initState();
    _determineAndSetPosition();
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
    _locationCountController.dispose();
    _latitudeController.dispose();
    _longitudeController.dispose();
    destinationLatController.dispose();
    destinationLngController.dispose();
    super.dispose();
  }

  // ── GPS konumu al + şehir uyum kontrolü ───────────────────────────────────
  // GPS'ten TomTom reverse geocode ile city id alınır.
  // globalCityId ile eşleşmiyorsa "Konum Kullan" devre dışı kalır.
  Future<void> _determineAndSetPosition() async {
    final pos = await determinePosition(context);
    if (pos == null || !mounted) return;

    // GPS şehrini TomTom'dan al — globalCityId'yi değiştirmez
    final gpsCityId = await TomTomCityResolver.getCityIdFromGps();
    final matches = gpsCityId != null && gpsCityId == globalCityId;

    if (!mounted) return;
    setState(() {
      _locationMatchesCity = matches;
      if (!matches && _selectedInputMethod == 2) {
        // GPS şehirle uyuşmuyor — "Haritadan Seç"e geç
        _selectedInputMethod = 1;
        lastClicked = 1;
      } else if (matches) {
        _latitudeController.text = pos.latitude.toString();
        _longitudeController.text = pos.longitude.toString();
        _startMarkerPos = LatLng(pos.latitude, pos.longitude);
      }
    });

    if (matches) {
      _mapController.move(LatLng(pos.latitude, pos.longitude), 14);
    }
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

  void _clearStart() {
    setState(() {
      _latitudeController.clear();
      _longitudeController.clear();
      _startMarkerPos = null;
      lastClicked = 1;
    });
  }

  void _clearDestination() {
    setState(() {
      destinationLatController.clear();
      destinationLngController.clear();
      _destinationMarkerPos = null;
      lastClicked = 2;
    });
  }

  Future<void> _sendRequestToApi() async {
    setState(() => _isButtonDisabled = true);

    // "Konum Kullan" ama eşleşmiyorsa zaten method 1'e geçilmiş olmalı
    if (_selectedInputMethod == 2 && _locationMatchesCity) {
      await _determineAndSetPosition();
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

    final coords = await sendRouteRequestToApi(
      context: context,
      cityId: globalCityId ?? 1,
      latitude: double.tryParse(_latitudeController.text) ?? 0.0,
      longitude: double.tryParse(_longitudeController.text) ?? 0.0,
      locationCount: int.tryParse(_locationCountController.text) ?? 0,
      mode: _travelMode,
      mustIncludeIds: _mustIncludePlaces
          .map((p) => int.tryParse(p['id'].toString()) ?? 0)
          .toList(),
      destinationLat: destLat,
      destinationLng: destLng,
      startCoordId: startCoordId,
      destinationCoordId: destinationCoordId,
    );

    if (coords != null && mounted) _snack('Rota başarıyla oluşturuldu!');
    _enableButton();
  }

  void _enableButton() => setState(() => _isButtonDisabled = false);

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      backgroundColor: _textPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }

  // ─── Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      appBar: CustomAppBar(
        onCityChanged: () {
          final target = getCoordsFromGlobalCityId(globalCityId);
          _mapController.move(target, 12);
          // Şehir değişince GPS uyum kontrolünü yeniden çalıştır
          _determineAndSetPosition();
        },
      ),
      body: Column(
        children: [
          // ── Map ──────────────────────────────────────────────────────────
          SizedBox(
            height: MediaQuery.of(context).size.height * 0.28,
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _initialCenter,
                initialZoom: 11.5,
                minZoom: 4,
                maxZoom: 18,
                onTap: _handleMapTap,
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://api.tomtom.com/map/1/tile/basic/main/{z}/{x}/{y}.png'
                      '?key={apiKey}&tileSize=256',
                  additionalOptions: {'apiKey': _tomtomKey},
                  userAgentPackageName: 'com.yourcompany.routeapp',
                ),
                if (_markers.isNotEmpty) MarkerLayer(markers: _markers),
              ],
            ),
          ),

          // ── Form ─────────────────────────────────────────────────────────
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── START LOCATION ───────────────────────────────────────
                  _SectionHeader(
                    label: 'BAŞLANGIÇ',
                    title: 'Nereden?',
                    icon: Icons.my_location_rounded,
                    iconColor: _teal,
                  ),
                  const SizedBox(height: 12),
                  _InputMethodSelector(
                    value: _selectedInputMethod,
                    // GPS şehirle uyuşmuyorsa "Konum Kullan" (index 2) disabled
                    disabledIndices:
                        _locationMatchesCity ? const [] : const [2],
                    disabledTooltip: 'GPS konumunuz seçili şehirde değil',
                    onChanged: (v) {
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
                            _determineAndSetPosition();
                          }
                        }
                      });
                    },
                  ),

                  // GPS şehir dışındaysa bilgi mesajı
                  if (!_locationMatchesCity) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF8E1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: const Color(0xFFFFE082), width: 1),
                      ),
                      child: Row(
                        children: const [
                          Icon(Icons.info_outline_rounded,
                              size: 15, color: Color(0xFFE65100)),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'GPS konumunuz seçili şehirde değil. '
                              'Haritadan veya adres girerek başlangıç seçin.',
                              style: TextStyle(
                                  fontSize: 12, color: Color(0xFFE65100)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (_latitudeController.text.isNotEmpty &&
                      _longitudeController.text.isNotEmpty &&
                      _startMarkerPos != null &&
                      _selectedInputMethod == 1) ...[
                    const SizedBox(height: 12),
                    _LocationBadge(
                      label: 'Başlangıç konumu seçildi',
                      icon: Icons.location_on_rounded,
                      color: _teal,
                      onClear: _clearStart,
                    ),
                  ],

                  if (_selectedInputMethod == 0) ...[
                    const SizedBox(height: 12),
                    LocationSelectorWidget(
                      label: 'Select start location:',
                      multiSelect: false,
                      onSelectionChanged: (places) {
                        if (places.isNotEmpty) {
                          final p = places.first;
                          setState(() {
                            _latitudeController.text = p['latitude'].toString();
                            _longitudeController.text =
                                p['longitude'].toString();
                            startCoordId = int.tryParse(p['id'].toString());
                          });
                        }
                      },
                    ),
                  ],

                  const SizedBox(height: 24),

                  // ── LOCATION COUNT ───────────────────────────────────────
                  _SectionHeader(
                    label: '',
                    title: 'Kaç yer?',
                    icon: Icons.place_rounded,
                    iconColor: const Color(0xFF4A9CC8),
                  ),
                  const SizedBox(height: 12),
                  _StyledTextField(
                    controller: _locationCountController,
                    hint: 'Ziyaret etmek istediğiniz yer sayısı',
                    keyboardType: TextInputType.number,
                    prefixIcon: Icons.format_list_numbered_rounded,
                  ),

                  const SizedBox(height: 24),

                  // ── MUST INCLUDE ─────────────────────────────────────────
                  _SectionHeader(
                    label: 'OPSİYONEL',
                    title: 'Uğranılacak Yerler',
                    icon: Icons.push_pin_rounded,
                    iconColor: const Color(0xFFD4845A),
                  ),
                  const SizedBox(height: 12),
                  LocationSelectorWidget(
                    label: 'Rotam mutlaka içersin:',
                    multiSelect: true,
                    onSelectionChanged: (places) =>
                        setState(() => _mustIncludePlaces = places),
                  ),

                  const SizedBox(height: 24),

                  // ── DESTINATION ──────────────────────────────────────────
                  Row(
                    children: [
                      Expanded(
                        child: _SectionHeader(
                          label: 'OPSİYONEL',
                          title: 'Varış Noktası',
                          icon: Icons.flag_rounded,
                          iconColor: const Color(0xFF9B7FD4),
                        ),
                      ),
                      _StyledSwitch(
                        value: _isDestinationSelectionEnabled,
                        onChanged: (v) {
                          if (v &&
                              _selectedInputMethod == 1 &&
                              _latitudeController.text.isEmpty) {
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
                        },
                      ),
                    ],
                  ),

                  if (_isDestinationSelectionEnabled) ...[
                    const SizedBox(height: 12),
                    _InputMethodSelector(
                      value: _selectedDestinationInputMethod,
                      onChanged: (v) {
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
                                  destinationLatController.text =
                                      pos.latitude.toString();
                                  destinationLngController.text =
                                      pos.longitude.toString();
                                  _destinationMarkerPos =
                                      LatLng(pos.latitude, pos.longitude);
                                });
                              }
                            });
                            lastClicked = 2;
                          } else {
                            lastClicked = 0;
                            _clearDestination();
                          }
                        });
                      },
                    ),
                    if (_selectedDestinationInputMethod != 1 &&
                        destinationLatController.text.isNotEmpty &&
                        destinationLngController.text.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _LocationBadge(
                        label: 'Varış konumu seçildi',
                        icon: Icons.flag_rounded,
                        color: const Color(0xFF9B7FD4),
                        onClear: _clearDestination,
                      ),
                    ],
                    if (_showEndLocationSelector) ...[
                      const SizedBox(height: 12),
                      LocationSelectorWidget(
                        label: 'Select destination:',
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
                  ],

                  const SizedBox(height: 32),

                  // ── CREATE BUTTON ────────────────────────────────────────
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton.icon(
                      onPressed: _isButtonDisabled ? null : _sendRequestToApi,
                      icon: _isButtonDisabled
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2.5),
                            )
                          : const Icon(Icons.route_rounded, size: 20),
                      label: Text(
                        _isButtonDisabled ? 'Oluşturuluyor...' : 'Rota Oluştur',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _teal,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: _tealMid,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Section Header ───────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String label;
  final String title;
  final IconData icon;
  final Color iconColor;

  const _SectionHeader({
    required this.label,
    required this.title,
    required this.icon,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: iconColor.withOpacity(0.10),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: iconColor.withOpacity(0.22), width: 1),
          ),
          child: Icon(icon, color: iconColor, size: 17),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                letterSpacing: 2.5,
                color: iconColor.withOpacity(0.7),
              ),
            ),
            Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: _textPrimary,
                letterSpacing: -0.4,
                height: 1.1,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ─── Input Method Selector ────────────────────────────────────────────────────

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
    ('Adres Gir', Icons.edit_location_outlined),
    ('Haritadan Seç', Icons.pin_drop_outlined),
    ('Konum Kullan', Icons.my_location_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(_labels.length, (i) {
        final selected = i == value;
        final disabled = disabledIndices.contains(i);

        final child = Expanded(
          child: GestureDetector(
            onTap: disabled ? null : () => onChanged(i),
            child: Container(
              margin: EdgeInsets.only(right: i < _labels.length - 1 ? 8 : 0),
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              decoration: BoxDecoration(
                color: disabled
                    ? const Color(0xFFF0F0F0)
                    : selected
                        ? _tealPale
                        : _cardColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: disabled
                      ? const Color(0xFFDDDDDD)
                      : selected
                          ? _tealMid
                          : _border,
                  width: 1,
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    _labels[i].$2,
                    size: 18,
                    color: disabled
                        ? const Color(0xFFBBBBBB)
                        : selected
                            ? _teal
                            : _textMuted,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _labels[i].$1,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                      color: disabled
                          ? const Color(0xFFBBBBBB)
                          : selected
                              ? _teal
                              : _textMuted,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (disabled)
                    const Icon(Icons.lock_outline_rounded,
                        size: 9, color: Color(0xFFBBBBBB)),
                ],
              ),
            ),
          ),
        );

        // Disabled olunca tooltip göster
        if (disabled && disabledTooltip.isNotEmpty) {
          return Tooltip(
            message: disabledTooltip,
            child: child,
          );
        }
        return child;
      }),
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
            child: Text(
              label,
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600, color: color),
            ),
          ),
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

  const _StyledTextField({
    required this.controller,
    required this.hint,
    required this.keyboardType,
    required this.prefixIcon,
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

  const _StyledSwitch({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 48,
        height: 28,
        decoration: BoxDecoration(
          color: value ? _teal : _border,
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
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}
