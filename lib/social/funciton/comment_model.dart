class Comment {
  final String id;
  final String userId;
  final String text;
  final String pfpImageUrl;
  final String nickName;
  final String createdAt;
  final String? parentId;

  Comment({
    this.parentId,
    required this.id,
    required this.userId,
    required this.text,
    required this.pfpImageUrl,
    required this.nickName,
    required this.createdAt,
  });

  factory Comment.fromJson(Map<String, dynamic> json) {
    return Comment(
      parentId: json["parent_id"]?.toString(),
      id: json['id'].toString(),
      userId: json['user_id'].toString(),
      text: json['text'] ?? '',
      pfpImageUrl: json['pfp_image_url'] ?? '',
      nickName: json['nick_name'] ?? '',
      createdAt: json['created_at'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'parent_id': parentId,
      'id': id,
      'user_id': userId,
      'text': text,
      'pfp_image_url': pfpImageUrl,
      'nick_name': nickName,
      'created_at': createdAt,
    };
  }
}
