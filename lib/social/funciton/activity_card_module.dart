import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/social/funciton/comment_model.dart';
import 'comment_section.dart';
import '/flask_request/api_provider.dart';
import 'package:routeappyeni/auth/user_session.dart';

class ActivityCard extends StatefulWidget {
  final Map<String, dynamic> activity;
  final VoidCallback? onRefreshRequest;
  final VoidCallback? onUserTap;

  const ActivityCard({
    Key? key,
    required this.activity,
    this.onRefreshRequest,
    this.onUserTap,
  }) : super(key: key);

  @override
  State<ActivityCard> createState() => _ActivityCardState();
}

class _ActivityCardState extends State<ActivityCard> {
  List<Comment> _currentComments = [];
  bool _liked = false;
  int _likesCount = 0;
  bool _likeLock = false;

  @override
  void initState() {
    super.initState();
    _parseComments();
    _liked = widget.activity['liked_by_user'] ?? false;
    _likesCount = widget.activity['likes'] ?? 0;
  }

  @override
  void didUpdateWidget(covariant ActivityCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activity['comments'] != oldWidget.activity['comments']) {
      _parseComments();
    }
    // Eğer activity değiştiyse like ve likesCount da güncellensin
    if (widget.activity['id'] != oldWidget.activity['id']) {
      _liked = widget.activity['liked_by_user'] ?? false;
      _likesCount = widget.activity['likes'] ?? 0;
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

  Future<void> _toggleLike() async {
    if (_likeLock) return;
    _likeLock = true;

    final oldLiked = _liked;
    final oldCount = _likesCount;

    setState(() {
      _liked = !_liked;
      _likesCount += _liked ? 1 : -1;
    });

    try {
      final activityId =
          widget.activity['activity_id'] ?? widget.activity['id'];
      int actId = 0;
      if (activityId is int) {
        actId = activityId;
      } else {
        actId = int.tryParse(activityId.toString()) ?? 0;
      }

      await ApiProvider().toggleLike(actId);
    } catch (e) {
      // Hata olursa geri al
      setState(() {
        _liked = oldLiked;
        _likesCount = oldCount;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Beğeni işlemi başarısız: $e")),
      );
    } finally {
      _likeLock = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? postImage = widget.activity['postImage'];
    if (postImage == null || postImage.isEmpty) {
      return const SizedBox.shrink();
    }

    final int commentCount = _currentComments.length;
    final String? postCaption = widget.activity['postCaption'];
    final bool hasPostCaption = postCaption != null && postCaption.isNotEmpty;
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
            // --- HEADER ---
            Row(
              children: [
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
                      child: (widget.activity['pfp_image_url'] != null &&
                              (widget.activity['pfp_image_url'] as String)
                                  .isNotEmpty)
                          ? CachedNetworkImage(
                              imageUrl: widget.activity['pfp_image_url'] ?? '',
                              fit: BoxFit.cover,
                              memCacheHeight: 88, // 44*2 for retina
                              memCacheWidth: 88,
                              placeholder: (context, url) => Container(
                                color: Colors.grey[200],
                                child: const Center(
                                  child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                ),
                              ),
                              errorWidget: (_, __, ___) => const Icon(
                                Icons.person,
                                color: Colors.grey,
                              ),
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
                        Text(
                          widget.activity['nick_name'] ?? "Bilinmeyen",
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16),
                        ),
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
                                        fontSize: 12),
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
                Text(
                  widget.activity['created_at'] ?? "",
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),

            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 400),
                child: CachedNetworkImage(
                  imageUrl: postImage,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  // 🔥 MEMORY OPTIMIZATION: Limit image resolution
                  memCacheHeight: 800, // Max height constraint * 2 for retina
                  placeholder: (context, url) => Container(
                    color: Colors.grey[200],
                    child: const Center(
                      child: SizedBox(
                        width: 30,
                        height: 30,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                  errorWidget: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
            if (hasPostCaption)
              Padding(
                padding: const EdgeInsets.only(top: 10.0),
                child: Text(
                  postCaption,
                  style: const TextStyle(fontSize: 15, height: 1.4),
                ),
              ),

            const SizedBox(height: 12),
            const Divider(height: 1),
            Padding(
              padding:
                  const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
              child: Row(
                children: [
                  InkWell(
                    onTap: _toggleLike,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.all(4.0),
                      child: Row(
                        children: [
                          Icon(
                            _liked ? Icons.favorite : Icons.favorite_border,
                            color: _liked ? Colors.pink : Colors.grey.shade600,
                            size: 22,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '$_likesCount',
                            style: TextStyle(
                                color:
                                    _liked ? Colors.pink : Colors.grey.shade700,
                                fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  InkWell(
                    onTap: () {},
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

                  await ApiProvider().addComment(
                    activityId: actId,
                    text: text,
                    parentId: parentId,
                  );

                  if (!mounted) return;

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

                  widget.onRefreshRequest?.call();
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Yorum eklenemedi: $e")),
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
