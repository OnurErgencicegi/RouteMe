import 'package:flutter/material.dart';
import 'package:routeappyeni/social/funciton/comment_model.dart';
import 'comment_section.dart';
import '/flask_request/api_provider.dart';

// --- YENİ EKLENEN IMPORT ---
import 'package:routeappyeni/auth/user_session.dart';
// ---------------------------

class ActivityCard extends StatefulWidget {
  final Map<String, dynamic> activity;
  final VoidCallback? onLikePressed;
  final VoidCallback? onRefreshRequest;

  const ActivityCard({
    Key? key,
    required this.activity,
    this.onLikePressed,
    this.onRefreshRequest,
  }) : super(key: key);

  @override
  State<ActivityCard> createState() => _ActivityCardState();
}

class _ActivityCardState extends State<ActivityCard> {
  // Yorumları tutacağımız yerel liste
  List<Comment> _currentComments = [];

  @override
  void initState() {
    super.initState();
    // Başlangıçta gelen veriyi parse et
    _parseComments();
  }

  // Eğer üst widget (Parent) sayfayı yenilerse, buradaki veriyi de güncelle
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
    final liked = widget.activity['liked_by_user'] ?? false;
    final likesCount = widget.activity['likes'] ?? 0;

    // Yorum sayısı artık yerel listeden (güncel halinden) alınıyor
    final int commentCount = _currentComments.length;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- HEADER ---
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.network(
                      widget.activity['pfp_image_url'] ?? '',
                      fit: BoxFit.cover,
                      errorBuilder: (ctx, err, stack) =>
                          const Icon(Icons.person),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.activity['nick_name'] ?? "Bilinmeyen",
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
              ],
            ),

            // --- POST IMAGE & CAPTION ---
            if (widget.activity['postImage'] != null &&
                widget.activity['postImage'].isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(widget.activity['postImage'],
                    width: double.infinity, height: 180, fit: BoxFit.cover),
              ),
            if (widget.activity['postCaption'] != null &&
                widget.activity['postCaption'].isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4.0),
                child: Text(widget.activity['postCaption']),
              ),

            // --- BUTONLAR ---
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8.0),
              child: Row(
                children: [
                  // LIKE
                  InkWell(
                    onTap: widget.onLikePressed,
                    child: Row(
                      children: [
                        Icon(
                          liked ? Icons.favorite : Icons.favorite_border,
                          color: liked ? Colors.pink : Colors.grey,
                        ),
                        const SizedBox(width: 4),
                        Text('$likesCount'),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  // COMMENT ICON & COUNT
                  InkWell(
                    onTap: () {}, // İstersen input'a odakla
                    child: Row(
                      children: [
                        const Icon(Icons.chat_bubble_outline_rounded,
                            color: Colors.grey),
                        const SizedBox(width: 4),
                        Text('$commentCount'),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const Divider(height: 1),

            // --- COMMENT SECTION ---
            CommentSection(
              comments: _currentComments, // Yerel listeyi veriyoruz
              onCommentSubmitted: (text, parentId) async {
                try {
                  var rawId = widget.activity['id'];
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

                  // 2. BAŞARILI OLDUYSA EKRANI GÜNCELLE (Optimistic Update)
                  // ARTIK GLOBAL UserSession KUTUSUNDAN BİLGİLERİ ALIYORUZ!

                  final session = UserSession(); // Kutuyu çağır

                  setState(() {
                    _currentComments.add(Comment(
                      id: "temp_${DateTime.now().millisecondsSinceEpoch}", // Geçici ID
                      text: text,

                      // --- GÜNCELLENEN KISIM ---
                      userId: session.userId ?? "0",
                      nickName: session.nickName ??
                          "Ben", // Session boşsa 'Ben' yazar
                      pfpImageUrl:
                          session.pfpUrl ?? "", // Session boşsa boş resim
                      // -------------------------

                      parentId: parentId,
                      createdAt: "Şimdi",
                    ));
                  });

                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text("Yorum gönderildi!"),
                        duration: Duration(seconds: 1),
                        backgroundColor: Colors.green),
                  );

                  // 3. Arka planda veriyi yenile (Gerçek veriyi çekmek için)
                  if (widget.onRefreshRequest != null) {
                    widget.onRefreshRequest!();
                  }
                } catch (e) {
                  print("Hata: $e");
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Hata: $e")),
                  );
                }
              },
            ),

            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Text(
                widget.activity['created_at'] ?? "",
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
