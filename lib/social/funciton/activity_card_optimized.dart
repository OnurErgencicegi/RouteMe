// lib/social/function/activity_card_optimized.dart

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/comment_model.dart';
import 'package:routeappyeni/social/funciton/comment_section.dart';
import '/flask_request/api_provider.dart';
import 'package:routeappyeni/auth/user_session.dart';

class ActivityCardOptimized extends StatefulWidget {
  final ActivityModel activity;
  final VoidCallback? onUserTap;
  final void Function(String nickName)? onCommentUserTap;

  const ActivityCardOptimized({
    Key? key,
    required this.activity,
    this.onUserTap,
    this.onCommentUserTap,
  }) : super(key: key);

  @override
  State<ActivityCardOptimized> createState() => _ActivityCardOptimizedState();
}

class _ActivityCardOptimizedState extends State<ActivityCardOptimized> {
  late List<Comment> _comments;
  late bool _isLiked;
  late int _likesCount;
  late int _commentCount;

  bool _likeLock = false;

  bool _commentsExpanded = false;
  bool _commentsLoading = false;
  bool _commentsLoaded = false;

  @override
  void initState() {
    super.initState();
    _comments = [];
    _isLiked = widget.activity.isLikedByMe;
    _likesCount = widget.activity.likesCount;
    _commentCount = widget.activity.commentCount;
  }

  @override
  void didUpdateWidget(covariant ActivityCardOptimized oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activity != oldWidget.activity) {
      setState(() {
        _isLiked = widget.activity.isLikedByMe;
        _likesCount = widget.activity.likesCount;
        _commentCount = widget.activity.commentCount;

        if (widget.activity.id != oldWidget.activity.id) {
          _comments = [];
          _commentsLoaded = false;
          _commentsExpanded = false;
        }
      });
    }
  }

  // ============================================================
  // 🚀 LAZY LOAD COMMENTS
  // ============================================================

  Future<void> _loadComments() async {
    if (_commentsLoaded || _commentsLoading) return;

    setState(() => _commentsLoading = true);

    try {
      final response = await ApiProvider().getComments(widget.activity.id);

      if (response != null && mounted) {
        setState(() {
          _comments = response;
          _commentsLoaded = true;
        });
      }
    } catch (e) {
      debugPrint("❌ Comment loading error: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Yorumlar yüklenemedi")),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _commentsLoading = false);
      }
    }
  }

  void _toggleComments() {
    setState(() {
      _commentsExpanded = !_commentsExpanded;
    });

    if (_commentsExpanded && !_commentsLoaded) {
      _loadComments();
    }
  }

  // ============================================================
  // LIKE ACTION (Optimistic UI)
  // ============================================================

  Future<void> _toggleLike() async {
    if (_likeLock || widget.activity.id == 0) return;

    setState(() => _likeLock = true);

    final previousState = _isLiked;

    setState(() {
      _isLiked = !_isLiked;
      _likesCount += _isLiked ? 1 : -1;
    });

    try {
      await ApiProvider().toggleLike(widget.activity.id);
      widget.activity.isLikedByMe = _isLiked;
    } catch (e) {
      setState(() {
        _isLiked = previousState;
        _likesCount += _isLiked ? 1 : -1;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Hata: $e")),
        );
      }
    } finally {
      if (mounted) setState(() => _likeLock = false);
    }
  }

  // ============================================================
  // ADD COMMENT
  // ============================================================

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
        _commentCount += 1;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Yorum eklenemedi")),
        );
      }
    }
  }

  // ============================================================
  // UI BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    // ✅ postImage da postCaption da boşsa kart render etme
    final bool hasImage = widget.activity.postImage.isNotEmpty;
    final bool hasCaption = widget.activity.postCaption.isNotEmpty;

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

            // ✅ postImage varsa göster, yoksa atla
            if (hasImage) _buildPostImage(),

            // ✅ postCaption varsa göster (zaten conditional'dı, korundu)
            if (hasCaption)
              Padding(
                padding: EdgeInsets.only(top: hasImage ? 10.0 : 0),
                child: Text(
                  widget.activity.postCaption,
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
                  _buildLikeButton(),
                  const SizedBox(width: 20),
                  _buildCommentButton(),
                ],
              ),
            ),

            if (_commentsExpanded) _buildCommentsSection(),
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
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: ClipOval(
              child: widget.activity.pfpImageUrl.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: widget.activity.pfpImageUrl,
                      fit: BoxFit.cover,
                      memCacheHeight: 100,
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
                Text(
                  widget.activity.nickName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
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
                            fontSize: 12,
                            color: Colors.blueGrey,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        Text(
          widget.activity.createdAt,
          style: const TextStyle(fontSize: 11, color: Colors.grey),
        ),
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
            Text(
              '$_likesCount',
              style: TextStyle(
                color: _isLiked ? Colors.pink : Colors.grey.shade700,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommentButton() {
    return InkWell(
      onTap: _toggleComments,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(4.0),
        child: Row(
          children: [
            Icon(
              _commentsExpanded
                  ? Icons.chat_bubble_rounded
                  : Icons.chat_bubble_outline_rounded,
              color:
                  _commentsExpanded ? Colors.deepPurple : Colors.grey.shade600,
              size: 22,
            ),
            const SizedBox(width: 6),
            Text(
              '$_commentCount',
              style: TextStyle(
                color: _commentsExpanded
                    ? Colors.deepPurple
                    : Colors.grey.shade700,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommentsSection() {
    if (_commentsLoading) {
      return const Padding(
        padding: EdgeInsets.all(16.0),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (!_commentsLoaded) {
      return const Padding(
        padding: EdgeInsets.all(16.0),
        child: Center(child: Text("Yorumlar yükleniyor...")),
      );
    }

    return CommentSection(
      comments: _comments,
      onCommentSubmitted: _addComment,
      onUserTap: widget.onCommentUserTap,
    );
  }
}
