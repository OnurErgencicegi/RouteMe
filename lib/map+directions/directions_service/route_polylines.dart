import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
// ✅ YENİ: DotEnv paketi eklendi
import 'package:flutter_dotenv/flutter_dotenv.dart';
// ❌ SİLİNDİ: ApiProvider importu kaldırıldı.

class RoutePolylines {
  // ---------------------------------------------------------------------------
  // 1. ADIM: DETAYLI ROTA HESAPLAMA (Sadece LatLng Listesi Döndürür)
  // ---------------------------------------------------------------------------
  static Future<List<LatLng>> _getDetailedRoute(
      String mode, List<Map<String, dynamic>> orderedCoords) async {
    // Koordinatları sıraya diz
    orderedCoords.sort((a, b) {
      if (a['order'] == null || b['order'] == null) {
        return 1; // Hata durumunda sona at
      }
      return a['order'].compareTo(b['order']);
    });

    // En az 2 nokta yoksa, olduğu gibi geri döndür
    if (orderedCoords.length < 2) {
      return orderedCoords
          .map((c) => LatLng(c['latitude'], c['longitude']))
          .toList();
    }

    List<LatLng> routeCoordinates = orderedCoords.map((coord) {
      return LatLng(coord['latitude'], coord['longitude']);
    }).toList();

    // ✅ DEĞİŞİKLİK BURADA:
    // ApiProvider yerine doğrudan .env dosyasından okuyoruz.
    final apiKey = dotenv.env['GOOGLE_MAPS_API_KEY'];

    // Güvenlik kontrolü: Key yoksa boşuna istek atma
    if (apiKey == null || apiKey.isEmpty) {
      debugPrint("❌ HATA: .env dosyasında 'GOOGLE_MAPS_API_KEY' bulunamadı!");
      return routeCoordinates; // Fallback (Düz çizgi)
    }

    String avoid = "";
    if (mode == "driving") {
      avoid = "&avoid=ferries";
    } else if (mode == "walking") {
      avoid = "&avoid=highways,tolls,ferries";
    }

    // Origin (Başlangıç), Destination (Bitiş) ve Waypoints (Aradakiler)
    final String origin =
        "${routeCoordinates.first.latitude},${routeCoordinates.first.longitude}";
    final String destination =
        "${routeCoordinates.last.latitude},${routeCoordinates.last.longitude}";

    String waypoints = "";

    // Başlangıç ve bitiş haricindeki noktaları 'waypoints' olarak ekle
    if (routeCoordinates.length > 2) {
      final intermediates =
          routeCoordinates.sublist(1, routeCoordinates.length - 1);
      waypoints = "&waypoints=" +
          intermediates.map((e) => "${e.latitude},${e.longitude}").join('|');
    }

    // Temiz URL yapısı
    String url = "https://maps.googleapis.com/maps/api/directions/json?"
        "origin=$origin"
        "&destination=$destination"
        "&mode=$mode"
        "$waypoints"
        "&key=$apiKey$avoid";

    debugPrint(
        "🌐 Google API İsteği Atılıyor... (Nokta Sayısı: ${routeCoordinates.length})");

    try {
      final response =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        final jsonData = json.decode(response.body);

        // API'den "OK" dışında bir cevap gelirse (örn: ZERO_RESULTS, REQUEST_DENIED)
        if (jsonData["status"] != "OK") {
          debugPrint("⚠️ Google API Uyarısı: ${jsonData['status']}");
          // Eğer REQUEST_DENIED gelirse, hatayı console'a bas ama uygulamayı çökertme
          if (jsonData["status"] == "REQUEST_DENIED") {
            debugPrint("⚠️ Hata Mesajı: ${jsonData['error_message']}");
          }
          throw Exception("Google API Status: ${jsonData['status']}");
        }

        if ((jsonData["routes"] as List).isNotEmpty) {
          final route = jsonData["routes"][0];

          // 🔥 PERFORMANS OPTİMİZASYONU:
          if (route["overview_polyline"] != null) {
            return decodePolyline(route["overview_polyline"]["points"]);
          } else {
            // Yedek yöntem: Parça parça birleştir
            List<LatLng> fullPolyline = [];
            for (var leg in route["legs"]) {
              for (var step in leg["steps"]) {
                fullPolyline.addAll(decodePolyline(step["polyline"]["points"]));
              }
            }
            return fullPolyline;
          }
        } else {
          throw Exception("Rota bulunamadı.");
        }
      } else {
        throw Exception("HTTP Hatası: ${response.statusCode}");
      }
    } catch (e) {
      debugPrint("❌ Rota Çizim Hatası (Fallback: Düz Çizgi): $e");
      // Hata durumunda harita boş kalmasın diye düz çizgileri döndür
      return routeCoordinates;
    }
  }

  // ---------------------------------------------------------------------------
  // 2. ADIM: MESAFE HESAPLAMA (Gerekirse kullanılır)
  // ---------------------------------------------------------------------------




  // ---------------------------------------------------------------------------
  // 3. ADIM: POLYLINE DECODE (Sadece Koordinat Çözer)
  // ---------------------------------------------------------------------------
  static List<LatLng> decodePolyline(String encoded) {
    List<LatLng> polylineCoords = [];
    int index = 0, len = encoded.length;
    int lat = 0, lng = 0;

    while (index < len) {
      int b, shift = 0, result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1F) << shift;
        shift += 5;
      } while (b >= 0x20);
      int dlat = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lat += dlat;

      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1F) << shift;
        shift += 5;
      } while (b >= 0x20);
      int dlng = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lng += dlng;

      polylineCoords.add(LatLng(lat / 1E5, lng / 1E5));
    }
    return polylineCoords;
  }

  // ---------------------------------------------------------------------------
  // 4. ADIM: MAIN FONKSİYON (Sadece Polyline Döndürür)
  // ---------------------------------------------------------------------------
  static Future<Set<Polyline>> createPolylines(
      List<LatLng> routeCoordinates, String mode) async {
    List<LatLng> finalCoordinates = routeCoordinates;

    if (mode == "walking" || mode == "driving") {
      try {
        // Map formatına çevir
        List<Map<String, dynamic>> orderedCoords = [];
        for (int i = 0; i < routeCoordinates.length; i++) {
          orderedCoords.add({
            'order': i,
            'latitude': routeCoordinates[i].latitude,
            'longitude': routeCoordinates[i].longitude,
          });
        }

        finalCoordinates = await _getDetailedRoute(mode, orderedCoords);
      } catch (e) {
        debugPrint("Detaylı rota ana fonksiyon hatası: $e");
        // Hata olsa bile finalCoordinates = routeCoordinates olduğu için düz çizgi çizilir (Fallback).
      }
    }

    Color polylineColor = mode == "walking" ? Colors.green : Colors.blue;

    return {
      Polyline(
        polylineId: const PolylineId('route'),
        color: polylineColor,
        width: 5,
        points: finalCoordinates,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      ),
    };
  }
}

