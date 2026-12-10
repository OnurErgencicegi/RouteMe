/// 🔔 Notification Model (GRUPLANDIRILMIŞ)
class NotificationModel {
  final String id;
  final String type;
  final int? activityId;
  final int? commentId;
  final String? text;
  final bool isRead;
  final DateTime createdAt;
  final NotificationSender sender;

  // ✅ YENİ: Gruplama bilgileri
  final int likeCount; // Toplam beğeni sayısı
  final List<NotificationSender> otherLikers; // Diğer beğenenler (max 2)

  /// 'follow' bildiriminde: gönderen kişiyi zaten takip ediyor muyum
  /// (ya da istek gönderdim mi). Değilse "Sen de takip et" tuşu çıkar.
  final bool followingBack;

  /// Bildirimin bağlı olduğu paylaşımın fotoğrafı (küçük görsel için).
  final String activityImage;

  NotificationModel({
    required this.id,
    required this.type,
    this.activityId,
    this.commentId,
    this.text,
    required this.isRead,
    required this.createdAt,
    required this.sender,
    this.likeCount = 1,
    this.otherLikers = const [],
    this.followingBack = false,
    this.activityImage = '',
  });

  NotificationModel copyWith({bool? isRead, bool? followingBack}) {
    return NotificationModel(
      id: id,
      type: type,
      activityId: activityId,
      commentId: commentId,
      text: text,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
      sender: sender,
      likeCount: likeCount,
      otherLikers: otherLikers,
      followingBack: followingBack ?? this.followingBack,
      activityImage: activityImage,
    );
  }

  /// Bu türlerde [text] (mekân ya da rota adı) cümlenin içinde geçer;
  /// altına ayrıca yazılmaz.
  bool get textInMessage =>
      type == 'wishlist_add' ||
      type == 'wish_visited' ||
      type == 'route_completed';

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    // Other likers listesini parse et
    List<NotificationSender> otherLikersList = [];
    if (json['other_likers'] is List) {
      otherLikersList = (json['other_likers'] as List)
          .map((item) => NotificationSender.fromJson(item))
          .toList();
    }

    return NotificationModel(
      id: json['id'] as String,
      type: json['type'] as String,
      activityId: json['activity_id'],
      commentId: json['comment_id'],
      text: json['text'],
      isRead: json['is_read'] as bool,
      createdAt: DateTime.parse(json['created_at']),
      sender: NotificationSender.fromJson(json['sender']),
      likeCount: json['like_count'] ?? 1,
      otherLikers: otherLikersList,
      followingBack: json['following_back'] == true,
      activityImage: (json['activity_image'] ?? '').toString(),
    );
  }

  /// ✅ YENİ: Geliştirilmiş mesaj oluşturma
  String getMessage() {
    final place = (text ?? '').trim();
    switch (type) {
      case 'follow':
        return '${sender.nickName} seni takip etmeye başladı';
      case 'wishlist_add':
        return place.isEmpty
            ? '${sender.nickName}, paylaşımından sonra o yeri listesine ekledi'
            : '${sender.nickName}, $place paylaşımından sonra orayı listesine ekledi';
      case 'wish_visited':
        return place.isEmpty
            ? '${sender.nickName}, listendeki bir yere gitti'
            : '${sender.nickName}, listendeki bir yere gitti: $place';
      case 'route_completed':
        return place.isEmpty
            ? '${sender.nickName} bir rotayı tamamladı'
            : '${sender.nickName} bir rotayı tamamladı: $place';

      case 'like':
        if (likeCount == 1) {
          return '${sender.nickName} paylaşımını beğendi';
        } else if (likeCount == 2 && otherLikers.isNotEmpty) {
          return '${sender.nickName} ve ${otherLikers[0].nickName} paylaşımını beğendi';
        } else if (likeCount == 3 && otherLikers.length >= 2) {
          return '${sender.nickName}, ${otherLikers[0].nickName} ve ${otherLikers[1].nickName} paylaşımını beğendi';
        } else if (likeCount > 3) {
          final remainingCount = likeCount - 3;
          final names = [sender.nickName];
          if (otherLikers.length >= 2) {
            names.addAll([otherLikers[0].nickName, otherLikers[1].nickName]);
          }
          return '${names.join(", ")} ve $remainingCount kişi daha paylaşımını beğendi';
        }
        return '${sender.nickName} paylaşımını beğendi';

      case 'comment':
        return '${sender.nickName} paylaşımına yorum yaptı';
      case 'reply':
        return '${sender.nickName} yorumuna yanıt verdi';
      case 'follow_request':
        return '${sender.nickName} seni takip etmek istiyor';
      case 'follow_accepted':
        return '${sender.nickName} takip isteğini kabul etti';
      default:
        return 'Yeni bildirim';
    }
  }

  String getIcon() {
    switch (type) {
      case 'like':
        return '❤️';
      case 'comment':
        return '💬';
      case 'reply':
        return '↩️';
      case 'follow_request':
        return '👤';
      case 'follow_accepted':
        return '✅';
      default:
        return '🔔';
    }
  }
}

/// Bildirim gönderen kişi bilgisi
class NotificationSender {
  final String userId;
  final String nickName;
  final String? pfpImageUrl;

  NotificationSender({
    required this.userId,
    required this.nickName,
    this.pfpImageUrl,
  });

  factory NotificationSender.fromJson(Map<String, dynamic> json) {
    return NotificationSender(
      userId: json['user_id'] as String,
      nickName: json['nick_name'] as String,
      pfpImageUrl: json['pfp_image_url'],
    );
  }
}

/// Bildirimler response modeli
class NotificationsResponse {
  final List<NotificationModel> notifications;
  final int unreadCount;
  final int totalCount;

  NotificationsResponse({
    required this.notifications,
    required this.unreadCount,
    required this.totalCount,
  });

  factory NotificationsResponse.fromJson(Map<String, dynamic> json) {
    final notificationsList = (json['notifications'] as List)
        .map((item) => NotificationModel.fromJson(item))
        .toList();

    return NotificationsResponse(
      notifications: notificationsList,
      unreadCount: json['unread_count'] as int,
      totalCount: json['total_count'] as int,
    );
  }
}
