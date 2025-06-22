import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

Future<Position?> determinePosition(BuildContext context) async {
  bool serviceEnabled;
  LocationPermission permission;

  serviceEnabled = await Geolocator.isLocationServiceEnabled();
  if (!serviceEnabled) {
    _showSnackBar(context, 'Konum servisleri açık değil.');
    return null;
  }

  permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied) {
      _showSnackBar(context, 'Konum izni reddedildi.');
      return null;
    }
  }

  if (permission == LocationPermission.deniedForever) {
    _showSnackBar(context, 'Konum izni kalıcı olarak reddedildi.');
    return null;
  }

  try {
    return await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
  } catch (e) {
    _showSnackBar(context, 'Konum alınamadı: $e');
    return null;
  }
}

void _showSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message)),
  );
}
