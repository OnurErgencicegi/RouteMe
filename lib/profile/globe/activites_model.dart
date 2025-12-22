class ActivityModel {
  final int activityId;

  final String? createdAt;              // ISO
  final String? createdAtFormatted;     // UI için hazır

  // coord
  final int? coordId;
  final String? coordName;
  final String imageUrl;
  final int typeId;

  // location
  final double? latitude;
  final double? longitude;
  final int? cityId;
  final int? countryId;

  // post
  final String? postImage;
  final String? postCaption;
  final String activityType; // "post" | "checkin"

  // UI helpers
  final String nickName;
  final int likeCount;
  final int commentCount;
  final bool isLikedByMe;

  ActivityModel({
    required this.activityId,
    required this.createdAt,
    required this.createdAtFormatted,
    required this.coordId,
    required this.coordName,
    required this.imageUrl,
    required this.typeId,
    required this.latitude,
    required this.longitude,
    required this.cityId,
    required this.countryId,
    required this.postImage,
    required this.postCaption,
    required this.activityType,
    required this.nickName,
    required this.likeCount,
    required this.commentCount,
    required this.isLikedByMe,
  });

  factory ActivityModel.fromJson(Map<String, dynamic> json) {
    return ActivityModel(
      activityId: json['activity_id'] as int,

      createdAt: json['created_at'] as String?,
      createdAtFormatted: json['created_at_formatted'] as String?,

      coordId: json['coord_id'] as int?,
      coordName: json['coord_name'] as String?,
      imageUrl: json['imageUrl'] ?? '',
      typeId: json['type_id'] ?? 1,

      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      cityId: json['city_id'] as int?,
      countryId: json['country_id'] as int?,

      postImage: json['postImage'] as String?,
      postCaption: json['postCaption'] as String?,
      activityType: json['activity_type'] as String,

      nickName: json['nick_name'] ?? '',
      likeCount: json['like_count'] ?? 0,
      commentCount: json['comment_count'] ?? 0,
      isLikedByMe: json['is_liked_by_me'] ?? false,
    );
  }
}
