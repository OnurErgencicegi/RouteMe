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

  // Flask IP Adresin (Cihazına göre değişebilir, emülatörde 10.0.2.2, gerçek cihazda yerel IP)
  final String baseUrl = 'http://172.20.10.2:5000';

  final SupabaseAuthService _authService = SupabaseAuthService();
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  // ===========================================================================
  // 🔐 AUTH VE KAYIT İŞLEMLERİ (YENİ EKLENEN KISIM)
  // ===========================================================================

  /// 1. Akıllı Giriş (Email veya Nickname ile)
  Future<Map<String, dynamic>> loginSmart({
    required String identifier,
    required String password,
  }) async {
    // Flask'ta blueprint kullandığımız için '/auth' prefix'ini ekliyoruz
    final uri = Uri.parse('$baseUrl/auth/login_smart');

    debugPrint("➡️ [LOGIN SMART] Sending request to: $uri");
    debugPrint("📝 Data: $identifier");

    try {
      // Giriş yaparken Token olmadığı için 'authorizedPost' YERİNE düz http.post kullanıyoruz.
      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'identifier': identifier,
          'password': password,
        }),
      );

      debugPrint("⬅️ [LOGIN SMART] Status: ${response.statusCode}");

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        final errorData = jsonDecode(response.body);
        debugPrint("❌ [LOGIN SMART] Failed: ${response.body}");
        throw Exception(errorData['error'] ?? 'Giriş başarısız');
      }
    } catch (e) {
      debugPrint("🛑 [LOGIN SMART] Error: $e");
      rethrow;
    }
  }

// ApiProvider.dart içinde:

  // 1. Adım: Kaydı Başlat (Aynı kalıyor)
  Future<void> registerInit({
    required String email,
    required String password,
    required String nickname,
    required String birthDate,
  }) async {
    final uri = Uri.parse('$baseUrl/auth/register_init');

    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email,
        'password': password,
        'nickname': nickname,
        'birth_date': birthDate,
      }),
    );

    if (response.statusCode != 200) {
      final errorData = jsonDecode(response.body);
      throw Exception(errorData['error'] ?? 'Kayıt başlatılamadı');
    }
  }
// ApiProvider.dart içine:

// api_provider.dart

  Future<void> resendCode(String email) async {
    final url = Uri.parse(
        '$baseUrl/auth/resend_code'); // URL'nin doğru olduğundan emin ol

    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email}),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        // Başarılı
        return;
      } else {
        // Backend'den gelen hata mesajını fırlat
        throw Exception(data['error'] ?? "Bilinmeyen bir hata oluştu.");
      }
    } catch (e) {
      // Bağlantı hatası vs.
      throw Exception("Bağlantı hatası: $e");
    }
  }

  // 2. Adım: Kodu Doğrula ve Kaydet (GÜNCELLENDİ)
  Future<Map<String, dynamic>> verifyEmailCode({
    required String email,
    required String code,
    required String nickname, // <--- YENİ EKLENDİ
    required String birthDate, // <--- YENİ EKLENDİ
  }) async {
    final uri = Uri.parse('$baseUrl/auth/verify_email_code');

    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email,
        'code': code,
        'nickname': nickname, // Flask'a gönderiyoruz
        'birth_date': birthDate // Flask'a gönderiyoruz
      }),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      final errorData = jsonDecode(response.body);
      throw Exception(errorData['error'] ?? 'Kod hatalı');
    }
  }
  // ===========================================================================
  // 🌍 MEVCUT FONKSİYONLAR
  // ===========================================================================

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

  /// 💬 Yorum Ekle (Ana yorum veya Yanıt)
  Future<Map<String, dynamic>?> addComment({
    required int activityId,
    required String text,
    String? parentId,
  }) async {
    final uri = Uri.parse('$baseUrl/add_comment');

    final Map<String, dynamic> body = {
      "activity_id": activityId,
      "text": text,
    };

    if (parentId != null && parentId.isNotEmpty) {
      body["parent_id"] = parentId;
    }

    debugPrint(
        "➡️ [ADD COMMENT] Sending comment... Activity: $activityId, Parent: $parentId");

    try {
      final response = await authorizedPost(uri, body: body);

      if (response.statusCode == 200 || response.statusCode == 201) {
        debugPrint("✅ [ADD COMMENT] Success: ${response.body}");
        return jsonDecode(response.body);
      } else {
        debugPrint(
            "❌ [ADD COMMENT] Failed: ${response.statusCode} - ${response.body}");
        throw Exception('Yorum eklenemedi: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint("🛑 [ADD COMMENT] Error: $e");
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
    return headers;
  }

  /// 🔍 Explore feed çek
  Future<List<Map<String, dynamic>>> fetchExploreFeed() async {
    final uri = Uri.parse('$baseUrl/explore_feed');
    final response = await authorizedGet(uri);

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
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
    return response;
  }

  Future<http.Response> authorizedPost(Uri uri, {Object? body}) async {
    debugPrint("➡️ [POST] Sending POST request to: $uri");
    final headers = await _getAuthHeaders();
    final response = await http.post(
      uri,
      headers: headers,
      body: body != null ? jsonEncode(body) : null,
    );
    debugPrint("⬅️ [POST] Response status: ${response.statusCode}");
    return response;
  }

  Future<http.Response> authorizedPut(Uri uri, {Object? body}) async {
    debugPrint("➡️ [PUT] Sending PUT request to: $uri");
    final headers = await _getAuthHeaders();
    final response = await http.put(
      uri,
      headers: headers,
      body: body != null ? jsonEncode(body) : null,
    );
    debugPrint("⬅️ [PUT] Response status: ${response.statusCode}");
    return response;
  }

  Future<http.Response> authorizedDelete(Uri uri) async {
    debugPrint("➡️ [DELETE] Sending DELETE request to: $uri");
    final headers = await _getAuthHeaders(jsonContent: false);
    final response = await http.delete(uri, headers: headers);
    debugPrint("⬅️ [DELETE] Response status: ${response.statusCode}");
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
    }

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
