import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'dart:io';
import 'package:path/path.dart';
import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';

class ApiProvider {
  static final ApiProvider _instance = ApiProvider._internal();
  factory ApiProvider() => _instance;
  ApiProvider._internal();

  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  Future<void> saveSupabaseCredentials() async {
    await _secureStorage.write(
      key: 'supabaseUrl',
      value: 'https://xuqybohvvankrdsdppat.supabase.co',
    );

    await _secureStorage.write(
      key: 'supabaseAnonKey',
      value:
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Inh1cXlib2h2dmFua3Jkc2RwcGF0Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3Mzk2OTQ3ODEsImV4cCI6MjA1NTI3MDc4MX0.nUCy9hXR-MocBduAHAXj_RodpdwJos_sV6uJM1SHOiU',
    );
  }

  Future<String?> getSupabaseUrl() async {
    return await _secureStorage.read(key: 'supabaseUrl');
  }

  Future<String?> getSupabaseAnonKey() async {
    return await _secureStorage.read(key: 'supabaseAnonKey');
  }

  final String baseUrl = 'http://192.168.1.26:5000';

  Future<String> getToken() async {
    String? accessToken = await _secureStorage.read(key: 'token');
    if (accessToken == null) throw Exception("Token bulunamadı");

    // JWT payload'ını decode et
    final parts = accessToken.split('.');
    if (parts.length != 3) throw Exception("Geçersiz token formatı");

    final payload = json.decode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );

    final exp = payload['exp'];
    final currentTime = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    if (exp < currentTime) {
      // Süresi dolmuş → refresh token ile yenileyelim
      return await _refreshAccessToken();
    }

    return accessToken;
  }

  Future<String> _refreshAccessToken() async {
    final refreshToken = await _secureStorage.read(key: 'refresh_token');
    if (refreshToken == null) throw Exception("Refresh token bulunamadı");

    final response = await http.post(
      Uri.parse('$baseUrl/auth/refresh'),
      headers: {
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'refresh_token': refreshToken}),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final newAccessToken = data['access_token'];
      final newRefreshToken = data['refresh_token'];

      // Token'ları sakla
      await _secureStorage.write(key: 'token', value: newAccessToken);
      await _secureStorage.write(key: 'refresh_token', value: newRefreshToken);

      return newAccessToken;
    } else {
      throw Exception("Token yenileme başarısız: ${response.body}");
    }
  }

  Uri getFetchCoordsUri({required int cityId}) {
    return Uri.parse("$baseUrl/fetch_coords?city_id=$cityId");
  }

  Uri getPlayRouteUri({
    required int routeId,
    required double currentLat,
    required double currentLng,
  }) {
    return Uri.parse(
        "$baseUrl/play_route?route_id=$routeId&current_latitude=$currentLat&current_longitude=$currentLng");
  }

  Uri getLoginUri() {
    return Uri.parse("$baseUrl/login");
  }

  Uri getRegisterUri() {
    return Uri.parse("$baseUrl/register");
  }

  Uri getUserProfileUri() {
    return Uri.parse("$baseUrl/get_user_profile");
  }

  // *** Yeni eklenen Authorized HTTP metotları ***

  Future<http.Response> authorizedGet(Uri uri) async {
    String token = await getToken();
    return await http.get(uri, headers: {'Authorization': 'Bearer $token'});
  }

  Future<http.Response> authorizedPost(Uri uri, {Object? body}) async {
    String token = await getToken();
    return await http.post(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: body != null ? jsonEncode(body) : null,
    );
  }

  Future<http.Response> authorizedPut(Uri uri, {Object? body}) async {
    String token = await getToken();
    return await http.put(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: body != null ? jsonEncode(body) : null,
    );
  }

  Future<http.Response> authorizedDelete(Uri uri) async {
    String token = await getToken();
    return await http.delete(uri, headers: {'Authorization': 'Bearer $token'});
  }

  // Örnek: getUserProfile fonksiyonunu güncelledim:
  Future<Map<String, dynamic>?> getUserProfile() async {
    final response = await authorizedGet(getUserProfileUri());

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to load user profile: ${response.statusCode}');
    }
  }

  Future<void> setApiKey() async {
    await _secureStorage.write(
      key: 'apiKey',
      value: 'AIzaSyD_xQJwsP5WZGsFYihJCK3qCzOyevmoku0',
    );
  }

  Future<String?> getApiKey() async {
    return await _secureStorage.read(key: 'apiKey');
  }

  Future<void> markVisited({
    required int coordId,
    String? postCaption,
    File? postImage,
  }) async {
    final uri = Uri.parse('$baseUrl/mark_visited');

    // Token'ı secure storage'dan al
    String token = await getToken();

    final request = http.MultipartRequest("POST", uri)
      ..headers["Authorization"] = "Bearer $token"
      ..fields["coord_id"] = coordId.toString();

    // Caption varsa ekle
    if (postCaption != null && postCaption.trim().isNotEmpty) {
      request.fields["post_caption"] = postCaption.trim();
    }

    // Fotoğraf varsa ekle
    if (postImage != null) {
      final fileName = basename(postImage.path);
      final mimeType = lookupMimeType(postImage.path) ?? 'image/jpeg';
      final mediaType = MediaType.parse(mimeType);

      final imageMultipart = await http.MultipartFile.fromPath(
        "post_image",
        postImage.path,
        contentType: mediaType,
        filename: fileName,
      );

      request.files.add(imageMultipart);
    }

    try {
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200 || response.statusCode == 201) {
        debugPrint('✅ Mark visited başarılı: $coordId');
      } else {
        debugPrint(
            '❌ Mark visited başarısız: ${response.statusCode} - ${response.body}');
        throw Exception('Mark visited failed: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint("🛑 Hata oluştu: $e");
      rethrow;
    }
  }
}
