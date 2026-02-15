// lib/social/funciton/activity_card_module.dart

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/comment_model.dart';
import 'package:routeappyeni/social/funciton/comment_section.dart';
import '/flask_request/api_provider.dart';
import 'package:routeappyeni/auth/user_session.dart';

class ActivityCard extends StatefulWidget {
  // Sadece MODEL alıyoruz. Map yok.
  final ActivityModel activity;

  // Opsiyonel: Karta tıklandığında ne olacağını dışarıdan belirleyebiliriz
  final VoidCallback? onUserTap;

  // ✅ YENİ: Yorumlardaki kullanıcılara tıklandığında
  final void Function(String nickName)? onCommentUserTap;

  const ActivityCard({
    Key? key,
    required this.activity,
    this.onUserTap,
    this.onCommentUserTap,
  }) : super(key: key);

  @override
  State<ActivityCard> createState() => _ActivityCardState();
}

class _ActivityCardState extends State<ActivityCard> {
  late List<Comment> _comments;
  late bool _isLiked;
  late int _likesCount;
  bool _likeLock = false;

  @override
  void initState() {
    super.initState();
    // Modelden gelen verileri yerel state'e alıyoruz
    _comments = List.from(widget.activity.comments);
    _isLiked = widget.activity.isLikedByMe;
    _likesCount = widget.activity.likesCount;
  }

  // 🔥 EKLENEN KISIM: Veri güncellendiğinde (Refresh yapınca) burası çalışır
  @override
  void didUpdateWidget(covariant ActivityCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Eğer üst katmandan gelen activity verisi değiştiyse, yerel state'i güncelle
    if (widget.activity != oldWidget.activity) {
      setState(() {
        _isLiked = widget.activity.isLikedByMe;
        _likesCount = widget.activity.likesCount;
        _comments = List.from(widget.activity.comments);
      });
    }
  }

  // --- ACTIONS ---

  Future<void> _toggleLike() async {
    if (_likeLock) return;

    // 🔥 GÜVENLİK KONTROLÜ: ID 0 ise işlem yapma
    if (widget.activity.id == 0) {
      debugPrint("⚠️ Activity ID 0, like işlemi iptal edildi.");
      return;
    }

    setState(() => _likeLock = true);

    final previousState = _isLiked;

    // Optimistik UI: Önce arayüzü güncelle
    setState(() {
      _isLiked = !_isLiked;
      _likesCount += _isLiked ? 1 : -1;
    });

    try {
      await ApiProvider().toggleLike(widget.activity.id);
      // Modeli de güncelleyelim ki sayfa değişip geri gelirse tutarlı olsun
      widget.activity.isLikedByMe = _isLiked;
    } catch (e) {
      // Hata olursa geri al
      setState(() {
        _isLiked = previousState;
        _likesCount += _isLiked ? 1 : -1;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Hata: $e")));
    } finally {
      if (mounted) setState(() => _likeLock = false);
    }
  }

  Future<void> _addComment(String text, String? parentId) async {
    try {
      await ApiProvider().addComment(
        activityId: widget.activity.id,
        text: text,
        parentId: parentId,
      );

      if (!mounted) return;
      final session = UserSession();

      setState(() {
        _comments.add(Comment(
          id: "temp_${DateTime.now().millisecondsSinceEpoch}",
          text: text,
          nickName: session.nickName ?? "Ben",
          pfpImageUrl: session.pfpUrl ?? "",
          parentId: parentId,
          createdAt: "Şimdi",
        ));
      });
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Yorum eklenemedi")));
    }
  }

  // --- UI ---

  @override
  Widget build(BuildContext context) {
    // Resim yoksa gösterme
    if (widget.activity.postImage.isEmpty) return const SizedBox.shrink();

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            const SizedBox(height: 12),
            _buildPostImage(),
            if (widget.activity.postCaption.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10.0),
                child: Text(widget.activity.postCaption,
                    style: const TextStyle(fontSize: 15, height: 1.4)),
              ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            Padding(
              padding:
                  const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
              child: Row(
                children: [
                  _buildLikeButton(),
                  const SizedBox(width: 20),
                  _buildCommentIndicator(),
                ],
              ),
            ),
            // ✅ YENİ: onCommentUserTap callback'ini CommentSection'a iletiyoruz
            CommentSection(
              comments: _comments,
              onCommentSubmitted: _addComment,
              onUserTap: widget.onCommentUserTap, // 👈 YENİ
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        GestureDetector(
          onTap: widget.onUserTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.grey.shade200)),
            child: ClipOval(
              child: widget.activity.pfpImageUrl.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: widget.activity.pfpImageUrl,
                      fit: BoxFit.cover,
                      placeholder: (_, __) =>
                          Container(color: Colors.grey[200]),
                      errorWidget: (_, __, ___) =>
                          const Icon(Icons.person, color: Colors.grey),
                    )
                  : const Icon(Icons.person, color: Colors.grey),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: GestureDetector(
            onTap: widget.onUserTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.activity.nickName,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 16)),
                if (widget.activity.placeName.isNotEmpty)
                  Row(
                    children: [
                      const Icon(Icons.location_on,
                          size: 12, color: Colors.blueGrey),
                      const SizedBox(width: 2),
                      Flexible(
                        child: Text(
                          widget.activity.placeName,
                          style: const TextStyle(
                              fontSize: 12, color: Colors.blueGrey),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        Text(widget.activity.createdAt,
            style: const TextStyle(fontSize: 11, color: Colors.grey)),
      ],
    );
  }

  Widget _buildPostImage() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 400),
        child: CachedNetworkImage(
          imageUrl: widget.activity.postImage,
          width: double.infinity,
          fit: BoxFit.cover,
          memCacheHeight: 800,
          placeholder: (context, url) =>
              Container(height: 200, color: Colors.grey[200]),
          errorWidget: (_, __, ___) =>
              const SizedBox(height: 200, child: Icon(Icons.broken_image)),
        ),
      ),
    );
  }

  Widget _buildLikeButton() {
    return InkWell(
      onTap: _toggleLike,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(4.0),
        child: Row(
          children: [
            Icon(
              _isLiked ? Icons.favorite : Icons.favorite_border,
              color: _isLiked ? Colors.pink : Colors.grey.shade600,
              size: 22,
            ),
            const SizedBox(width: 6),
            Text('$_likesCount',
                style: TextStyle(
                    color: _isLiked ? Colors.pink : Colors.grey.shade700,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _buildCommentIndicator() {
    return Padding(
      padding: const EdgeInsets.all(4.0),
      child: Row(
        children: [
          Icon(Icons.chat_bubble_outline_rounded,
              color: Colors.grey.shade600, size: 22),
          const SizedBox(width: 6),
          Text('${_comments.length}',
              style: TextStyle(
                  color: Colors.grey.shade700, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
