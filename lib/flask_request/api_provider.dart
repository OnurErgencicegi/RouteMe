import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'dart:io';
import 'package:path/path.dart';
import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';

import 'supabase_auth_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class ApiProvider {
  static final ApiProvider _instance = ApiProvider._internal();
  factory ApiProvider() => _instance;
  ApiProvider._internal();

  final String baseUrl = 'http://10.83.248.157:5000';

  final SupabaseAuthService _authService = SupabaseAuthService();
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  Uri getFetchCoordsUri({required int cityId}) {
    final uri = Uri.parse("$baseUrl/fetch_coords?city_id=$cityId");
    debugPrint("🌐 [URI] getFetchCoordsUri: $uri");
    return uri;
  }

  /// 🔄 Toggle like (beğeni ekle/kaldır)
  Future<void> toggleLike(int? activityId) async {
    if (activityId == null) {
      debugPrint("🛑 [TOGGLE LIKE] activityId is null, skipping request.");
      return;
    }

    final uri = Uri.parse('$baseUrl/toggle_like');
    final body = {"activity_id": activityId};

    debugPrint("➡️ [TOGGLE LIKE] Sending request for activity_id: $activityId");

    try {
      final response = await authorizedPost(uri, body: body);

      if (response.statusCode == 200) {
        debugPrint("✅ [TOGGLE LIKE] Success for activity_id: $activityId");
      } else {
        debugPrint(
            "❌ [TOGGLE LIKE] Failed: ${response.statusCode} - ${response.body}");
        throw Exception('Like toggle failed: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint("🛑 [TOGGLE LIKE] Error: $e");
      rethrow;
    }
  }

  Uri getPlayRouteUri({
    required int routeId,
    required double currentLat,
    required double currentLng,
  }) {
    final uri = Uri.parse(
        "$baseUrl/play_route?route_id=$routeId&current_latitude=$currentLat&current_longitude=$currentLng");
    debugPrint("🌐 [URI] getPlayRouteUri: $uri");
    return uri;
  }

  Uri getLoginUri() {
    final uri = Uri.parse("$baseUrl/login");
    debugPrint("🌐 [URI] getLoginUri: $uri");
    return uri;
  }

  Uri getRegisterUri() {
    final uri = Uri.parse("$baseUrl/register");
    debugPrint("🌐 [URI] getRegisterUri: $uri");
    return uri;
  }

  Uri getUserProfileUri() {
    final uri = Uri.parse("$baseUrl/get_user_profile");
    debugPrint("🌐 [URI] getUserProfileUri: $uri");
    return uri;
  }

  /// 🔐 Token’ı SupabaseAuthService üzerinden al
  Future<String> getToken() async {
    final session = _authService.currentSession;
    final token = session?.accessToken;

    debugPrint(
        "🔑 [TOKEN] Current session token: ${token != null ? 'Exists ✅' : 'Null ❌'}");

    if (token == null) {
      debugPrint("🛑 [ERROR] Giriş yapılmamış ya da token alınamadı.");
      throw Exception("Giriş yapılmamış ya da token alınamadı.");
    }
    return token;
  }

  /// Google Maps API key’i secure storage’a kaydet
  Future<void> setApiKey(String apiKey) async {
    debugPrint("🔐 [SECURE STORAGE] Saving API Key...");
    await _secureStorage.write(key: 'apiKey', value: apiKey);
    debugPrint("✅ [SECURE STORAGE] API Key saved.");
  }

  /// Google Maps API key’i secure storage’dan oku
  Future<String?> getApiKey() async {
    final key = await _secureStorage.read(key: 'apiKey');
    debugPrint(
        "🔐 [SECURE STORAGE] Read API Key: ${key != null ? 'Exists ✅' : 'Null ❌'}");
    return key;
  }

  /// Authorization header hazırla
  Future<Map<String, String>> _getAuthHeaders({bool jsonContent = true}) async {
    final token = await getToken();
    final headers = <String, String>{
      'Authorization': 'Bearer $token',
    };
    if (jsonContent) {
      headers['Content-Type'] = 'application/json';
    }
    debugPrint("🧾 [HEADERS] Prepared headers: $headers");
    return headers;
  }

  /// 🔍 Explore feed çek
  Future<List<Map<String, dynamic>>> fetchExploreFeed() async {
    final uri = Uri.parse('$baseUrl/explore_feed');
    final response = await authorizedGet(uri);

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      // activities listesi dönecek
      final activities = List<Map<String, dynamic>>.from(data['activities']);
      debugPrint("✅ [EXPLORE_FEED] Activities fetched: ${activities.length}");
      return activities;
    } else {
      debugPrint(
          "❌ [EXPLORE_FEED] Failed to fetch: ${response.statusCode} - ${response.body}");
      throw Exception('Explore feed yüklenemedi: ${response.statusCode}');
    }
  }

  Future<http.Response> authorizedGet(Uri uri) async {
    debugPrint("➡️ [GET] Sending GET request to: $uri");
    final headers = await _getAuthHeaders();
    final response = await http.get(uri, headers: headers);
    debugPrint("⬅️ [GET] Response status: ${response.statusCode}");
    debugPrint("📦 [GET] Response body: ${response.body}");
    return response;
  }

  Future<http.Response> authorizedPost(Uri uri, {Object? body}) async {
    debugPrint("➡️ [POST] Sending POST request to: $uri");
    debugPrint(
        "📝 [POST] Request body: ${body != null ? jsonEncode(body) : 'empty'}");
    final headers = await _getAuthHeaders();
    final response = await http.post(
      uri,
      headers: headers,
      body: body != null ? jsonEncode(body) : null,
    );
    debugPrint("⬅️ [POST] Response status: ${response.statusCode}");
    debugPrint("📦 [POST] Response body: ${response.body}");
    return response;
  }

  Future<http.Response> authorizedPut(Uri uri, {Object? body}) async {
    debugPrint("➡️ [PUT] Sending PUT request to: $uri");
    debugPrint(
        "📝 [PUT] Request body: ${body != null ? jsonEncode(body) : 'empty'}");
    final headers = await _getAuthHeaders();
    final response = await http.put(
      uri,
      headers: headers,
      body: body != null ? jsonEncode(body) : null,
    );
    debugPrint("⬅️ [PUT] Response status: ${response.statusCode}");
    debugPrint("📦 [PUT] Response body: ${response.body}");
    return response;
  }

  Future<http.Response> authorizedDelete(Uri uri) async {
    debugPrint("➡️ [DELETE] Sending DELETE request to: $uri");
    final headers = await _getAuthHeaders(jsonContent: false);
    final response = await http.delete(uri, headers: headers);
    debugPrint("⬅️ [DELETE] Response status: ${response.statusCode}");
    debugPrint("📦 [DELETE] Response body: ${response.body}");
    return response;
  }

  Future<Map<String, dynamic>?> getUserProfile() async {
    debugPrint("👤 [PROFILE] Fetching user profile...");
    final response = await authorizedGet(getUserProfileUri());

    if (response.statusCode == 200) {
      debugPrint("✅ [PROFILE] User profile loaded successfully.");
      return jsonDecode(response.body);
    } else {
      debugPrint(
          "🛑 [PROFILE] Failed to load user profile: ${response.statusCode}");
      throw Exception('Failed to load user profile: ${response.statusCode}');
    }
  }

  Future<Map<String, dynamic>?> calculateRoute(
    double latitude,
    double longitude,
    int locationCount,
    int cityId,
  ) async {
    final uri = Uri.parse('$baseUrl/calculate_route');
    final response = await authorizedPost(uri, body: {
      "latitude": latitude,
      "longitude": longitude,
      "location_count": locationCount,
      "city_id": cityId,
    });

    if (response.statusCode == 200) {
      debugPrint("✅ [CALCULATE_ROUTE] Route calculated successfully.");
      return jsonDecode(response.body);
    } else {
      debugPrint(
          "❌ [CALCULATE_ROUTE] Failed: ${response.statusCode} - ${response.body}");
      return null;
    }
  }

  Future<void> markVisited({
    required int coordId,
    String? postCaption,
    File? postImage,
  }) async {
    debugPrint("📍 [MARK VISITED] Marking coord $coordId as visited...");
    final uri = Uri.parse('$baseUrl/mark_visited');
    final token = await getToken();

    final request = http.MultipartRequest("POST", uri)
      ..headers["Authorization"] = "Bearer $token"
      ..fields["coord_id"] = coordId.toString();

    if (postCaption != null && postCaption.trim().isNotEmpty) {
      request.fields["post_caption"] = postCaption.trim();
      debugPrint("📝 [MARK VISITED] Adding caption: ${postCaption.trim()}");
    }

    if (postImage != null) {
      final fileName = basename(postImage.path);
      final mimeType = lookupMimeType(postImage.path) ?? 'image/jpeg';
      final mediaType = MediaType.parse(mimeType);
      debugPrint(
          "🖼️ [MARK VISITED] Adding image: $fileName, mimeType: $mimeType");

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
        debugPrint('✅ [MARK VISITED] Success: $coordId');
      } else {
        debugPrint(
            '❌ [MARK VISITED] Failed: ${response.statusCode} - ${response.body}');
        throw Exception('Mark visited failed: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint("🛑 [MARK VISITED] Error occurred: $e");
      rethrow;
    }
  }
}
