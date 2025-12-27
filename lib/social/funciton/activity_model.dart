// lib/social/models/activity_model.dart

import 'package:routeappyeni/social/funciton/comment_model.dart';

class ActivityModel {
  final int id;
  final String nickName;
  final String pfpImageUrl;
  final String createdAt;

  final String placeName; // JSON'daki 'name'
  final String placeImageUrl; // JSON'daki 'imageUrl'
  final int? coordId;

  final String postImage;
  final String postCaption;

  final int likesCount; // JSON'daki 'likes'
  bool
      isLikedByMe; // JSON'daki 'likedByMe' (Değiştirilebilir olduğu için final değil)
  final List<Comment> comments;

  ActivityModel({
    required this.id,
    required this.nickName,
    required this.pfpImageUrl,
    required this.createdAt,
    required this.placeName,
    required this.placeImageUrl,
    this.coordId,
    required this.postImage,
    required this.postCaption,
    required this.likesCount,
    required this.isLikedByMe,
    required this.comments,
  });

  factory ActivityModel.fromJson(Map<String, dynamic> json) {
    // Yorumları List<Comment>'e çevir
    var rawComments = json['comments'];
    List<Comment> parsedComments = [];
    if (rawComments != null && rawComments is List) {
      parsedComments = rawComments.map((c) => Comment.fromJson(c)).toList();
    }

    return ActivityModel(
      id: json['id'] is int
          ? json['id']
          : int.tryParse(json['id'].toString()) ?? 0,

      nickName: json['nick_name'] ?? 'Unknown',
      pfpImageUrl: json['pfp_image_url'] ?? '',
      createdAt: json['created_at'] ?? '',

      placeName: json['name'] ?? '',
      placeImageUrl: json['imageUrl'] ?? '',
      coordId: int.tryParse(json['coord_id']?.toString() ?? ''),

      postImage: json['postImage'] ?? '',
      postCaption: json['postCaption'] ?? '',

      likesCount: json['likes'] ?? 0,
      isLikedByMe: json['likedByMe'] ?? false, // Backend'den gelen değer

      comments: parsedComments,
    );
  }
}
