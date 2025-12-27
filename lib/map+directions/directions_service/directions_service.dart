import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:google_maps_flutter/google_maps_flutter.dart';
// ✅ YENİ: DotEnv paketi eklendi
import 'package:flutter_dotenv/flutter_dotenv.dart';
// ❌ SİLİNDİ: ApiProvider importu kaldırıldı.

import 'route_bounders.dart';
import 'route_polylines.dart';

class DirectionsService {
  GoogleMapController? _googleMapController;
  final Set<Polyline> _polylines = {};

  Future<void> loadRoute(List<LatLng> locations, String mode) async {
    if (locations.length < 2) {
      throw Exception("Rota oluşturmak için en az 2 konum gerekli.");
    }

    // ✅ DEĞİŞİKLİK BURADA:
    // ApiProvider yerine doğrudan .env'den okuyoruz
    final apiKey = dotenv.env['GOOGLE_MAPS_API_KEY'];

    // Güvenlik kontrolü
    if (apiKey == null || apiKey.isEmpty) {
      throw Exception(
          "API Key bulunamadı! Lütfen .env dosyasını kontrol edin.");
    }

    final String origin =
        "${locations.first.latitude},${locations.first.longitude}";
    final String destination =
        "${locations.last.latitude},${locations.last.longitude}";

    String waypoints = "";
    if (locations.length > 2) {
      waypoints =
          "&waypoints=${locations.sublist(1, locations.length - 1).map((e) => "${e.latitude},${e.longitude}").join('|')}";
    }

    final String url = "https://maps.googleapis.com/maps/api/directions/json?"
        "origin=$origin"
        "&destination=$destination"
        "&mode=$mode"
        "$waypoints"
        "&key=$apiKey";

    final response = await http.get(Uri.parse(url));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);

      // API hatası varsa yakala (Örn: REQUEST_DENIED)
      if (data["status"] != "OK") {
        throw Exception(
            "Google API Hatası: ${data['status']} - ${data['error_message'] ?? ''}");
      }

      if ((data["routes"] as List).isEmpty) {
        throw Exception("Rota bulunamadı.");
      }

      final polyline = data["routes"][0]["overview_polyline"]["points"];

      // Polyline decode işlemi
      List<LatLng> routeCoordinates = RoutePolylines.decodePolyline(polyline);

      _polylines.clear();
      _polylines
          .addAll(await RoutePolylines.createPolylines(routeCoordinates, mode));

      LatLngBounds bounds = RouteBounders.getRouteBounds(routeCoordinates);
      _googleMapController?.animateCamera(
        CameraUpdate.newLatLngBounds(bounds, 50),
      );
    } else {
      throw Exception("Rota alınamadı, HTTP hata kodu: ${response.statusCode}");
    }
  }

  void onMapCreated(GoogleMapController controller) {
    _googleMapController = controller;
  }
}
