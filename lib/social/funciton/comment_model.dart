class Comment {
  final String id;
  final String userId;
  final String text;
  final String pfpImageUrl;
  final String nickName;
  final String createdAt;

  Comment({
    required this.id,
    required this.userId,
    required this.text,
    required this.pfpImageUrl,
    required this.nickName,
    required this.createdAt,
  });

  factory Comment.fromJson(Map<String, dynamic> json) {
    return Comment(
      id: json['id'].toString(),
      userId: json['user_id'].toString(),
      text: json['text'] ?? '',
      pfpImageUrl: json['pfp_image_url'] ?? '',
      nickName: json['nick_name'] ?? '',
      createdAt: json['created_at'] ?? '',
    );
  }
}
