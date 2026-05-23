import 'package:routeappyeni/social/funciton/comment_model.dart';
import 'package:flutter/foundation.dart'; // Debug print için

class ActivityModel {
  final int id;
  final String? coordCreatedBy;
  final String nickName;
  final String pfpImageUrl;
  final String createdAt;
  final String placeName;
  final String placeImageUrl;
  final int typeId;
  final double? latitude;
  final double? longitude;
  final int? cityId;
  final int? countryId;
  final int? coordId;
  final String postImage;
  final String postCaption;
  final int likesCount;
  bool isLikedByMe;

  // ✅ YENİ: Yorum sayısı (lazy loading için)
  final int commentCount;
  final List<Comment> comments;

  ActivityModel({
    required this.id,
    required this.nickName,
    required this.pfpImageUrl,
    required this.createdAt,
    required this.placeName,
    required this.placeImageUrl,
    this.coordCreatedBy,
    this.typeId = 1,
    this.latitude,
    this.longitude,
    this.cityId,
    this.countryId,
    this.coordId,
    required this.postImage,
    required this.postCaption,
    required this.likesCount,
    required this.isLikedByMe,
    this.commentCount = 0, // ✅ YENİ: Default 0
    required this.comments,
  });

  factory ActivityModel.fromJson(Map<String, dynamic> json,
      {String? fallbackName, String? fallbackPfp}) {
    // 🕵️‍♂️ GÜÇLÜ ID PARSE MANTIĞI
    // Backend bazen 'activity_id', bazen 'id' gönderiyor.
    // Ayrıca bazen String, bazen Int gelebilir. Hepsini kapsıyoruz.
    int parsedId = 0;
    if (json['activity_id'] != null) {
      parsedId = _parseInt(json['activity_id']);
    } else if (json['id'] != null) {
      parsedId = _parseInt(json['id']);
    }

    // Eğer hala 0 ise log basalım (Debug için)
    if (parsedId == 0) {
      debugPrint("⚠️ ActivityModel: ID bulunamadı veya 0! JSON: $json");
    }

    // ✅ YENİ: Comment count parse
    int parsedCommentCount = 0;
    if (json['comment_count'] != null) {
      parsedCommentCount = _parseInt(json['comment_count']);
    }

    // ✅ Comments listesi (opsiyonel, lazy loading için)
    var rawComments = json['comments'];
    List<Comment> parsedComments = [];
    if (rawComments != null && rawComments is List) {
      parsedComments = rawComments.map((c) => Comment.fromJson(c)).toList();
    }

    return ActivityModel(
      coordCreatedBy: json['coord_created_by'] as String?,

      id: parsedId,
      nickName: json['nick_name'] ?? fallbackName ?? 'Unknown',
      pfpImageUrl: json['pfp_image_url'] ?? fallbackPfp ?? '',
      createdAt: json['created_at'] ?? '',
      placeName: json['name'] ?? json['placeName'] ?? '',
      placeImageUrl: json['imageUrl'] ?? '',
      typeId: _parseInt(json['type_id']) == 0 ? 1 : _parseInt(json['type_id']),
      latitude: _parseDouble(json['latitude']),
      longitude: _parseDouble(json['longitude']),
      cityId: _parseInt(json['city_id']),
      countryId: _parseInt(json['country_id']),
      coordId: _parseInt(json['coord_id']),
      postImage: json['postImage'] ?? '',
      postCaption: json['postCaption'] ?? '',
      likesCount: _parseInt(json['likes'] ?? json['like_count']),
      isLikedByMe: json['likedByMe'] ?? json['is_liked_by_me'] ?? false,

      // ✅ YENİ: Comment count
      commentCount: parsedCommentCount,

      // ✅ Comments (lazy loading için başta boş olabilir)
      comments: parsedComments,
    );
  }

  // String veya Int gelirse güvenli çevirir
  static int _parseInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is String) return int.tryParse(v) ?? 0; // String "123" -> Int 123
    return 0;
  }

  static double? _parseDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  // ✅ YENİ: Yorumları güncelleme metodu (lazy loading sonrası)
  ActivityModel copyWithComments(List<Comment> newComments) {
    return ActivityModel(
      id: id,
      nickName: nickName,
      pfpImageUrl: pfpImageUrl,
      createdAt: createdAt,
      placeName: placeName,
      placeImageUrl: placeImageUrl,
      typeId: typeId,
      latitude: latitude,
      longitude: longitude,
      cityId: cityId,
      countryId: countryId,
      coordId: coordId,
      postImage: postImage,
      postCaption: postCaption,
      likesCount: likesCount,
      isLikedByMe: isLikedByMe,
      commentCount: newComments.length,
      comments: newComments,
    );
  }
}
