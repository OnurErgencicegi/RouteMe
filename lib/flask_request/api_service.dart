import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../login.dart';
import 'api_provider.dart';

class ApiService {
  final String baseUrl = ApiProvider().baseUrl;
  final storage = const FlutterSecureStorage();

  Future<Map<String, dynamic>> fetchRoute(
      Map<String, dynamic> requestBody) async {
    const String url = "/calculate_route";

    try {
      final response = await http.post(
        Uri.parse('$baseUrl$url'),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode(requestBody),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        throw Exception('API request failed: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception("An error occurred: $e");
    }
  }

  Future<String?> _getToken() async {
    return await storage.read(key: "token");
  }

  Future<void> _redirectToLogin(BuildContext context) async {
    await storage.delete(key: "token");
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const LoginScreen()),
    );
  }

  Future<String?> _refreshToken() async {
    String? refreshToken = await storage.read(key: 'refresh_token');
    if (refreshToken == null) return null;

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/refresh'),
        body: jsonEncode({'refresh_token': refreshToken}),
        headers: {"Content-Type": "application/json"},
      );

      if (response.statusCode == 200) {
        var data = jsonDecode(response.body);
        await storage.write(key: 'token', value: data['access_token']);
        if (data['refresh_token'] != null) {
          await storage.write(
              key: 'refresh_token', value: data['refresh_token']);
        }
        return data['access_token'];
      }
    } catch (e) {
      print("Refresh Token Error: $e");
    }
    return null;
  }

  Future<Map<String, dynamic>?> postRequest(
      String endpoint, Map<String, dynamic> body, BuildContext context) async {
    String url = "$baseUrl$endpoint";
    String? token = await _getToken();
    debugPrint("🔑 Token: $token");

    // Token null veya süresi dolmuşsa yenile
    if (token == null || _isTokenExpired(token)) {
      debugPrint("Token expired veya yok, refresh token ile yenileniyor...");
      token = await _refreshToken();
      if (token == null) {
        debugPrint(
            "Refresh token başarısız, login sayfasına yönlendiriliyor...");
        await _redirectToLogin(context);
        return {"error": "Token bulunamadı. Giriş yapmanız gerekiyor."};
      }
    }

    Map<String, String> headers = {
      "Content-Type": "application/json",
      "Authorization": "Bearer $token",
    };

    debugPrint("📤 Gönderilen Headerlar: $headers");

    try {
      final response = await http.post(
        Uri.parse(url),
        headers: headers,
        body: jsonEncode(body),
      );

      debugPrint("🔁 Response Status Code: ${response.statusCode}");
      debugPrint("📩 Response Body: ${response.body}");

      // Eğer token geçersiz veya süresi dolmuşsa 401 dönebilir, o zaman refresh ile tekrar dene
      if (response.statusCode == 401) {
        debugPrint("401 Unauthorized alındı, token yenileme denenecek...");
        token = await _refreshToken();
        if (token == null) {
          await _redirectToLogin(context);
          return {
            "error": "Token yenileme başarısız. Giriş yapmanız gerekiyor."
          };
        }

        headers["Authorization"] = "Bearer $token";

        final retryResponse = await http.post(
          Uri.parse(url),
          headers: headers,
          body: jsonEncode(body),
        );

        debugPrint(
            "🔁 Retry Response Status Code: ${retryResponse.statusCode}");
        debugPrint("📩 Retry Response Body: ${retryResponse.body}");

        if (retryResponse.statusCode == 200) {
          return jsonDecode(retryResponse.body);
        } else {
          return {
            "error":
                "Hata Kodu: ${retryResponse.statusCode}. Mesaj: ${retryResponse.body}"
          };
        }
      }

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        return {
          "error": "Hata Kodu: ${response.statusCode}. Mesaj: ${response.body}",
        };
      }
    } catch (e) {
      return {"error": "İstek sırasında hata oluştu: $e"};
    }
  }

  bool _isTokenExpired(String token) {
    try {
      var decodedToken = jsonDecode(
          utf8.decode(base64.decode(base64.normalize(token.split('.')[1]))));
      int expiry = decodedToken['exp'];
      DateTime expiryDate = DateTime.fromMillisecondsSinceEpoch(expiry * 1000);
      return DateTime.now().isAfter(expiryDate);
    } catch (e) {
      print("Token parse error: $e");
      return true;
    }
  }

  Future<Map<String, dynamic>?> calculateRoute(
      double latitude,
      double longitude,
      int locationCount,
      int cityId,
      BuildContext context) async {
    return await postRequest(
      "/calculate_route",
      {
        "latitude": latitude,
        "longitude": longitude,
        "location_count": locationCount,
        "city_id": cityId,
      },
      context,
    );
  }

 
}
