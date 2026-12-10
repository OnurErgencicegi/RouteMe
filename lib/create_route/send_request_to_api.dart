import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/map+directions/map/category/types.dart';

final String baseUrl = ApiProvider().baseUrl;

/// Rota isteğinin sonucu: durak koordinatları ve kaydedilen rotanın id'si.
class RouteRequestResult {
  final List<LatLng> coords;
  final int? routeId;
  const RouteRequestResult(this.coords, this.routeId);
}

Future<RouteRequestResult?> sendRouteRequestToApi({
  required BuildContext context,
  required int cityId,
  required double latitude,
  required double longitude,
  required int locationCount,
  required List<int> mustIncludeIds,
  double? destinationLat,
  double? destinationLng,
  int? startCoordId,
  int? destinationCoordId,
  // must_see_only: true ise backend sadece must_see=true coord'lardan rota kurar
  bool mustSeeOnly = false,
  // false ise backend kullanıcının daha önce uğradığı yerleri aday almaz
  // (elle seçilen başlangıç / varış / zorunlu duraklar etkilenmez)
  bool includeVisited = true,
  // Opsiyonel rota ismi — verilirse backend otomatik isim yerine bunu kullanır
  String? routeName,
  // Verilirse duraklar başlangıcın bu kadar km çevresinden seçilir (ilçe rotası)
  double? maxRadiusKm,
}) async {
  final apiProvider = ApiProvider();

  // must_see_only açıksa kategori filtresi uygulanmaz
  List<int> categoryIds = [];
  if (!mustSeeOnly) {
    const FlutterSecureStorage secureStorage = FlutterSecureStorage();
    final List<Future<MapEntry<int, bool>>> reads =
        categories.map((category) async {
      final val = await secureStorage.read(key: 'category_${category.id}');
      return MapEntry(category.id, val == 'true');
    }).toList();
    final results = await Future.wait(reads);
    categoryIds = results.where((e) => e.value).map((e) => e.key).toList();
  }

  final Map<String, dynamic> requestBody = {
    "city_id": cityId,
    "latitude": latitude,
    "longitude": longitude,
    "location_count": locationCount,
    "must_include_ids": mustIncludeIds,
    "category_ids": categoryIds,
    "must_see_only": mustSeeOnly,
    "include_visited": includeVisited,
  };

  if (maxRadiusKm != null) {
    requestBody["max_radius_km"] = maxRadiusKm;
  }
  if (routeName != null && routeName.trim().isNotEmpty) {
    requestBody["route_name"] = routeName.trim();
  }
  if (destinationLat != null && destinationLng != null) {
    requestBody["destination_lat"] = destinationLat;
    requestBody["destination_lng"] = destinationLng;
  }
  if (startCoordId != null) {
    requestBody["start_coord_id"] = startCoordId;
  }
  if (destinationCoordId != null) {
    requestBody["destination_coord_id"] = destinationCoordId;
  }

  try {
    debugPrint("🚀 API'ye gönderilen body: ${json.encode(requestBody)}");

    final uri = Uri.parse('$baseUrl/calculate_route');
    final response = await apiProvider.authorizedPost(uri, body: requestBody);

    if (response.statusCode == 200) {
      final responseData = json.decode(response.body);
      if (responseData.containsKey("route")) {
        final List<dynamic> routeData = responseData["route"];
        final rawId = responseData["route_id"];
        final int? routeId =
            rawId is int ? rawId : int.tryParse('${rawId ?? ''}');
        return RouteRequestResult(
          routeData
              .map<LatLng>((point) => LatLng(
                    (point["lat"] as num).toDouble(),
                    (point["lng"] as num).toDouble(),
                  ))
              .toList(),
          routeId,
        );
      } else {
        throw Exception("API'den geçerli rota verisi alınamadı.");
      }
    } else {
      throw Exception("API'den geçerli yanıt alınamadı: ${response.body}");
    }
  } catch (e) {
    debugPrint("❌ Hata: $e");
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("Bir hata oluştu. Lütfen tekrar deneyin.")),
      );
    }
    return null;
  }
}
