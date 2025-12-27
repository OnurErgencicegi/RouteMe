class Comment {
  final String id;
  // userId ALANI SİLİNDİ
  final String text;
  final String pfpImageUrl;
  final String nickName;
  final String createdAt;
  final String? parentId;

  Comment({
    this.parentId,
    required this.id,
    // required this.userId, // SİLİNDİ
    required this.text,
    required this.pfpImageUrl,
    required this.nickName,
    required this.createdAt,
  });

  factory Comment.fromJson(Map<String, dynamic> json) {
    return Comment(
      id: json['id']?.toString() ?? '',
      // userId ataması SİLİNDİ
      text: json['text'] ?? '',
      pfpImageUrl: json['pfp_image_url'] ?? '',
      nickName: json['nick_name'] ?? 'Unknown',
      createdAt: json['created_at'] ?? '',
      parentId: json['parent_id']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'parent_id': parentId,
      'id': id,
      // 'user_id': userId, // SİLİNDİ
      'text': text,
      'pfp_image_url': pfpImageUrl,
      'nick_name': nickName,
      'created_at': createdAt,
    };
  }
}
