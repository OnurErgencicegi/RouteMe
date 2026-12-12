// 📁 lib/map+directions/map/current_location_layer.dart
//
// Haritada kullanıcının mevcut konumu: mavi nokta + doğruluk halkası.
// Konum izni zaten verilmişse konum akışını dinler. İzin yoksa sessiz kalır;
// izin isteme akışı (gerekçe diyaloguyla) uygulamanın başka yerlerinde var.
// FlutterMap'in children listesine katman olarak eklenir.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

class CurrentLocationLayer extends StatefulWidget {
  const CurrentLocationLayer({super.key});

  /// Son bilinen konum (ekranlar "konumuma git" için anında kullanabilir).
  static Position? lastPosition;

  /// lastPosition ile aynı değer; dinlenebilir hali (konum tuşu buna bakar).
  static final ValueNotifier<Position?> position = ValueNotifier(null);

  @override
  State<CurrentLocationLayer> createState() => _CurrentLocationLayerState();
}

class _CurrentLocationLayerState extends State<CurrentLocationLayer> {
  static const Color _blue = Color(0xFF1A73E8);

  StreamSubscription<Position>? _sub;
  Position? _pos = CurrentLocationLayer.lastPosition;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      final LocationPermission p = await Geolocator.checkPermission();
      if (p != LocationPermission.always && p != LocationPermission.whileInUse) {
        return;
      }
      final Position? last = await Geolocator.getLastKnownPosition();
      if (last != null) _update(last);
      if (!mounted) return;
      _sub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
        ),
      ).listen(_update, onError: (_) {});
    } catch (_) {
      // Konum alınamazsa harita yine çalışır; yalnızca nokta görünmez.
    }
  }

  void _update(Position p) {
    CurrentLocationLayer.lastPosition = p;
    CurrentLocationLayer.position.value = p;
    if (mounted) setState(() => _pos = p);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Position? p = _pos;
    if (p == null) return const SizedBox.shrink();

    final MapCamera camera = MapCamera.of(context);
    final LatLng point = LatLng(p.latitude, p.longitude);

    // Doğruluk halkası: metreyi bu zoom'daki piksele çevir
    final double metersPerPx = 156543.03392 *
        math.cos(p.latitude * math.pi / 180.0) /
        math.pow(2.0, camera.zoom);
    final double accuracyPx =
        (p.accuracy.isFinite ? p.accuracy : 0) / metersPerPx;
    final double halo = (accuracyPx * 2).clamp(24.0, 240.0);

    return MarkerLayer(
      rotate: false,
      markers: [
        Marker(
          point: point,
          width: halo,
          height: halo,
          alignment: Alignment.center,
          child: IgnorePointer(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: halo,
                  height: halo,
                  decoration: BoxDecoration(
                    color: _blue.withOpacity(0.12),
                    shape: BoxShape.circle,
                    border: Border.all(color: _blue.withOpacity(0.30), width: 1),
                  ),
                ),
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: _blue,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
