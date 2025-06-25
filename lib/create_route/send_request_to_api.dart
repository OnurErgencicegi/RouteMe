import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/map+directions/map/category/types.dart';

final String baseUrl = ApiProvider().baseUrl;

Future<List<LatLng>?> sendRouteRequestToApi({
  required BuildContext context,
  required int cityId,
  required double latitude,
  required double longitude,
  required int locationCount,
  required String mode,
  required List<int> mustIncludeIds,
  // removed categoryIds param, çünkü artık içten okunacak
  double? destinationLat,
  double? destinationLng,
  int? startCoordId,
  int? destinationCoordId,
}) async {
  const FlutterSecureStorage secureStorage = FlutterSecureStorage();

  // Token okuma
  String? token = await secureStorage.read(key: 'token');
  if (token == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("No token found!")),
    );
    return null;
  }

  // Kategorileri Storage'dan oku
  List<int> categoryIds = [];
  for (var category in categories) {
    // categories global bir liste olmalı
    String? val = await secureStorage.read(key: 'category_${category.id}');
    if (val == 'true') {
      categoryIds.add(category.id);
    }
  }

  final Map<String, dynamic> requestBody = {
    "city_id": cityId,
    "latitude": latitude,
    "longitude": longitude,
    "location_count": locationCount,
    "mode": mode,
    "must_include_ids": mustIncludeIds,
    "category_ids": categoryIds, // storage'dan okunan kategori ids
  };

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
    final response = await http.post(
      Uri.parse('$baseUrl/calculate_route'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: json.encode(requestBody),
    );
    debugPrint("🚀 API'ye gönderilen body: ${json.encode(requestBody)}");

    if (response.statusCode == 200) {
      final responseData = json.decode(response.body);
      if (responseData.containsKey("route")) {
        List<dynamic> routeData = responseData["route"];
        return routeData
            .map<LatLng>((point) => LatLng(point["lat"], point["lng"]))
            .toList();
      } else {
        throw Exception("API'den geçerli rota verisi alınamadı.");
      }
    } else {
      throw Exception("API'den geçerli yanıt alınamadı.");
    }
  } catch (e) {
    print("Hata: $e");
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Bir hata oluştu. Lütfen tekrar deneyin.")),
    );
    return null;
  }
}
