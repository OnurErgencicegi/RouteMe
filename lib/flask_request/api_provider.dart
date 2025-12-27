import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'dart:io';
import 'package:path/path.dart';
import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';

import 'supabase_auth_service.dart';

// ✅ DotEnv (IP adresini çekmek için)
import 'package:flutter_dotenv/flutter_dotenv.dart';
// ✅ ActivityModel (Explore ve VisitProfile için)
import 'package:routeappyeni/social/funciton/activity_model.dart';

class ApiProvider {
  static final ApiProvider _instance = ApiProvider._internal();
  factory ApiProvider() => _instance;
  ApiProvider._internal();

  // API Base URL (.env yoksa varsayılan IP)
  final String baseUrl =
      dotenv.env['API_BASE_URL'] ?? 'http://192.168.50.44:5000';

  final SupabaseAuthService _authService = SupabaseAuthService();

  // ===========================================================================
  // 🔐 AUTH VE KAYIT İŞLEMLERİ
  // ===========================================================================

  Future<Map<String, dynamic>> loginSmart({
    required String identifier,
    required String password,
  }) async {
    final uri = Uri.parse('$baseUrl/auth/login_smart');
    debugPrint("➡️ [LOGIN SMART] Sending request to: $uri");

    try {
      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'identifier': identifier,
          'password': password,
        }),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        final errorData = jsonDecode(response.body);
        throw Exception(errorData['error'] ?? 'Giriş başarısız');
      }
    } catch (e) {
      debugPrint("🛑 [LOGIN SMART] Error: $e");
      rethrow;
    }
  }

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

  Future<void> resendCode(String email) async {
    final url = Uri.parse('$baseUrl/auth/resend_code');
    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email}),
      );
      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return;
      } else {
        throw Exception(data['error'] ?? "Bilinmeyen bir hata oluştu.");
      }
    } catch (e) {
      throw Exception("Bağlantı hatası: $e");
    }
  }

  Future<Map<String, dynamic>> verifyEmailCode({
    required String email,
    required String code,
    required String nickname,
    required String birthDate,
  }) async {
    final uri = Uri.parse('$baseUrl/auth/verify_email_code');

    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email,
        'code': code,
        'nickname': nickname,
        'birth_date': birthDate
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
  // 🌍 SOCIAL ACTIONS (LIKE & COMMENT) - GÜNCELLENMİŞ KISIM
  // ===========================================================================

  /// 🔄 Toggle like (Beğen/Beğenme)
  Future<void> toggleLike(int activityId) async {
    // 🔥 GÜVENLİK KONTROLÜ: ID 0 ise sunucuya gitme, 400 yersin.
    if (activityId == 0) {
      debugPrint("⚠️ [API] Uyarı: Activity ID 0 geldi, istek iptal edildi.");
      return;
    }

    final uri = Uri.parse('$baseUrl/toggle_like');
    // Backend "activity_id" bekliyor
    final body = {"activity_id": activityId};

    try {
      final response = await authorizedPost(uri, body: body);

      if (response.statusCode == 200) {
        debugPrint(
            "✅ [API] Like işlemi başarılı (ID: $activityId): ${response.body}");
      } else {
        debugPrint(
            "❌ [API] Like Hatası (Status ${response.statusCode}): ${response.body}");
        throw Exception('Like toggle failed: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint("❌ [API] Bağlantı Hatası (Like): $e");
      rethrow;
    }
  }

  /// 💬 Yorum Ekle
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

    try {
      final response = await authorizedPost(uri, body: body);

      if (response.statusCode == 200 || response.statusCode == 201) {
        return jsonDecode(response.body);
      } else {
        debugPrint("❌ Yorum Hatası: ${response.body}");
        throw Exception('Yorum eklenemedi: ${response.statusCode}');
      }
    } catch (e) {
      rethrow;
    }
  }

  // ===========================================================================
  // 🌍 EXPLORE & VISIT PROFILE
  // ===========================================================================

  /// 🔍 Explore feed çek (ACTIVITY MODEL LİSTESİ DÖNÜYOR)
  Future<List<ActivityModel>> fetchExploreFeed() async {
    final uri = Uri.parse('$baseUrl/explore_feed');
    final response = await authorizedGet(uri);

    if (response.statusCode == 200) {
      final jsonResponse = jsonDecode(response.body);
      // Backend { "activities": [...] } formatında dönüyor
      final List<dynamic> list = jsonResponse['activities'];

      // Map listesini Model listesine çeviriyoruz
      return list.map((json) => ActivityModel.fromJson(json)).toList();
    } else {
      throw Exception('Explore feed yüklenemedi: ${response.statusCode}');
    }
  }

  /// Profil Ziyareti
  Future<Map<String, dynamic>?> visitUserProfile(String targetNickName) async {
    final uri = Uri.parse('$baseUrl/visit_user_profile/$targetNickName');

    debugPrint("👀 [VISIT PROFILE] Fetching data for user: $targetNickName");

    try {
      final response = await authorizedGet(uri);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data;
      } else {
        debugPrint(
            "❌ [VISIT PROFILE] Failed: ${response.statusCode} - ${response.body}");
        return null;
      }
    } catch (e) {
      debugPrint("🛑 [VISIT PROFILE] Error: $e");
      return null;
    }
  }

  // ===========================================================================
  // 🌍 ROUTES & MAPS
  // ===========================================================================

  Uri getFetchCoordsUri({required int cityId}) {
    final uri = Uri.parse("$baseUrl/fetch_coords?city_id=$cityId");
    return uri;
  }

  Uri getPlayRouteUri({
    required int routeId,
    required double currentLat,
    required double currentLng,
  }) {
    return Uri.parse(
        "$baseUrl/play_route?route_id=$routeId&current_latitude=$currentLat&current_longitude=$currentLng");
  }

  Uri getUserProfileUri() {
    return Uri.parse("$baseUrl/get_user_profile");
  }

  Future<Map<String, dynamic>?> getUserProfile() async {
    final response = await authorizedGet(getUserProfileUri());

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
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
      return jsonDecode(response.body);
    } else {
      return null;
    }
  }

  Future<void> markVisited({
    required int coordId,
    String? postCaption,
    File? postImage,
  }) async {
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

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Mark visited failed: ${response.statusCode}');
    }
  }

  // ===========================================================================
  // 🔧 HTTP & AUTH HELPERS
  // ===========================================================================

  Future<String> getToken() async {
    final session = _authService.currentSession;
    final token = session?.accessToken;

    if (token == null) {
      throw Exception("Giriş yapılmamış ya da token alınamadı.");
    }
    return token;
  }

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
    final headers = await _getAuthHeaders();
    return await http.put(
      uri,
      headers: headers,
      body: body != null ? jsonEncode(body) : null,
    );
  }

  Future<http.Response> authorizedDelete(Uri uri) async {
    final headers = await _getAuthHeaders(jsonContent: false);
    return await http.delete(uri, headers: headers);
  }
}
