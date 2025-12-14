import 'package:flutter/material.dart';
import 'package:routeappyeni/social/funciton/comment_model.dart';
import 'comment_section.dart';
import '/flask_request/api_provider.dart';
import 'package:routeappyeni/auth/user_session.dart';

class ActivityCard extends StatefulWidget {
  final Map<String, dynamic> activity;
  final VoidCallback? onLikePressed;
  final VoidCallback? onRefreshRequest;
  final VoidCallback? onUserTap;

  const ActivityCard({
    Key? key,
    required this.activity,
    this.onLikePressed,
    this.onRefreshRequest,
    this.onUserTap,
  }) : super(key: key);

  @override
  State<ActivityCard> createState() => _ActivityCardState();
}

class _ActivityCardState extends State<ActivityCard> {
  List<Comment> _currentComments = [];

  @override
  void initState() {
    super.initState();
    _parseComments();
  }

  @override
  void didUpdateWidget(covariant ActivityCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activity['comments'] != oldWidget.activity['comments']) {
      _parseComments();
    }
  }

  void _parseComments() {
    final rawComments = widget.activity['comments'] as List<dynamic>? ?? [];
    setState(() {
      _currentComments = rawComments
          .map((c) =>
              c is Comment ? c : Comment.fromJson(c as Map<String, dynamic>))
          .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    // --- KRİTİK KONTROL ---
    // Önce resim var mı diye bakıyoruz.
    final String? postImage = widget.activity['postImage'];

    // Eğer resim NULL ise veya BOŞ ise, ekrana hiçbir şey çizme (Kart oluşturma).
    if (postImage == null || postImage.isEmpty) {
      return const SizedBox.shrink();
    }
    // -----------------------

    // --- VERİ HAZIRLIĞI ---
    final liked = widget.activity['liked_by_user'] ?? false;
    final likesCount = widget.activity['likes'] ?? 0;
    final int commentCount = _currentComments.length;

    // Post Caption Verisi
    final String? postCaption = widget.activity['postCaption'];

    // Check: Caption var mı? (Resim kontrolünü yukarıda yapıp eledik zaten)
    final bool hasPostCaption = postCaption != null && postCaption.isNotEmpty;

    // Mekan İsmi
    final String placeName =
        widget.activity['place_name'] ?? widget.activity['name'] ?? "";

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- 1. HEADER (Kullanıcı + Mekan) ---
            Row(
              children: [
                // Profil Fotoğrafı
                GestureDetector(
                  onTap: widget.onUserTap,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: ClipOval(
                      child: Image.network(
                        widget.activity['pfp_image_url'] ?? '',
                        fit: BoxFit.cover,
                        errorBuilder: (ctx, err, stack) =>
                            const Icon(Icons.person, color: Colors.grey),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),

                // İsim ve Mekan Bilgisi
                Expanded(
                  child: GestureDetector(
                    onTap: widget.onUserTap,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Nickname
                        Text(
                          widget.activity['nick_name'] ?? "Bilinmeyen",
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        // Mekan İsmi
                        if (placeName.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2.0),
                            child: Row(
                              children: [
                                const Icon(Icons.location_on,
                                    size: 12, color: Colors.blueGrey),
                                const SizedBox(width: 2),
                                Flexible(
                                  child: Text(
                                    placeName,
                                    style: TextStyle(
                                      color: Colors.blueGrey.shade600,
                                      fontSize: 12,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                // Tarih
                Text(
                  widget.activity['created_at'] ?? "",
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),

            // --- 2. DİNAMİK İÇERİK (Sadece Resim ve Yazı) ---
            const SizedBox(height: 12),

            // A) Resim Göster (Yukarıda null check yaptığımız için burada '!' kullanabiliriz veya direkt değişkeni verebiliriz)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 400),
                child: Image.network(
                  postImage,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) =>
                      const SizedBox.shrink(),
                ),
              ),
            ),

            // B) Yazı Göster
            if (hasPostCaption)
              Padding(
                padding: const EdgeInsets.only(top: 10.0),
                child: Text(
                  postCaption,
                  style: const TextStyle(fontSize: 15, height: 1.4),
                ),
              ),

            // --- 3. BUTONLAR (Like / Comment) ---
            const SizedBox(height: 12),
            const Divider(height: 1),
            Padding(
              padding:
                  const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
              child: Row(
                children: [
                  // LIKE BUTTON
                  InkWell(
                    onTap: widget.onLikePressed,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.all(4.0),
                      child: Row(
                        children: [
                          Icon(
                            liked ? Icons.favorite : Icons.favorite_border,
                            color: liked ? Colors.pink : Colors.grey.shade600,
                            size: 22,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '$likesCount',
                            style: TextStyle(
                                color:
                                    liked ? Colors.pink : Colors.grey.shade700,
                                fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  // COMMENT BUTTON
                  InkWell(
                    onTap: () {
                      // Yorumları aç/kapa mantığı eklenebilir
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.all(4.0),
                      child: Row(
                        children: [
                          Icon(Icons.chat_bubble_outline_rounded,
                              color: Colors.grey.shade600, size: 22),
                          const SizedBox(width: 6),
                          Text(
                            '$commentCount',
                            style: TextStyle(
                                color: Colors.grey.shade700,
                                fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // --- 4. YORUM BÖLÜMÜ ---
            CommentSection(
              comments: _currentComments,
              onCommentSubmitted: (text, parentId) async {
                try {
                  var rawId =
                      widget.activity['activity_id'] ?? widget.activity['id'];
                  int actId = 0;
                  if (rawId is int) {
                    actId = rawId;
                  } else {
                    actId = int.tryParse(rawId.toString()) ?? 0;
                  }

                  // 1. API'ye Gönder
                  await ApiProvider().addComment(
                    activityId: actId,
                    text: text,
                    parentId: parentId,
                  );

                  if (!mounted) return;

                  // 2. EKRANI GÜNCELLE
                  final session = UserSession();
                  setState(() {
                    _currentComments.add(Comment(
                      id: "temp_${DateTime.now().millisecondsSinceEpoch}",
                      text: text,
                      userId: session.userId ?? "0",
                      nickName: session.nickName ?? "Ben",
                      pfpImageUrl: session.pfpUrl ?? "",
                      parentId: parentId,
                      createdAt: "Şimdi",
                    ));
                  });

                  // 3. Yenileme isteği
                  widget.onRefreshRequest?.call();
                } catch (e) {
                  print("Hata: $e");
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Hata: $e")),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
