import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'dart:io';
import 'package:path/path.dart';
import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';

import 'supabase_auth_service.dart';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/comment_model.dart';
import 'notification_model.dart';

class ApiProvider {
  static final ApiProvider _instance = ApiProvider._internal();
  factory ApiProvider() => _instance;
  ApiProvider._internal();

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
  // 🔔 NOTIFICATION ACTIONS
  // ===========================================================================

  Future<NotificationsResponse?> getNotifications({
    int limit = 50,
    int offset = 0,
    bool onlyUnread = false,
    String filterType = 'all',
  }) async {
    final queryParams = {
      'limit': limit.toString(),
      'offset': offset.toString(),
      'only_unread': onlyUnread.toString(),
      'filter_type': filterType,
    };

    final uri = Uri.parse('$baseUrl/notification/get_notifications')
        .replace(queryParameters: queryParams);

    debugPrint(
        "📬 [NOTIFICATIONS] Fetching notifications... filter: $filterType");

    try {
      final response = await authorizedGet(uri);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final notificationsResponse = NotificationsResponse.fromJson(data);
        debugPrint(
            "✅ [NOTIFICATIONS] Fetched ${notificationsResponse.notifications.length} notifications");
        return notificationsResponse;
      } else {
        debugPrint(
            "❌ [NOTIFICATIONS] Failed: ${response.statusCode} - ${response.body}");
        return null;
      }
    } catch (e) {
      debugPrint("🛑 [NOTIFICATIONS] Error: $e");
      return null;
    }
  }

  Future<bool> markNotificationsAsRead(List<String> notificationIds) async {
    final uri = Uri.parse('$baseUrl/notification/mark_as_read');

    try {
      final response = await authorizedPost(uri, body: {
        "notification_ids": notificationIds,
      });

      return response.statusCode == 200;
    } catch (e) {
      debugPrint("🛑 [NOTIFICATIONS] Mark as read error: $e");
      return false;
    }
  }

  Future<bool> markAllNotificationsAsRead() async {
    final uri = Uri.parse('$baseUrl/notification/mark_all_as_read');

    try {
      final response = await authorizedPost(uri);
      return response.statusCode == 200;
    } catch (e) {
      debugPrint("🛑 [NOTIFICATIONS] Mark all as read error: $e");
      return false;
    }
  }

  Future<int> getUnreadNotificationCount() async {
    final uri = Uri.parse('$baseUrl/notification/unread_count');

    try {
      final response = await authorizedGet(uri);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['unread_count'] as int;
      }
      return 0;
    } catch (e) {
      debugPrint("🛑 [NOTIFICATIONS] Unread count error: $e");
      return 0;
    }
  }

  // ===========================================================================
  // 🌍 SOCIAL ACTIONS (LIKE & COMMENT)
  // ===========================================================================

  Future<void> toggleLike(int activityId) async {
    if (activityId == 0) {
      debugPrint("⚠️ [API] Activity ID 0 geldi, istek iptal edildi.");
      return;
    }

    final uri = Uri.parse('$baseUrl/toggle_like');

    try {
      final response =
          await authorizedPost(uri, body: {"activity_id": activityId});

      if (response.statusCode != 200) {
        throw Exception('Like toggle failed: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint("❌ [API] Bağlantı Hatası (Like): $e");
      rethrow;
    }
  }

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
        throw Exception('Yorum eklenemedi: ${response.statusCode}');
      }
    } catch (e) {
      rethrow;
    }
  }

  Future<List<Comment>?> getComments(int activityId,
      {int limit = 50, int offset = 0}) async {
    final uri = Uri.parse('$baseUrl/get_comments/$activityId')
        .replace(queryParameters: {
      'limit': limit.toString(),
      'offset': offset.toString(),
    });

    try {
      final response = await authorizedGet(uri);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List<dynamic> commentsList = data['comments'] ?? [];
        return commentsList.map((json) => Comment.fromJson(json)).toList();
      }
      return null;
    } catch (e) {
      debugPrint("🛑 [GET COMMENTS] Error: $e");
      return null;
    }
  }

  // ===========================================================================
  // 👥 FOLLOW ACTIONS
  // ===========================================================================

  Future<Map<String, dynamic>?> sendFollowRequest(String targetUserId) async {
    final uri = Uri.parse('$baseUrl/send_follow_request');

    try {
      final response = await authorizedPost(uri, body: {
        "following_id": targetUserId,
      });

      if (response.statusCode == 200 || response.statusCode == 201) {
        return jsonDecode(response.body);
      }
      return null;
    } catch (e) {
      debugPrint("❌ [FOLLOW] Error: $e");
      return null;
    }
  }

  Future<Map<String, dynamic>?> unfollow(String targetUserId) async {
    final uri = Uri.parse('$baseUrl/unfollow');

    try {
      final response = await authorizedPost(uri, body: {
        "following_id": targetUserId,
      });

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return null;
    } catch (e) {
      debugPrint("❌ [UNFOLLOW] Error: $e");
      return null;
    }
  }

  Future<bool> deleteNotification(String notificationId) async {
    final uri = Uri.parse('$baseUrl/notification/delete_notification');

    try {
      final response = await authorizedPost(uri, body: {
        "notification_id": notificationId,
      });
      return response.statusCode == 200;
    } catch (e) {
      debugPrint("🛑 [NOTIFICATIONS] Delete error: $e");
      return false;
    }
  }

  Future<Map<String, dynamic>?> acceptFollowRequest(
      String followerUserId) async {
    final uri = Uri.parse('$baseUrl/accept_follow_request');

    try {
      final response = await authorizedPost(uri, body: {
        "follower_id": followerUserId,
      });

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return null;
    } catch (e) {
      debugPrint("❌ [ACCEPT] Error: $e");
      return null;
    }
  }

  Future<String> checkFollowStatus(String targetUserId) async {
    final uri = Uri.parse('$baseUrl/check_follow_status/$targetUserId');

    try {
      final response = await authorizedGet(uri);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['follow_status'] ?? 'not_following';
      }
      return 'not_following';
    } catch (e) {
      debugPrint("❌ [CHECK] Error: $e");
      return 'not_following';
    }
  }

  // ===========================================================================
  // 🌍 EXPLORE & HOME FEED & VISIT PROFILE
  // ===========================================================================

  /// 🔍 Explore feed — sadece postImage'lı aktiviteler
  Future<List<ActivityModel>> fetchExploreFeed(
      {int limit = 20, int offset = 0}) async {
    try {
      debugPrint('🔍 [EXPLORE] Fetching feed: limit=$limit, offset=$offset');

      final uri =
          Uri.parse('$baseUrl/explore_feed?limit=$limit&offset=$offset');
      final response = await authorizedGet(uri);

      final data = jsonDecode(response.body);
      final activitiesJson = data['activities'] as List;

      final activities = <ActivityModel>[];
      for (var json in activitiesJson) {
        try {
          activities.add(ActivityModel.fromJson(json));
        } catch (e) {
          debugPrint('❌ [EXPLORE] Failed to parse activity: $e');
        }
      }

      debugPrint('✅ [EXPLORE] Returning ${activities.length} activities');
      return activities;
    } catch (e) {
      debugPrint('❌ [EXPLORE] Error: $e');
      rethrow;
    }
  }

  /// 🏠 Home feed — takip edilenlerin TÜM aktiviteleri (filtre yok)
  Future<List<ActivityModel>> fetchHomeFeed(
      {int limit = 20, int offset = 0}) async {
    try {
      debugPrint('🏠 [HOME] Fetching feed: limit=$limit, offset=$offset');

      final uri = Uri.parse('$baseUrl/home_feed?limit=$limit&offset=$offset');
      final response = await authorizedGet(uri);

      if (response.statusCode != 200) {
        debugPrint('❌ [HOME] Failed: ${response.statusCode}');
        return [];
      }

      final data = jsonDecode(response.body);
      final activitiesJson = data['activities'] as List;

      final activities = <ActivityModel>[];
      for (var json in activitiesJson) {
        try {
          activities.add(ActivityModel.fromJson(json));
        } catch (e) {
          debugPrint('❌ [HOME] Failed to parse activity: $e');
        }
      }

      debugPrint('✅ [HOME] Returning ${activities.length} activities');
      return activities;
    } catch (e) {
      debugPrint('❌ [HOME] Error: $e');
      rethrow;
    }
  }

  /// 🎯 Location'a göre aktiviteler (slider için)
  Future<List<ActivityModel>> fetchActivitiesByLocation({
    required int coordId,
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      debugPrint(
          '🎯 [LOCATION] coord_id=$coordId, limit=$limit, offset=$offset');

      final uri = Uri.parse(
          '$baseUrl/activities_by_location/$coordId?limit=$limit&offset=$offset');
      final response = await authorizedGet(uri);

      if (response.statusCode != 200) {
        return [];
      }

      final data = jsonDecode(response.body);
      final activitiesJson = data['activities'] as List;

      final activities = <ActivityModel>[];
      for (var json in activitiesJson) {
        try {
          activities.add(ActivityModel.fromJson(json));
        } catch (e) {
          debugPrint('❌ [LOCATION] Failed to parse activity: $e');
        }
      }

      return activities;
    } catch (e) {
      debugPrint('❌ [LOCATION] Error: $e');
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> visitUserProfile(String targetNickName) async {
    final uri = Uri.parse('$baseUrl/visit_user_profile/$targetNickName');

    try {
      final response = await authorizedGet(uri);

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return null;
    } catch (e) {
      debugPrint("🛑 [VISIT PROFILE] Error: $e");
      return null;
    }
  }

  // ===========================================================================
  // 🌍 ROUTES & MAPS
  // ===========================================================================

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
    }
    return null;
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
    debugPrint("➡️ [GET] $uri");
    final headers = await _getAuthHeaders();
    final response = await http.get(uri, headers: headers);
    debugPrint("⬅️ [GET] ${response.statusCode}");
    return response;
  }

  Future<http.Response> authorizedPost(Uri uri, {Object? body}) async {
    debugPrint("➡️ [POST] $uri");
    final headers = await _getAuthHeaders();
    final response = await http.post(
      uri,
      headers: headers,
      body: body != null ? jsonEncode(body) : null,
    );
    debugPrint("⬅️ [POST] ${response.statusCode}");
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
  // ===========================================================================
  // 🖼️ PROFILE IMAGE UPDATE (PFP & WP)
  // ===========================================================================

  /// Profil fotoğrafı (pfp) veya kapak fotoğrafı (wp) yükler.
  ///
  /// [imageType] → "pfp" veya "wp"
  ///
  /// Başarılıysa yeni public URL'i döner, hata olursa null döner.
  Future<String?> updateProfileImage({
    required File imageFile,
    required String imageType, // "pfp" | "wp"
  }) async {
    assert(
      imageType == "pfp" || imageType == "wp",
      "imageType yalnızca 'pfp' veya 'wp' olabilir",
    );

    final uri = Uri.parse('$baseUrl/update_profile_image');
    final token = await getToken();

    debugPrint("📤 [PROFILE IMAGE] Uploading $imageType → $uri");

    try {
      final fileName = basename(imageFile.path);
      final mimeType = lookupMimeType(imageFile.path) ?? 'image/jpeg';
      final mediaType = MediaType.parse(mimeType);

      final multipartRequest = http.MultipartRequest("POST", uri)
        ..headers["Authorization"] = "Bearer $token"
        ..fields["image_type"] = imageType
        ..files.add(
          await http.MultipartFile.fromPath(
            "image",
            imageFile.path,
            contentType: mediaType,
            filename: fileName,
          ),
        );

      final streamedResponse = await multipartRequest.send();
      final response = await http.Response.fromStream(streamedResponse);

      debugPrint("⬅️ [PROFILE IMAGE] Status: ${response.statusCode}");

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final newUrl = data["image_url"] as String?;
        debugPrint("✅ [PROFILE IMAGE] New URL: $newUrl");
        return newUrl;
      } else {
        debugPrint("❌ [PROFILE IMAGE] Failed: ${response.body}");
        return null;
      }
    } catch (e) {
      debugPrint("🛑 [PROFILE IMAGE] Error: $e");
      return null;
    }
  }
}
