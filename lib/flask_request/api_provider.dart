import 'package:routeappyeni/auth/guest.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:io';
import 'package:path/path.dart';
import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';
import 'package:routeappyeni/flask_request/supabase_auth_service.dart';
import 'package:routeappyeni/globals.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/comment_model.dart';
import 'notification_model.dart';
import 'package:routeappyeni/auth/exceptions.dart';

// ── Feed parse isolate fonksiyonları (top-level zorunlu) ─────────────────────
// compute() Dart isolate'ında çalıştırır; UI thread bloke olmaz.
List<ActivityModel> _parseActivityList(List<dynamic> json) => json
    .map((e) {
      try {
        return ActivityModel.fromJson(e as Map<String, dynamic>);
      } catch (_) {
        return null;
      }
    })
    .whereType<ActivityModel>()
    .toList();

class ApiProvider {
  static final ApiProvider _instance = ApiProvider._internal();
  factory ApiProvider() => _instance;
  ApiProvider._internal();

  // ── Base URL ───────────────────────────────────────────────────────────────
  // Fallback olarak http:// içeren bir adres BIRAKMIYORUZ.
  // Env eksikse uygulama debug'da hemen crash eder, production'a geçemez.
  // Bu sayede şifresiz trafik riski ortadan kalkar.
  final String baseUrl = () {
    // --dart-define=API_BASE_URL=... verilirse .env'deki değerin önüne geçer
    // (ör. emülatörde yerel API: http://10.0.2.2:8000).
    const fromDefine = String.fromEnvironment('API_BASE_URL');
    final url = fromDefine.isNotEmpty ? fromDefine : dotenv.env['API_BASE_URL'];
    assert(
      // 'https://' yerine sadece 'http' ile başlamasını kontrol ediyoruz.
      // Bu sayede hem http:// hem de https:// kabul edilmiş oluyor.
      url != null && url.isNotEmpty && url.startsWith('http'),
      'API_BASE_URL tanımlanmamış veya geçerli bir URL değil. '
      '.env dosyasını kontrol edin.',
    );
    return url!;
  }();

  static Future<String>? _refreshFuture;

  // ── Singleton HTTP client ──────────────────────────────────────────────────
  // Tüm uygulama boyunca tek bir client kullanılır.
  // TCP bağlantıları keep-alive ile yeniden kullanılır.
  // Logout'ta _client.close() çağrılmalıdır.
  static final http.Client _client = http.Client();

  // ── Timeout sabitleri ──────────────────────────────────────────────────────
  static const _defaultTimeout = Duration(seconds: 15);
  static const _uploadTimeout = Duration(seconds: 45);

  // ===========================================================================
  // 🔐 AUTH
  // ===========================================================================
  Future<bool> softDeleteCoord({
    required int coordId,
    required int cityId,
  }) async {
    final uri = Uri.parse(
      '$baseUrl/fetch_coords/coord/$coordId?city_id=$cityId',
    );
    try {
      final response = await authorizedDelete(uri);
      if (kDebugMode) {
        debugPrint('🗑️ [SOFT_DELETE] status: ${response.statusCode}');
        debugPrint('🗑️ [SOFT_DELETE] body: ${response.body}');
      }
      return response.statusCode == 200;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [SOFT_DELETE_COORD] $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> requestAccountDeletion() async {
    final token = await SupabaseAuthService().getValidAccessToken();
    if (token == null) return null;
    final response = await _client.post(
      Uri.parse('$baseUrl/auth/request_deletion'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    ).timeout(_defaultTimeout);

    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    return null;
  }

  Future<bool> deactivateAccount() async {
    final token = await SupabaseAuthService().getValidAccessToken();
    if (token == null) return false;
    final response = await _client.post(
      Uri.parse('$baseUrl/auth/deactivate'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    ).timeout(_defaultTimeout);
    return response.statusCode == 200;
  }

  Future<bool> reactivateAccount() async {
    // Dondurulmuş kullanıcı — Supabase session hâlâ geçerli
    final token = Supabase.instance.client.auth.currentSession?.accessToken;
    if (token == null) return false;
    final response = await _client.post(
      Uri.parse('$baseUrl/auth/reactivate'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    ).timeout(_defaultTimeout);
    return response.statusCode == 200;
  }

  /// Mekânın Vikipedi özeti. Yanıt gelirse {found: bool, title, extract,
  /// image_url, page_url, source, license, lang}; ağ ya da sunucu hatasında
  /// null döner.
  Future<Map<String, dynamic>?> getCoordWiki({
    required int coordId,
    required String lang,
  }) async {
    final uri = Uri.parse('$baseUrl/coord_wiki/$coordId')
        .replace(queryParameters: {'lang': lang});
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return data is Map<String, dynamic> ? data : null;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [COORD_WIKI] $e');
      return null;
    }
  }

  /// Bir şehrin (cityId null ise tüm Türkiye'nin) rotaları. sort: 'newest'
  /// ya da 'liked'. Hata durumunda null döner.
  Future<List<Map<String, dynamic>>?> fetchRoutesList({
    int? cityId,
    String sort = 'newest',
    int limit = 50,
  }) async {
    final uri = Uri.parse('$baseUrl/routes_list').replace(queryParameters: {
      if (cityId != null) 'city_id': '$cityId',
      'sort': sort,
      'limit': '$limit',
    });
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      final list = (data is Map ? data['routes'] : null) as List?;
      return list
          ?.whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [ROUTES_LIST] $e');
      return null;
    }
  }

  Future<void> ping() async {
    try {
      final uri = Uri.parse('$baseUrl/health');
      await _client.get(uri).timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  Future<Map<String, dynamic>> loginSmart({
    required String identifier,
    required String password,
  }) async {
    final uri = Uri.parse('$baseUrl/auth/login_smart');
    try {
      final response = await _client
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'identifier': identifier, 'password': password}),
          )
          .timeout(_defaultTimeout);

      if (response.statusCode == 200) return jsonDecode(response.body);

      final errorData = jsonDecode(response.body);
      // FastAPI detail objesi veya string olabilir
      final detail = errorData['detail'];

      if (response.statusCode == 403 && detail is Map) {
        final code = detail['error_code'] as String?;
        if (code == 'ACCOUNT_BANNED') {
          throw BannedAccountException(
            bannedUntil: detail['banned_until'] as String?,
          );
        }
      }

      final message = detail is String
          ? detail
          : (detail is Map ? detail['message'] : null) ?? 'Giriş başarısız';
      throw Exception(message);
    } catch (e) {
      if (kDebugMode) debugPrint("🛑 [LOGIN SMART] $e");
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
    final response = await _client
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email,
            'password': password,
            'nickname': nickname,
            'birth_date': birthDate,
          }),
        )
        .timeout(_defaultTimeout);
    if (response.statusCode != 200) {
      final errorData = jsonDecode(response.body);
      throw Exception(errorData['error'] ?? 'Kayıt başlatılamadı');
    }
  }

  Future<void> resendCode(String email) async {
    final url = Uri.parse('$baseUrl/auth/resend_code');
    try {
      final response = await _client
          .post(
            url,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email}),
          )
          .timeout(_defaultTimeout);
      final data = jsonDecode(response.body);
      if (response.statusCode == 200) return;
      throw Exception(data['error'] ?? "Bilinmeyen bir hata oluştu.");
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
    final response = await _client
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email,
            'code': code,
            'nickname': nickname,
            'birth_date': birthDate,
          }),
        )
        .timeout(_defaultTimeout);
    if (response.statusCode == 200) return jsonDecode(response.body);
    final errorData = jsonDecode(response.body);
    throw Exception(errorData['error'] ?? 'Kod hatalı');
  }

  // ===========================================================================
  // 🔔 NOTIFICATIONS
  // ===========================================================================

  Future<NotificationsResponse?> getNotifications({
    int limit = 50,
    int offset = 0,
    bool onlyUnread = false,
    String filterType = 'all',
  }) async {
    final uri = Uri.parse('$baseUrl/notification/get_notifications')
        .replace(queryParameters: {
      'limit': limit.toString(),
      'offset': offset.toString(),
      'only_unread': onlyUnread.toString(),
      'filter_type': filterType,
    });
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        return NotificationsResponse.fromJson(jsonDecode(response.body));
      }
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint("🛑 [NOTIFICATIONS] $e");
      return null;
    }
  }

  Future<bool> markNotificationsAsRead(List<String> notificationIds) async {
    final uri = Uri.parse('$baseUrl/notification/mark_as_read');
    try {
      final response = await authorizedPost(uri,
          body: {"notification_ids": notificationIds});
      return response.statusCode == 200;
    } catch (e) {
      if (kDebugMode) debugPrint("🛑 [NOTIFICATIONS] mark_as_read: $e");
      return false;
    }
  }

  Future<bool> markAllNotificationsAsRead() async {
    final uri = Uri.parse('$baseUrl/notification/mark_all_as_read');
    try {
      final response = await authorizedPost(uri);
      return response.statusCode == 200;
    } catch (e) {
      if (kDebugMode) debugPrint("🛑 [NOTIFICATIONS] mark_all: $e");
      return false;
    }
  }

  Future<int> getUnreadNotificationCount() async {
    final uri = Uri.parse('$baseUrl/notification/unread_count');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        return jsonDecode(response.body)['unread_count'] as int;
      }
      return 0;
    } catch (e) {
      if (kDebugMode) debugPrint("🛑 [NOTIFICATIONS] unread_count: $e");
      return 0;
    }
  }

  Future<bool> deleteNotification(String notificationId) async {
    final uri = Uri.parse('$baseUrl/notification/delete_notification');
    try {
      final response =
          await authorizedPost(uri, body: {"notification_id": notificationId});
      return response.statusCode == 200;
    } catch (e) {
      if (kDebugMode) debugPrint("🛑 [NOTIFICATIONS] delete: $e");
      return false;
    }
  }

  // ===========================================================================
  // 🌍 SOCIAL ACTIONS
  // ===========================================================================

  Future<void> toggleLike(int activityId) async {
    if (activityId == 0) return;
    final uri = Uri.parse('$baseUrl/toggle_like');
    try {
      final response =
          await authorizedPost(uri, body: {"activity_id": activityId});
      if (response.statusCode != 200 && response.statusCode != 201) {
        throw Exception('Like toggle failed: ${response.statusCode}');
      }
    } catch (e) {
      if (kDebugMode) debugPrint("❌ [LIKE] $e");
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> addComment({
    required int activityId,
    required String text,
    String? parentId,
  }) async {
    final uri = Uri.parse('$baseUrl/add_comment');
    final Map<String, dynamic> body = {"activity_id": activityId, "text": text};
    if (parentId != null && parentId.isNotEmpty) body["parent_id"] = parentId;
    try {
      final response = await authorizedPost(uri, body: body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return jsonDecode(response.body);
      }
      throw Exception('Yorum eklenemedi: ${response.statusCode}');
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
        final List<dynamic> list = data['comments'] ?? [];
        return list.map((j) => Comment.fromJson(j)).toList();
      }
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint("🛑 [GET COMMENTS] $e");
      return null;
    }
  }

  // ===========================================================================
  // 💬 COORD COMMENTS
  // ===========================================================================

  Future<Map<String, dynamic>?> addCoordComment({
    required int coordId,
    required String text,
    String commentType = 'coord_info',
    String? parentId, // int? → String?
  }) async {
    final uri = Uri.parse('$baseUrl/coord_comments/add');
    try {
      final Map<String, dynamic> body = {
        'coord_id': coordId,
        'text': text,
        'comment_type': commentType,
      };
      if (parentId != null) body['parent_id'] = parentId;
      final response = await authorizedPost(uri, body: body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return jsonDecode(response.body);
      }
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [COORD_COMMENTS] add: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> getCoordComments({
    required int coordId,
    String commentType = 'coord_info',
    int limit = 50,
    int offset = 0,
  }) async {
    final uri =
        Uri.parse('$baseUrl/coord_comments/$coordId').replace(queryParameters: {
      'type': commentType,
      'limit': limit.toString(),
      'offset': offset.toString(),
    });
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        return List<Map<String, dynamic>>.from(
            jsonDecode(response.body)['comments'] ?? []);
      }
      return [];
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [COORD_COMMENTS] get: $e');
      return [];
    }
  }

  // ===========================================================================
  // 💬 ERROR HANDLING
  // ===========================================================================

  Future<http.Response> _retryWithFreshToken(
    Future<http.Response> Function(Map<String, String> headers) doRequest,
  ) async {
    final headers1 = await _getAuthHeaders();
    final resp1 = await doRequest(headers1);

    // ── YENİ: 403 kontrolü ────────────────────────────────────────
    if (resp1.statusCode == 403) {
      _handle403(resp1.body);
      return resp1; // caller'a da dön ki UI bloke olmasın
    }
    // ─────────────────────────────────────────────────────────────

    if (resp1.statusCode != 401) return resp1;

    if (kDebugMode) debugPrint("🔄 401 → token yenileniyor...");
    try {
      final supabase = Supabase.instance.client;
      final refreshed = await supabase.auth.refreshSession();
      final newToken = refreshed.session?.accessToken;
      if (newToken == null) throw Exception("Zorla refresh başarısız.");
      final resp2 = await doRequest({
        'Authorization': 'Bearer $newToken',
        'Content-Type': 'application/json',
      });

      // ── YENİ: refresh sonrası da 403 olabilir ─────────────────
      if (resp2.statusCode == 403) {
        _handle403(resp2.body);
      }
      // ─────────────────────────────────────────────────────────

      return resp2;
    } catch (e) {
      if (kDebugMode) debugPrint("❌ Zorla refresh başarısız: $e");
      return resp1;
    }
  }

// ── Yardımcı ──────────────────────────────────────────────────────────────
  void _handle403(String responseBody) {
    try {
      final data = jsonDecode(responseBody) as Map<String, dynamic>;
      final code = data['error_code'] as String?;

      if (code == 'ACCOUNT_BANNED') {
        accountStatusNotifier.setBanned(
          until: data['banned_until'] as String?,
        );
      } else if (code == 'ACCOUNT_DELETED') {
        accountStatusNotifier.setDeleted();
      } else if (code == 'ACCOUNT_DEACTIVATED') {
        // AccountGate'in yakalaması için exception fırlat
        throw const DeactivatedAccountException();
      } else if (code == 'GUEST_NOT_ALLOWED') {
        // Misafir hesap isteyen bir işlem denedi: hesap oluşturmaya davet et.
        showAccountSheet();
      }
    } catch (e) {
      rethrow; // DeactivatedAccountException yukarı taşınsın
    }
  }
// ===========================================================================
  // DELETE COMMENT
  // ===========================================================================

  Future<bool> deleteComment({required String commentId}) async {
    final uri = Uri.parse('$baseUrl/delete_comment/$commentId');
    try {
      final response = await authorizedDelete(uri);
      if (response.statusCode == 200) return true;
      throw Exception('Yorum silinemedi: ${response.statusCode}');
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [DELETE_COMMENT] $e');
      rethrow;
    }
  }

  Future<bool> deleteCoordComment({required String commentId}) async {
    final uri = Uri.parse('$baseUrl/coord_comments/$commentId');
    try {
      final response = await authorizedDelete(uri);
      if (response.statusCode == 200) return true;
      throw Exception('Yorum silinemedi: ${response.statusCode}');
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [COORD_COMMENTS] delete: $e');
      rethrow;
    }
  }

  // ===========================================================================
  // 📍 COORD INFO
  // ===========================================================================

  Future<Map<String, dynamic>?> getCoordInfo(int coordId) async {
    final uri = Uri.parse('$baseUrl/coord_info/$coordId');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) return jsonDecode(response.body);
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [COORD_INFO] get: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> submitCoordInfo({
    required int coordId,
    required String description,
    List<File> photos = const [],
  }) async {
    final uri = Uri.parse('$baseUrl/coord_info/submit');
    final token = await getToken();
    try {
      final request = http.MultipartRequest('POST', uri)
        ..headers['Authorization'] = 'Bearer $token'
        ..fields['coord_id'] = coordId.toString()
        ..fields['description'] = description;

      for (int i = 0; i < photos.length && i < 10; i++) {
        final f = photos[i];
        final mimeType = lookupMimeType(f.path) ?? 'image/jpeg';
        request.files.add(await http.MultipartFile.fromPath(
          'photos',
          f.path,
          contentType: MediaType.parse(mimeType),
          filename: basename(f.path),
        ));
      }

      final streamed = await _client.send(request).timeout(_uploadTimeout);
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return jsonDecode(response.body);
      }
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [COORD_INFO] submit: $e');
      return null;
    }
  }

  // ===========================================================================
  // 📊 COORD STATUS
  // ===========================================================================

  Future<Map<String, dynamic>?> getCoordStatus(int coordId) async {
    final uri = Uri.parse('$baseUrl/coord_status/$coordId');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) return jsonDecode(response.body);
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [COORD_STATUS] $e');
      return null;
    }
  }

  // ===========================================================================
  // 🏢 BUSINESS CLAIM
  // ===========================================================================

  Future<bool> submitBusinessClaim({
    required int coordId,
    required String fullName,
    required String email,
    required String phone,
    required String businessName,
    File? document,
  }) async {
    final uri = Uri.parse('$baseUrl/business_claim/submit');
    final token = await getToken();
    try {
      final request = http.MultipartRequest('POST', uri)
        ..headers['Authorization'] = 'Bearer $token'
        ..fields['coord_id'] = coordId.toString()
        ..fields['full_name'] = fullName
        ..fields['email'] = email
        ..fields['phone'] = phone
        ..fields['business_name'] = businessName;

      if (document != null) {
        final mimeType = lookupMimeType(document.path) ?? 'application/pdf';
        request.files.add(await http.MultipartFile.fromPath(
          'document',
          document.path,
          contentType: MediaType.parse(mimeType),
          filename: basename(document.path),
        ));
      }

      final streamed = await _client.send(request).timeout(_uploadTimeout);
      final response = await http.Response.fromStream(streamed);
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [BUSINESS_CLAIM] $e');
      return false;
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
      if (kDebugMode) debugPrint("❌ [FOLLOW] $e");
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
      if (kDebugMode) debugPrint("❌ [UNFOLLOW] $e");
      return null;
    }
  }

  Future<Map<String, dynamic>?> removeFollower(String followerUserId) async {
    final uri = Uri.parse('$baseUrl/remove_follower');
    try {
      final response =
          await authorizedPost(uri, body: {"follower_id": followerUserId});
      if (response.statusCode == 200) return jsonDecode(response.body);
      if (kDebugMode) debugPrint("❌ [REMOVE_FOLLOWER] ${response.statusCode}");
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint("❌ [REMOVE_FOLLOWER] $e");
      return null;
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
      if (kDebugMode) debugPrint("❌ [ACCEPT] $e");
      return null;
    }
  }

  Future<String> checkFollowStatus(String targetUserId) async {
    final uri = Uri.parse('$baseUrl/check_follow_status/$targetUserId');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        return jsonDecode(response.body)['follow_status'] ?? 'not_following';
      }
      return 'not_following';
    } catch (e) {
      if (kDebugMode) debugPrint("❌ [CHECK FOLLOW] $e");
      return 'not_following';
    }
  }

  // ===========================================================================
  // 🌍 EXPLORE & HOME FEED
  // ===========================================================================

// lib/flask_request/api_provider.dart
// Feed + Activity metodları — diğer metodlar değişmedi.

// ─── Sabitler (sınıf içinde static const) ─────────────────────────────────────
  static const _kFeedTimeout = Duration(seconds: 10);
  static const _kComputeThreshold = 50;

// ─── Home Feed ─────────────────────────────────────────────────────────────────

  /// Başarısız olursa boş liste döner — exception fırlatmaz.
  Future<List<ActivityModel>> fetchHomeFeed({
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/home_feed?limit=$limit&offset=$offset');
      final response = await authorizedGet(uri).timeout(_kFeedTimeout);

      if (response.statusCode != 200) {
        if (kDebugMode) debugPrint('⚠️ [HOME] HTTP ${response.statusCode}');
        return [];
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final json = (data['activities'] as List<dynamic>?) ?? [];
      if (json.isEmpty) return [];

      return json.length > _kComputeThreshold
          ? await compute(_parseActivityList, json)
          : _parseActivityList(json);
    } on TimeoutException {
      if (kDebugMode) debugPrint('⏱ [HOME] Timeout — offset: $offset');
      return [];
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [HOME] $e');
      return [];
    }
  }

// ─── Explore Feed ──────────────────────────────────────────────────────────────

  /// Başarısız olursa boş liste döner — exception fırlatmaz.
  Future<List<ActivityModel>> fetchExploreFeed({
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      final uri =
          Uri.parse('$baseUrl/explore_feed?limit=$limit&offset=$offset');
      final response = await authorizedGet(uri).timeout(_kFeedTimeout);

      if (response.statusCode != 200) {
        if (kDebugMode) debugPrint('⚠️ [EXPLORE] HTTP ${response.statusCode}');
        return [];
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final json = (data['activities'] as List<dynamic>?) ?? [];
      if (json.isEmpty) return [];

      return json.length > _kComputeThreshold
          ? await compute(_parseActivityList, json)
          : _parseActivityList(json);
    } on TimeoutException {
      if (kDebugMode) debugPrint('⏱ [EXPLORE] Timeout — offset: $offset');
      return [];
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [EXPLORE] $e');
      return [];
    }
  }

// ─── Activities By Location ────────────────────────────────────────────────────

  /// Başarısız olursa boş liste döner — exception fırlatmaz.
  Future<List<ActivityModel>> fetchActivitiesByLocation({
    required int coordId,
    int limit = 20,
    int offset = 0,
  }) async {
    try {
      final uri = Uri.parse(
        '$baseUrl/activities_by_location/$coordId?limit=$limit&offset=$offset',
      );
      final response = await authorizedGet(uri).timeout(_kFeedTimeout);

      if (response.statusCode != 200) {
        if (kDebugMode) {
          debugPrint(
              '⚠️ [LOCATION] HTTP ${response.statusCode} — coordId: $coordId');
        }
        return [];
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final json = (data['activities'] as List<dynamic>?) ?? [];
      if (json.isEmpty) return [];

      return json.length > _kComputeThreshold
          ? await compute(_parseActivityList, json)
          : _parseActivityList(json);
    } on TimeoutException {
      if (kDebugMode) {
        debugPrint('⏱ [LOCATION] Timeout — coordId: $coordId, offset: $offset');
      }
      return [];
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [LOCATION] $e');
      return [];
    }
  }
// ===========================================================================
// 🗑️ DELETE ACTIVITY
// ===========================================================================

  Future<bool> deleteActivity({required int activityId}) async {
    final uri = Uri.parse('$baseUrl/activity/$activityId');
    try {
      final response = await authorizedDelete(uri);
      if (response.statusCode == 200) return true;
      if (response.statusCode == 403) throw Exception('Yetki yok');
      throw Exception('Gönderi silinemedi: ${response.statusCode}');
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [DELETE_ACTIVITY] $e');
      rethrow;
    }
  }
// ─── Activity By ID ────────────────────────────────────────────────────────────

  /// 404 → null, 200 → ActivityModel, diğer → exception fırlatır.
  Future<ActivityModel?> fetchActivityById(int activityId) async {
    try {
      final uri = Uri.parse('$baseUrl/fetch_coords/activity/$activityId');
      final response = await authorizedGet(uri).timeout(_kFeedTimeout);

      if (response.statusCode == 404) return null;
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;

        // ← BU SATIRI EKLE
        debugPrint('🔍 [ACTIVITY BY ID] raw: ${data['activity']}');

        return ActivityModel.fromJson(data['activity'] as Map<String, dynamic>);
      }
      throw Exception(
          'fetchActivityById: unexpected status ${response.statusCode}');
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [ACTIVITY BY ID] $e');
      rethrow;
    }
  }

// ─── Visit User Profile ────────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> visitUserProfile(String targetNickName) async {
    try {
      final uri = Uri.parse('$baseUrl/visit_user_profile/$targetNickName');
      final response = await authorizedGet(uri).timeout(_kFeedTimeout);
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return null;
    } on TimeoutException {
      if (kDebugMode) debugPrint('⏱ [VISIT PROFILE] Timeout — $targetNickName');
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('🛑 [VISIT PROFILE] $e');
      return null;
    }
  }

// ─── Top-level parse (compute için sınıf dışında tanımlanmalı) ─────────────────

  List<ActivityModel> _parseActivityList(List<dynamic> json) {
    return json
        .map((item) => ActivityModel.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  // ===========================================================================
  // 🏠 MAINPAGE
  // ===========================================================================

  Future<Map<String, dynamic>?> fetchMainpageData({int? cityId}) async {
    String url = '$baseUrl/mainpage_data';
    if (cityId != null) url += '?city_id=$cityId';
    try {
      final response = await authorizedGet(Uri.parse(url));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [MAINPAGE] $e');
      return null;
    }
  }

  // ===========================================================================
  // ❤️ WISHLIST
  // ===========================================================================
  Future<List<Map<String, dynamic>>> fetchUserWishlist(String targetUserId,
      {int limit = 50, int offset = 0}) async {
    final uri = Uri.parse(
        '$baseUrl/wishlist/user/$targetUserId?limit=$limit&offset=$offset');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        return List<Map<String, dynamic>>.from(
            jsonDecode(response.body)['wishlist'] ?? []);
      }
      return [];
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [WISHLIST] user_list: $e');
      return [];
    }
  }

  /// [activityId]: mekân bir paylaşımdaki "Ben de gitmek istiyorum" tuşundan
  /// eklendiyse o paylaşım; sunucu sahibine haber verir.
  Future<bool?> toggleWishlist(int coordId, {int? activityId}) async {
    final uri = Uri.parse('$baseUrl/wishlist/toggle');
    try {
      final response = await authorizedPost(uri, body: {
        'coord_id': coordId,
        if (activityId != null) 'activity_id': activityId,
      });
      if (response.statusCode == 200 || response.statusCode == 201) {
        return jsonDecode(response.body)['wishlisted'] as bool;
      }
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [WISHLIST] toggle: $e');
      return null;
    }
  }

  Future<bool> checkWishlist(int coordId) async {
    final uri = Uri.parse('$baseUrl/wishlist/check/$coordId');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        return jsonDecode(response.body)['wishlisted'] as bool? ?? false;
      }
      return false;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [WISHLIST] check: $e');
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
        return List<Map<String, dynamic>>.from(
            jsonDecode(response.body)['wishlist'] ?? []);
      }
      return [];
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [WISHLIST] my_list: $e');
      return [];
    }
  }

  Future<Set<int>> fetchWishlistCoordIds({int? cityId}) async {
    String url = '$baseUrl/wishlist/coord_ids';
    if (cityId != null) url += '?city_id=$cityId';
    try {
      final response = await authorizedGet(Uri.parse(url));
      if (response.statusCode == 200) {
        final list = jsonDecode(response.body)['coord_ids'] as List? ?? [];
        return list.map((e) => (e as num).toInt()).toSet();
      }
      return {};
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [WISHLIST] coord_ids: $e');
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

    if (response.statusCode == 403) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final code = data['detail']?['error_code'] as String?;
      if (code == 'ACCOUNT_DEACTIVATED') {
        throw const DeactivatedAccountException();
      }
    }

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
    // Misafirin ziyareti sunucuya yazılmaz (profili yok); harita yine de
    // yerel olarak "gezildi" gösterir.
    if (isGuest) return;
    final uri = Uri.parse('$baseUrl/mark_visited');
    final token = await getToken();

    final request = http.MultipartRequest("POST", uri)
      ..headers["Authorization"] = "Bearer $token"
      ..fields["coord_id"] = coordId.toString();

    if (postCaption != null && postCaption.trim().isNotEmpty) {
      request.fields["post_caption"] = postCaption.trim();
    }
    if (postImage != null) {
      final mimeType = lookupMimeType(postImage.path) ?? 'image/jpeg';
      request.files.add(await http.MultipartFile.fromPath(
        "post_image",
        postImage.path,
        contentType: MediaType.parse(mimeType),
        filename: basename(postImage.path),
      ));
    }

    // _client.send → singleton client ile gönder (connection reuse)
    final streamedResponse =
        await _client.send(request).timeout(_uploadTimeout);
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
    int typeId = 71,
    bool useImageAsCoordCover = true,
    String? postCaption,
    File? postImage,
  }) async {
    final uri = Uri.parse('$baseUrl/create_user_coord');
    final token = await getToken();

    final request = http.MultipartRequest("POST", uri)
      ..headers["Authorization"] = "Bearer $token"
      ..fields["name"] = name
      ..fields["latitude"] = latitude.toString()
      ..fields["longitude"] = longitude.toString()
      ..fields["city_id"] = cityId.toString()
      ..fields["type_id"] = typeId.toString()
      ..fields["use_image_as_coord_cover"] = useImageAsCoordCover.toString();

    if (postCaption != null && postCaption.trim().isNotEmpty) {
      request.fields["post_caption"] = postCaption.trim();
    }
    if (postImage != null) {
      final mimeType = lookupMimeType(postImage.path) ?? 'image/jpeg';
      request.files.add(await http.MultipartFile.fromPath(
        "post_image",
        postImage.path,
        contentType: MediaType.parse(mimeType),
        filename: basename(postImage.path),
      ));
    }

    final streamedResponse =
        await _client.send(request).timeout(_uploadTimeout);
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode == 200 || response.statusCode == 201) {
      return jsonDecode(response.body);
    }
    throw Exception('createUserCoord failed: ${response.statusCode}');
  }

  // ===========================================================================
  // ✏️ BIO
  // ===========================================================================

  Future<bool> updateBiography(String biography) async {
    final uri = Uri.parse('$baseUrl/update_biography');
    try {
      final response =
          await authorizedPost(uri, body: {"biography": biography});
      return response.statusCode == 200;
    } catch (e) {
      if (kDebugMode) debugPrint("❌ [BIO] $e");
      return false;
    }
  }

  // ===========================================================================
  // 🔒 PRIVACY
  // ===========================================================================

  Future<Map<String, dynamic>?> updateAccountPrivacy({
    required bool isPrivate,
  }) async {
    final uri = Uri.parse('$baseUrl/update_account_privacy');
    try {
      final response =
          await authorizedPost(uri, body: {'is_private': isPrivate});
      if (response.statusCode == 200) return jsonDecode(response.body);
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [PRIVACY] $e');
      return null;
    }
  }

  // ===========================================================================
  // 👁️ VISIBILITY
  // ===========================================================================

  Future<Map<String, dynamic>?> updateVisibilitySettings({
    String? checkinVisibility,
    String? wishlistVisibility,
  }) async {
    final uri = Uri.parse('$baseUrl/update_visibility_settings');
    final body = <String, dynamic>{};
    if (checkinVisibility != null)
      body['checkin_visibility'] = checkinVisibility;
    if (wishlistVisibility != null)
      body['wishlist_visibility'] = wishlistVisibility;
    try {
      final response = await authorizedPost(uri, body: body);
      if (response.statusCode == 200) return jsonDecode(response.body);
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [VISIBILITY] $e');
      return null;
    }
  }

// ===============================================================
// 🚩 ACTIVITY REPORT
// ===========================================================================

  Future<String> reportActivity({
    required int activityId,
    required String reason,
  }) async {
    final uri = Uri.parse('$baseUrl/activity_report/submit');

    try {
      final response = await authorizedPost(uri, body: {
        'activity_id': activityId,
        'reason': reason,
      });
      if (response.statusCode == 200 || response.statusCode == 201) return 'ok';
      if (response.statusCode == 409) return 'duplicate';
      return 'error';
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [ACTIVITY_REPORT] $e');
      return 'error';
    }
  }

  // ===============================================================
// 🚩 COMMENT REPORT
// ===========================================================================

  Future<String> reportComment({
    required String commentId,
    required String reason,
    int? activityId,
    String source = 'comments',
  }) async {
    final uri = Uri.parse('$baseUrl/comment_report/submit');
    try {
      final Map<String, dynamic> body = {
        'comment_id': commentId,
        'reason': reason,
        'source': source,
      };
      if (activityId != null) body['activity_id'] = activityId;
      final response = await authorizedPost(uri, body: body);
      if (response.statusCode == 200 || response.statusCode == 201) return 'ok';
      if (response.statusCode == 409) return 'duplicate';
      return 'error';
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [COMMENT_REPORT] $e');
      return 'error';
    }
  }
  // ===========================================================================
// 🚩 COORD REPORT
// ===========================================================================

// api_provider.dart — mevcut reportCoord metodunu bununla değiştir

  Future<String> reportCoord({
    required int coordId,
    required String reason,
  }) async {
    final uri = Uri.parse('$baseUrl/coord_report/submit');
    try {
      final response = await authorizedPost(uri, body: {
        'coord_id': coordId,
        'reason': reason,
      });
      if (response.statusCode == 200 || response.statusCode == 201) return 'ok';
      if (response.statusCode == 409) return 'duplicate';
      return 'error';
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [COORD_REPORT] $e');
      return 'error';
    }
  }

  // ===========================================================================
  // 🚫 BLOCK & REPORT
  // ===========================================================================

  Future<Map<String, dynamic>?> blockUser(String targetUserId) async {
    final uri = Uri.parse('$baseUrl/block_user');
    try {
      final response =
          await authorizedPost(uri, body: {"target_user_id": targetUserId});
      debugPrint('🚫 [BLOCK] status: ${response.statusCode}');
      debugPrint('🚫 [BLOCK] body: ${response.body}');
      if (response.statusCode == 200) return jsonDecode(response.body);
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [BLOCK] $e');
      return null;
    }
  }

  Future<bool> unblockUser(String targetUserId) async {
    final uri = Uri.parse('$baseUrl/unblock_user');
    try {
      final response =
          await authorizedPost(uri, body: {"target_user_id": targetUserId});
      return response.statusCode == 200;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [UNBLOCK] $e');
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> getBlockedUsers() async {
    final uri = Uri.parse('$baseUrl/blocked_users');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        return List<Map<String, dynamic>>.from(
            jsonDecode(response.body)['users'] ?? []);
      }
      return [];
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [BLOCKED_USERS] $e');
      return [];
    }
  }

  Future<Map<String, dynamic>?> reportUser({
    required String targetUserId,
    required String reason,
  }) async {
    final uri = Uri.parse('$baseUrl/report_user');
    try {
      final response = await authorizedPost(uri,
          body: {"target_user_id": targetUserId, "reason": reason});
      if (response.statusCode == 200) return jsonDecode(response.body);
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [REPORT] $e');
      return null;
    }
  }

  // ===========================================================================
  // 📩 SUPPORT
  // ===========================================================================

  Future<bool> submitSupportMessage({
    required String message,
    String category = 'general', // 'general' | 'bug' | 'account' | 'other'
  }) async {
    final uri = Uri.parse('$baseUrl/support/submit');
    try {
      final response = await authorizedPost(uri,
          body: {'message': message, 'category': category});
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [SUPPORT] $e');
      return false;
    }
  }
  // ===========================================================================
  // 👥 FOLLOW LIST
  // ===========================================================================

  Future<Map<String, dynamic>> fetchFollowers({
    required String userId,
    int limit = 30,
    int offset = 0,
  }) async {
    final uri =
        Uri.parse('$baseUrl/followers/$userId?limit=$limit&offset=$offset');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {'users': [], 'total': 0};
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [FOLLOWERS] $e');
      return {'users': [], 'total': 0};
    }
  }

  Future<Map<String, dynamic>> fetchFollowing({
    required String userId,
    int limit = 30,
    int offset = 0,
  }) async {
    final uri =
        Uri.parse('$baseUrl/following/$userId?limit=$limit&offset=$offset');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {'users': [], 'total': 0};
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [FOLLOWING] $e');
      return {'users': [], 'total': 0};
    }
  }

  Future<List<Map<String, dynamic>>> fetchUserLikedRoutes(
    String userId, {
    int limit = 20,
  }) async {
    final uri = Uri.parse(
        '$baseUrl/route_likes/user_liked_routes/$userId?limit=$limit');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        return List<Map<String, dynamic>>.from(
            jsonDecode(response.body)['routes'] ?? []);
      }
      return [];
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [ROUTE_LIKES] user_liked_routes: $e');
      return [];
    }
  }

  // ✅ DOĞRU
  Future<Map<int, Map<String, dynamic>>> batchRouteLikeStatus(
      List<int> routeIds) async {
    try {
      final uri = Uri.parse('$baseUrl/route_likes/batch_status');
      final resp = await authorizedPost(uri, body: {'route_ids': routeIds});
      if (resp.statusCode != 200) return {};
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      final raw = (decoded['statuses'] as Map<String, dynamic>?) ?? {};
      return raw.map(
        (k, v) => MapEntry(
          int.parse(k),
          Map<String, dynamic>.from(v as Map),
        ),
      );
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [ROUTE_LIKES] batch_status: $e');
      return {};
    }
  }
  // ===========================================================================
  // 🗺️ ROUTE LIKES
  // ===========================================================================

  Future<Map<String, dynamic>?> toggleRouteLike(int routeId) async {
    final uri = Uri.parse('$baseUrl/route_likes/toggle');
    try {
      final response = await authorizedPost(uri, body: {'route_id': routeId});
      if (response.statusCode == 200) return jsonDecode(response.body);
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [ROUTE_LIKES] toggle: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>> checkRouteLike(int routeId) async {
    final uri = Uri.parse('$baseUrl/route_likes/check/$routeId');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {'liked': false, 'like_count': 0};
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [ROUTE_LIKES] check: $e');
      return {'liked': false, 'like_count': 0};
    }
  }

  Future<List<Map<String, dynamic>>> fetchLikedRoutes(
      {int limit = 20, int offset = 0}) async {
    final uri = Uri.parse(
        '$baseUrl/route_likes/my_liked_routes?limit=$limit&offset=$offset');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        return List<Map<String, dynamic>>.from(
            jsonDecode(response.body)['routes'] ?? []);
      }
      return [];
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [ROUTE_LIKES] liked: $e');
      return [];
    }
  }

  Future<int> fetchRouteLikeCount(int routeId) async {
    final uri = Uri.parse('$baseUrl/route_likes/count/$routeId');
    try {
      final response = await authorizedGet(uri);
      if (response.statusCode == 200) {
        return (jsonDecode(response.body)['like_count'] as num?)?.toInt() ?? 0;
      }
      return 0;
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [ROUTE_LIKES] count: $e');
      return 0;
    }
  }

  // ===========================================================================
  // 🖼️ PROFILE IMAGE
  // ===========================================================================

  Future<String?> updateProfileImage({
    required File imageFile,
    required String imageType,
  }) async {
    assert(imageType == "pfp" || imageType == "wp");
    final uri = Uri.parse('$baseUrl/update_profile_image');
    final token = await getToken();
    try {
      final mimeType = lookupMimeType(imageFile.path) ?? 'image/jpeg';
      final request = http.MultipartRequest("POST", uri)
        ..headers["Authorization"] = "Bearer $token"
        ..fields["image_type"] = imageType
        ..files.add(await http.MultipartFile.fromPath(
          "image",
          imageFile.path,
          contentType: MediaType.parse(mimeType),
          filename: basename(imageFile.path),
        ));
      final streamedResponse =
          await _client.send(request).timeout(_uploadTimeout);
      final response = await http.Response.fromStream(streamedResponse);
      if (response.statusCode == 200) {
        return jsonDecode(response.body)["image_url"] as String?;
      }
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint("🛑 [PROFILE IMAGE] $e");
      return null;
    }
  }

  // ===========================================================================
  // 👤 SUGGESTED USERS
  // ===========================================================================

  Future<List<Map<String, dynamic>>> fetchSuggestedUsers({
    int? cityId,
    int limit = 20,
  }) async {
    String url = '$baseUrl/suggested_users?limit=$limit';
    if (cityId != null) url += '&city_id=$cityId';
    try {
      final response = await authorizedGet(Uri.parse(url));
      if (response.statusCode == 200) {
        return List<Map<String, dynamic>>.from(
            jsonDecode(response.body)['users'] ?? []);
      }
      return [];
    } catch (e) {
      if (kDebugMode) debugPrint('❌ [SUGGESTED_USERS] $e');
      return [];
    }
  }

  // ===========================================================================
  // 🔧 AUTH HELPERS
  // ===========================================================================

  Future<String> getToken() async {
    final supabase = Supabase.instance.client;
    final session = supabase.auth.currentSession;

    if (session == null) throw Exception("Giriş yapılmamış.");

    final expiresAt = session.expiresAt;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    if (expiresAt != null && expiresAt - now >= 300) {
      return session.accessToken;
    }

    if (kDebugMode) {
      debugPrint(expiresAt == null
          ? "⚠️ Token expiresAt bilinmiyor, yenileniyor..."
          : "⚠️ Token expire yakın (${expiresAt - now}sn)");
    }

    if (_refreshFuture != null) return await _refreshFuture!;

    _refreshFuture = _doRefresh(supabase);
    try {
      return await _refreshFuture!;
    } finally {
      _refreshFuture = null;
    }
  }

  Future<String> _doRefresh(SupabaseClient supabase) async {
    try {
      final refreshed = await supabase.auth.refreshSession();
      final newToken = refreshed.session?.accessToken;
      if (newToken == null) throw Exception("Token refresh başarısız.");
      if (kDebugMode) debugPrint("✅ Token refresh başarılı.");
      return newToken;
    } catch (e) {
      if (kDebugMode) debugPrint("❌ Refresh başarısız: $e");
      await supabase.auth.signOut();
      throw Exception("Oturum süresi doldu. Tekrar giriş yapın.");
    }
  }

  Future<Map<String, String>> _getAuthHeaders({bool jsonContent = true}) async {
    final token = await getToken();
    final headers = <String, String>{'Authorization': 'Bearer $token'};
    if (jsonContent) headers['Content-Type'] = 'application/json';
    return headers;
  }

  Future<http.Response> authorizedGet(Uri uri) async {
    if (kDebugMode) debugPrint("➡️ [GET] $uri");
    final resp = await _retryWithFreshToken(
      (h) => _client.get(uri, headers: h),
    ).timeout(_defaultTimeout);
    if (kDebugMode) {
      resp.statusCode == 200
          ? debugPrint("⬅️ [GET] 200 OK")
          : debugPrint("⬅️ [GET] ${resp.statusCode} — $uri\n${resp.body}");
    }
    return resp;
  }

  Future<http.Response> authorizedPost(Uri uri, {Object? body}) async {
    if (kDebugMode) debugPrint("➡️ [POST] $uri");
    final encoded = body != null ? jsonEncode(body) : null;
    final resp = await _retryWithFreshToken(
      (h) => _client.post(uri, headers: h, body: encoded),
    ).timeout(_defaultTimeout);
    if (kDebugMode) {
      (resp.statusCode == 200 || resp.statusCode == 201)
          ? debugPrint("⬅️ [POST] ${resp.statusCode} OK")
          : debugPrint("⬅️ [POST] ${resp.statusCode} — $uri\n${resp.body}");
    }
    return resp;
  }

  Future<http.Response> authorizedPut(Uri uri, {Object? body}) async {
    final headers = await _getAuthHeaders();
    return await _client
        .put(uri,
            headers: headers, body: body != null ? jsonEncode(body) : null)
        .timeout(_defaultTimeout);
  }

  Future<http.Response> authorizedDelete(Uri uri) async {
    return await _retryWithFreshToken(
      (h) => _client.delete(uri, headers: h),
    ).timeout(_defaultTimeout);
  }
}
