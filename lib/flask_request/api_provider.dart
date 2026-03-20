import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:io';
import 'package:path/path.dart';
import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

  // ─────────────────────────────────────────────────────────────────────────
  // TOKEN MUTEX
  // Paralel istekler aynı anda refresh yapmaya çalışırsa
  // "refresh_token_already_used" hatası oluşur.
  // _refreshFuture ile sadece bir refresh aynı anda çalışır,
  // diğerleri onu bekler.
  // ─────────────────────────────────────────────────────────────────────────

  static Future<String>? _refreshFuture;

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
        'birth_date': birthDate,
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

    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return NotificationsResponse.fromJson(data);
      }
      return null;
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
    if (activityId == 0) return;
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
      final response =
          await authorizedPost(uri, body: {"following_id": targetUserId});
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
      final response =
          await authorizedPost(uri, body: {"following_id": targetUserId});
      if (response.statusCode == 200) return jsonDecode(response.body);
      return null;
    } catch (e) {
      debugPrint("❌ [UNFOLLOW] Error: $e");
      return null;
    }
  }

  Future<bool> deleteNotification(String notificationId) async {
    final uri = Uri.parse('$baseUrl/notification/delete_notification');
    try {
      final response =
          await authorizedPost(uri, body: {"notification_id": notificationId});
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
      final response =
          await authorizedPost(uri, body: {"follower_id": followerUserId});
      if (response.statusCode == 200) return jsonDecode(response.body);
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

  Future<List<ActivityModel>> fetchExploreFeed(
      {int limit = 20, int offset = 0}) async {
    try {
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
          debugPrint('❌ [EXPLORE] parse: $e');
        }
      }
      return activities;
    } catch (e) {
      debugPrint('❌ [EXPLORE] Error: $e');
      rethrow;
    }
  }

  Future<List<ActivityModel>> fetchHomeFeed(
      {int limit = 20, int offset = 0}) async {
    try {
      final uri = Uri.parse('$baseUrl/home_feed?limit=$limit&offset=$offset');
      final response = await authorizedGet(uri);
      if (response.statusCode != 200) return [];
      final data = jsonDecode(response.body);
      final activitiesJson = data['activities'] as List;
      final activities = <ActivityModel>[];
      for (var json in activitiesJson) {
        try {
          activities.add(ActivityModel.fromJson(json));
        } catch (e) {
          debugPrint('❌ [HOME] parse: $e');
        }
      }
      return activities;
    } catch (e) {
      debugPrint('❌ [HOME] Error: $e');
      rethrow;
    }
  }

  Future<ActivityModel?> fetchActivityById(int activityId) async {
    try {
      final uri = Uri.parse('$baseUrl/fetch_coords/activity/$activityId');
      final response = await authorizedGet(uri);
      if (response.statusCode == 404) return null;
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return ActivityModel.fromJson(data['activity'] as Map<String, dynamic>);
      }
      throw Exception(
          'fetchActivityById HTTP ${response.statusCode}: ${response.body}');
    } catch (e) {
      debugPrint('❌ [ACTIVITY BY ID] Error: $e');
      rethrow;
    }
  }

  Future<List<ActivityModel>> fetchActivitiesByLocation({
    required int coordId,
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      final uri = Uri.parse(
          '$baseUrl/activities_by_location/$coordId?limit=$limit&offset=$offset');
      final response = await authorizedGet(uri);
      if (response.statusCode != 200) return [];
      final data = jsonDecode(response.body);
      final activitiesJson = data['activities'] as List;
      final activities = <ActivityModel>[];
      for (var json in activitiesJson) {
        try {
          activities.add(ActivityModel.fromJson(json));
        } catch (e) {
          debugPrint('❌ [LOCATION] parse: $e');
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
      if (response.statusCode == 200) return jsonDecode(response.body);
      return null;
    } catch (e) {
      debugPrint("🛑 [VISIT PROFILE] Error: $e");
      return null;
    }
  }

  // ===========================================================================
  // 🏠 MAINPAGE
  // ===========================================================================

  /// Ana sayfa verisi: şehirdeki son rotalar, en popüler yerler, leaderboard.
  /// [cityId] null geçilirse backend tüm Türkiye genelinde döner.
  Future<Map<String, dynamic>?> fetchMainpageData({int? cityId}) async {
    String url = '$baseUrl/mainpage_data';
    if (cityId != null) url += '?city_id=$cityId';

    final uri = Uri.parse(url);
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      debugPrint('❌ [MAINPAGE] fetchMainpageData error: $e');
      return null;
    }
  }

  // ===========================================================================
  // ❤️ WISHLIST
  // ===========================================================================

  Future<bool?> toggleWishlist(int coordId) async {
    final uri = Uri.parse('$baseUrl/wishlist/toggle');
    try {
      final response = await authorizedPost(uri, body: {'coord_id': coordId});
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return data['wishlisted'] as bool;
      }
      return null;
    } catch (e) {
      debugPrint('❌ [WISHLIST] toggle error: $e');
      return null;
    }
  }

  Future<bool> checkWishlist(int coordId) async {
    final uri = Uri.parse('$baseUrl/wishlist/check/$coordId');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['wishlisted'] as bool? ?? false;
      }
      return false;
    } catch (e) {
      debugPrint('❌ [WISHLIST] check error: $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> fetchMyWishlist(
      {int limit = 50, int offset = 0}) async {
    final uri =
        Uri.parse('$baseUrl/wishlist/my_list?limit=$limit&offset=$offset');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return List<Map<String, dynamic>>.from(data['wishlist'] ?? []);
      }
      return [];
    } catch (e) {
      debugPrint('❌ [WISHLIST] my_list error: $e');
      return [];
    }
  }

  Future<Set<int>> fetchWishlistCoordIds({int? cityId}) async {
    String url = '$baseUrl/wishlist/coord_ids';
    if (cityId != null) url += '?city_id=$cityId';

    final uri = Uri.parse(url);
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data['coord_ids'] as List? ?? [];
        return list.map((e) => (e as num).toInt()).toSet();
      }
      return {};
    } catch (e) {
      debugPrint('❌ [WISHLIST] fetchWishlistCoordIds error: $e');
      return {};
    }
  }

  // ===========================================================================
  // 🌍 ROUTES & MAPS
  // ===========================================================================

  Uri getFetchCoordsUri({required int cityId}) =>
      Uri.parse('$baseUrl/fetch_coords?city_id=$cityId');

  Uri getFetchPeopleCoordsUri({required int cityId}) =>
      Uri.parse('$baseUrl/fetch_people_coords?city_id=$cityId');

  Uri getPlayRouteUri({required int routeId}) =>
      Uri.parse('$baseUrl/play_route?route_id=$routeId');

  Uri getUserProfileUri() => Uri.parse('$baseUrl/get_user_profile');

  Future<Map<String, dynamic>?> getUserProfile() async {
    final response = await authorizedGet(getUserProfileUri());
    if (response.statusCode == 200) return jsonDecode(response.body);
    throw Exception('Failed to load user profile: ${response.statusCode}');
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
    if (response.statusCode == 200) return jsonDecode(response.body);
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
      request.files.add(await http.MultipartFile.fromPath(
        "post_image",
        postImage.path,
        contentType: mediaType,
        filename: fileName,
      ));
    }

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Mark visited failed: ${response.statusCode}');
    }
  }

  Future<Map<String, dynamic>?> createUserCoord({
    required String name,
    required double latitude,
    required double longitude,
    required int cityId,
    String? postCaption,
    File? postImage,
  }) async {
    final uri = Uri.parse('$baseUrl/create_user_coord');
    final token = await getToken();

    debugPrint(
        "📍 [CREATE_USER_COORD] name=$name lat=$latitude lng=$longitude city=$cityId");

    final request = http.MultipartRequest("POST", uri)
      ..headers["Authorization"] = "Bearer $token"
      ..fields["name"] = name
      ..fields["latitude"] = latitude.toString()
      ..fields["longitude"] = longitude.toString()
      ..fields["city_id"] = cityId.toString();

    if (postCaption != null && postCaption.trim().isNotEmpty) {
      request.fields["post_caption"] = postCaption.trim();
    }

    if (postImage != null) {
      final fileName = basename(postImage.path);
      final mimeType = lookupMimeType(postImage.path) ?? 'image/jpeg';
      final mediaType = MediaType.parse(mimeType);
      request.files.add(await http.MultipartFile.fromPath(
        "post_image",
        postImage.path,
        contentType: mediaType,
        filename: fileName,
      ));
    }

    final streamedResponse =
        await request.send().timeout(const Duration(seconds: 30));
    final response = await http.Response.fromStream(streamedResponse);

    debugPrint("⬅️ [CREATE_USER_COORD] ${response.statusCode}");

    if (response.statusCode == 200 || response.statusCode == 201) {
      return jsonDecode(response.body);
    }

    debugPrint("❌ [CREATE_USER_COORD] body: ${response.body}");
    throw Exception('createUserCoord failed: ${response.statusCode}');
  }

  // ===========================================================================
  // 🔧 HTTP & AUTH HELPERS
  // ===========================================================================

  /// Token yönetimi:
  /// - Token expire yakınsa (300sn) refresh yapılır.
  /// - Paralel istekler aynı anda refresh yapmaz (mutex: _refreshFuture).
  ///   İkinci istek birincinin tamamlanmasını bekler → "refresh_token_already_used" önlenir.
  /// - Refresh başarısız olursa oturum sonlandırılır.
  Future<String> getToken() async {
    final supabase = Supabase.instance.client;
    final session = supabase.auth.currentSession;

    if (session == null) {
      throw Exception("Giriş yapılmamış ya da token alınamadı.");
    }

    final expiresAt = session.expiresAt;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    // Token expire yakın değilse direkt döndür
    if (expiresAt == null || expiresAt - now >= 300) {
      return session.accessToken;
    }

    // Refresh gerekiyor — mutex ile tek seferlik yap
    debugPrint(
        "⚠️ Token expire yakın (${expiresAt - now}sn kaldı), refresh yapılıyor...");

    // Başka bir refresh zaten devam ediyorsa onu bekle
    if (_refreshFuture != null) {
      debugPrint("⏳ Başka bir refresh bekleniyor...");
      return await _refreshFuture!;
    }

    // Yeni refresh başlat
    _refreshFuture = _doRefresh(supabase);
    try {
      final token = await _refreshFuture!;
      return token;
    } finally {
      _refreshFuture = null; // kilidi her koşulda aç
    }
  }

  Future<String> _doRefresh(SupabaseClient supabase) async {
    try {
      final refreshed = await supabase.auth.refreshSession();
      final newToken = refreshed.session?.accessToken;
      if (newToken == null) throw Exception("Token refresh başarısız.");
      debugPrint("✅ Token refresh başarılı.");
      return newToken;
    } catch (e) {
      debugPrint("❌ Refresh başarısız, oturum sonlandırılıyor: $e");
      await supabase.auth.signOut();
      throw Exception("Oturum süresi doldu. Tekrar giriş yapın.");
    }
  }

  Future<Map<String, String>> _getAuthHeaders({bool jsonContent = true}) async {
    final token = await getToken();
    final headers = <String, String>{
      'Authorization': 'Bearer $token',
    };
    if (jsonContent) headers['Content-Type'] = 'application/json';
    return headers;
  }

  Future<http.Response> authorizedGet(Uri uri) async {
    debugPrint("➡️ [GET] $uri");
    final headers = await _getAuthHeaders();
    final response = await http.get(uri, headers: headers);

    if (response.statusCode == 200) {
      debugPrint("⬅️ [GET] 200 OK");
    } else {
      debugPrint("⬅️ [GET] ${response.statusCode} — $uri");
      debugPrint("⬅️ [GET] BODY: ${response.body}");
    }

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

    if (response.statusCode == 200 || response.statusCode == 201) {
      debugPrint("⬅️ [POST] ${response.statusCode} OK");
    } else {
      debugPrint("⬅️ [POST] ${response.statusCode} — $uri");
      debugPrint("⬅️ [POST] BODY: ${response.body}");
    }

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
  // 🗺️ ROUTE LIKES
  // ===========================================================================

  /// Rotayı beğen / beğeniyi kaldır (toggle).
  /// Döner: { liked: bool, like_count: int } veya null (hata).
  Future<Map<String, dynamic>?> toggleRouteLike(int routeId) async {
    final uri = Uri.parse('$baseUrl/route_likes/toggle');
    try {
      final response = await authorizedPost(uri, body: {'route_id': routeId});
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      debugPrint('❌ [ROUTE_LIKES] toggle error: $e');
      return null;
    }
  }

  /// Belirli bir rotanın beğeni durumunu ve sayısını döner.
  /// Döner: { liked: bool, like_count: int }
  Future<Map<String, dynamic>> checkRouteLike(int routeId) async {
    final uri = Uri.parse('$baseUrl/route_likes/check/$routeId');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return {'liked': false, 'like_count': 0};
    } catch (e) {
      debugPrint('❌ [ROUTE_LIKES] check error: $e');
      return {'liked': false, 'like_count': 0};
    }
  }

  /// Kullanıcının beğendiği rotaların listesini döner.
  Future<List<Map<String, dynamic>>> fetchLikedRoutes({
    int limit = 20,
    int offset = 0,
  }) async {
    final uri = Uri.parse(
        '$baseUrl/route_likes/my_liked_routes?limit=$limit&offset=$offset');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return List<Map<String, dynamic>>.from(data['routes'] ?? []);
      }
      return [];
    } catch (e) {
      debugPrint('❌ [ROUTE_LIKES] fetchLikedRoutes error: $e');
      return [];
    }
  }

  /// Bir rotanın beğeni sayısını döner.
  Future<int> fetchRouteLikeCount(int routeId) async {
    final uri = Uri.parse('$baseUrl/route_likes/count/$routeId');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return (data['like_count'] as num?)?.toInt() ?? 0;
      }
      return 0;
    } catch (e) {
      debugPrint('❌ [ROUTE_LIKES] count error: $e');
      return 0;
    }
  }

  // ===========================================================================
  // 🖼️ PROFILE IMAGE UPDATE
  // ===========================================================================

  Future<String?> updateProfileImage({
    required File imageFile,
    required String imageType,
  }) async {
    assert(imageType == "pfp" || imageType == "wp");
    final uri = Uri.parse('$baseUrl/update_profile_image');
    final token = await getToken();

    try {
      final fileName = basename(imageFile.path);
      final mimeType = lookupMimeType(imageFile.path) ?? 'image/jpeg';
      final mediaType = MediaType.parse(mimeType);

      final multipartRequest = http.MultipartRequest("POST", uri)
        ..headers["Authorization"] = "Bearer $token"
        ..fields["image_type"] = imageType
        ..files.add(await http.MultipartFile.fromPath(
          "image",
          imageFile.path,
          contentType: mediaType,
          filename: fileName,
        ));

      final streamedResponse = await multipartRequest.send();
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data["image_url"] as String?;
      }
      return null;
    } catch (e) {
      debugPrint("🛑 [PROFILE IMAGE] Error: $e");
      return null;
    }
  }
}
