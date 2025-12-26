import 'package:routeappyeni/social/funciton/comment_model.dart';

class MomentModel {
  // --- CORE ---
  final int id;
  final String date;

  // --- PLACE ---
  final String locationName;
  final String locationImage;

  // --- POST ---
  final String? postImage;
  final String? caption;

  // --- SOCIAL ---
  final int likeCount;
  final int commentCount;
  final bool likedByMe;
  final List<Comment> comments;

  // --- USER ---
  final String nickName;
  final String userProfileImage;

  MomentModel({
    required this.id,
    required this.date,
    required this.locationName,
    required this.locationImage,
    required this.postImage,
    required this.caption,
    required this.likeCount,
    required this.commentCount,
    required this.likedByMe,
    required this.comments,
    required this.nickName,
    required this.userProfileImage,
  });

  /// 🔥 API → MODEL (Backend is the single source of truth)
  factory MomentModel.fromJson(Map<String, dynamic> json) {
    final rawComments = json['comments'] as List<dynamic>? ?? [];

    return MomentModel(
      id: _parseInt(json['activity_id']),
      date: json['created_at_formatted'] ??
          json['created_at'] ??
          '', // fallback to raw value
      locationName: json['coord_name'] ?? json['name'] ?? '',
      locationImage: json['imageUrl'] ?? '',
      postImage: json['postImage'],
      caption: json['postCaption'],
      likeCount: _parseInt(json['like_count'] ?? json['likes']),
      commentCount: _parseInt(json['comment_count']),
      likedByMe: json['is_liked_by_me'] ?? json['liked_by_user'] ?? false,
      comments: rawComments
          .map((c) => c is Comment ? c : Comment.fromJson(c))
          .toList(),
      nickName: json['nick_name'] ?? 'Unknown',
      // Backend does not send pfp_image_url; keep nullable/placeholder safe
      userProfileImage: json['pfp_image_url'] ?? '',
    );
  }

  /// 🔥 MODEL → JSON (UI expects these keys)
  Map<String, dynamic> toJson() {
    return {
      'activity_id': id,
      'id': id, // ActivityCard reads id fallback
      'created_at': date,
      'place_name': locationName,
      'name': locationName,
      'imageUrl': locationImage,
      // ActivityCard expects postImage; fall back to location image so UI can render.
      'postImage': (postImage != null && postImage!.isNotEmpty)
          ? postImage
          : locationImage,
      'postCaption': caption,
      'likes': likeCount,
      'like_count': likeCount,
      'comment_count': commentCount,
      'liked_by_user': likedByMe,
      'is_liked_by_me': likedByMe,
      'comments': comments.map((c) => c.toJson()).toList(),
      'nick_name': nickName,
      'pfp_image_url': userProfileImage,
    };
  }

  // ---------------- UI HELPERS ----------------
  bool get hasImage =>
      (postImage != null && postImage!.isNotEmpty) ||
      locationImage.isNotEmpty;

  String? get displayImage =>
      postImage?.isNotEmpty == true ? postImage : locationImage;

  // ---------------- SAFE PARSER ----------------
  static int _parseInt(dynamic v) {
    if (v is int) return v;
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }
}
