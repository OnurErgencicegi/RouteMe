class Comment {
  final String id;
  final String text;
  final String pfpImageUrl;
  final String nickName;
  final String createdAt;
  final String? parentId;

  Comment({
    this.parentId,
    required this.id,
    required this.text,
    required this.pfpImageUrl,
    required this.nickName,
    required this.createdAt,
  });

  // Sosyal feed yorumları için (get_comments endpoint'i)
  factory Comment.fromJson(Map<String, dynamic> json) {
    return Comment(
      id: json['id']?.toString() ?? '',
      text: json['text'] ?? '',
      pfpImageUrl: json['pfp_image_url'] ?? '',
      nickName: json['nick_name'] ?? 'Unknown',
      createdAt: json['created_at'] ?? '',
      parentId: json['parent_id']?.toString(),
    );
  }

  // Coord yorumları için (coord_comments endpoint'i)
  // API'dan gelen yapı: { id, text, created_at, parent_id, user: { nick_name, pfp_image_url } }
  factory Comment.fromCoordJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>? ?? {};
    return Comment(
      id: json['id']?.toString() ?? '',
      text: json['text'] ?? '',
      pfpImageUrl: user['pfp_image_url'] ?? '',
      nickName: user['nick_name'] ?? 'Kullanıcı',
      createdAt: json['created_at'] ?? '',
      parentId: json['parent_id']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'parent_id': parentId,
      'id': id,
      'text': text,
      'pfp_image_url': pfpImageUrl,
      'nick_name': nickName,
      'created_at': createdAt,
    };
  }
}
