import 'package:flutter/material.dart';
import 'package:routeappyeni/social/funciton/comment_model.dart';
import 'package:routeappyeni/auth/user_session.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';

class CommentSection extends StatefulWidget {
  final List<Comment> comments;
  final Function(String text, String? parentId) onCommentSubmitted;
  final Future<void> Function(String commentId)? onCommentDeleted;
  final void Function(String nickName)? onUserTap;
  final String commentSource;
  final bool isActivityOwner;

  const CommentSection({
    Key? key,
    required this.comments,
    required this.onCommentSubmitted,
    this.onCommentDeleted,
    this.onUserTap,
    this.commentSource = 'comments',
    this.isActivityOwner = false,
  }) : super(key: key);

  @override
  State<CommentSection> createState() => _CommentSectionState();
}

class _CommentSectionState extends State<CommentSection> {
  String? _replyingToId;
  String? _replyingToName;
  final GlobalKey<_ExpandableCommentInputState> _inputKey = GlobalKey();

  final Set<String> _expandedCommentIds = {};
  bool _isRootListExpanded = false;

  String get _myNick => UserSession().nickName ?? '';

  void _handleReplyPressed(String commentId, String nickname) {
    setState(() {
      _replyingToId = commentId;
      _replyingToName = nickname;
    });
    _inputKey.currentState?.openInputAndFocus();
  }

  void _cancelReplyMode() {
    setState(() {
      _replyingToId = null;
      _replyingToName = null;
    });
  }

  Future<void> _handleSend(String text) async {
    await widget.onCommentSubmitted(text, _replyingToId);
    _cancelReplyMode();
  }

  void _toggleReplies(String rootId) {
    setState(() {
      if (_expandedCommentIds.contains(rootId)) {
        _expandedCommentIds.remove(rootId);
      } else {
        _expandedCommentIds.add(rootId);
      }
    });
  }

  void _toggleRootList() {
    setState(() => _isRootListExpanded = !_isRootListExpanded);
  }

  // ── Yorum bildir dialog ───────────────────────────────────────────────────

  Future<void> _showReportDialog(String commentId, String nickName) async {
    const reasons = {
      'spam': 'Spam / İstenmeyen içerik',
      'inappropriate': 'Uygunsuz içerik',
      'child_abuse': 'Çocuk istismarı / CSAE',
      'harassment': 'Taciz veya zorbalık',
      'hate_speech': 'Nefret söylemi',
      'other': 'Diğer',
    };

    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          '@$nickName yorumunu bildir',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        children: reasons.entries
            .map((e) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, e.key),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(e.value, style: const TextStyle(fontSize: 14)),
                  ),
                ))
            .toList(),
      ),
    );

    if (selected == null || !mounted) return;

    final result = await ApiProvider().reportComment(
      commentId: commentId,
      reason: selected,
      source: widget.commentSource,
    );
    if (!mounted) return;
    final msg = switch (result) {
      'ok' => 'Yorum bildirildi ✅',
      'duplicate' => 'Bu yorumu zaten raporladınız.',
      _ => 'Bir hata oluştu',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF1C1C1C),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }

  // ── Yorum sil dialog ──────────────────────────────────────────────────────

  Future<void> _showDeleteDialog(String commentId) async {
    if (widget.onCommentDeleted == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Yorumu sil',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: const Text(
          'Bu yorumu silmek istediğine emin misin? Bu işlem geri alınamaz.',
          style: TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text(
              'Sil',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await widget.onCommentDeleted!(commentId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Yorum silindi'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF1C1C1C),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Yorum silinemedi'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.red.shade700,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
    }
  }

  // ── Yorum listesi ─────────────────────────────────────────────────────────

  List<Widget> _buildCommentList(double availableWidth) {
    // ── Responsive eşikler ──────────────────────────────────────────────────
    // Dar ekran (slider) → daha az girinti
    final bool isNarrow = availableWidth < 340;
    final double replyIndent = isNarrow ? 28.0 : 40.0;
    final double rootHPad = isNarrow ? 8.0 : 16.0;

    if (widget.comments.isEmpty) return [];

    final List<Comment> rootComments = [];
    final Map<String, List<Comment>> replies = {};

    for (var comment in widget.comments) {
      final isRoot = comment.parentId == null ||
          comment.parentId!.trim().isEmpty ||
          comment.parentId == 'null';
      if (isRoot) {
        rootComments.add(comment);
      } else {
        replies.putIfAbsent(comment.parentId!, () => []).add(comment);
      }
    }

    final List<Widget> widgetList = [];
    int rootCountToShow = _isRootListExpanded
        ? rootComments.length
        : rootComments.length.clamp(0, 2);

    for (int i = 0; i < rootCountToShow; i++) {
      final root = rootComments[i];
      final isOwn = _myNick.isNotEmpty &&
          root.nickName.trim().toLowerCase() == _myNick.trim().toLowerCase();
      final canDelete = isOwn || widget.isActivityOwner;

      widgetList.add(_CommentItem(
        comment: root,
        isReply: false,
        isOwnComment: isOwn,
        onReplyPressed: _handleReplyPressed,
        onUserTap: widget.onUserTap,
        onReportPressed: isOwn ? null : _showReportDialog,
        onDeletePressed: canDelete ? _showDeleteDialog : null,
        hPad: rootHPad,
      ));

      if (replies.containsKey(root.id)) {
        final rootReplies = replies[root.id]!;
        final isExpanded = _expandedCommentIds.contains(root.id);
        final replyCountToShow = isExpanded ? rootReplies.length : 1;

        for (int j = 0; j < replyCountToShow && j < rootReplies.length; j++) {
          final reply = rootReplies[j];
          final isOwnReply = _myNick.isNotEmpty &&
              reply.nickName.trim().toLowerCase() ==
                  _myNick.trim().toLowerCase();
          final canDeleteReply = isOwnReply || widget.isActivityOwner;
          widgetList.add(_CommentItem(
            comment: reply,
            isReply: true,
            isOwnComment: isOwnReply,
            onReplyPressed: _handleReplyPressed,
            onUserTap: widget.onUserTap,
            onReportPressed: isOwnReply ? null : _showReportDialog,
            onDeletePressed: canDeleteReply ? _showDeleteDialog : null,
            hPad: replyIndent,
          ));
        }

        if (rootReplies.length > 1) {
          // expand/collapse butonu — girinti replyIndent'e göre ayarlı
          widgetList.add(Padding(
            padding: EdgeInsets.only(
              left: replyIndent + (isNarrow ? 34.0 : 46.0),
              bottom: 8.0,
              top: 0,
            ),
            child: InkWell(
              onTap: () => _toggleReplies(root.id),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 16, height: 1, color: Colors.grey[400]),
                  const SizedBox(width: 6),
                  Text(
                    isExpanded
                        ? 'Yanıtları gizle'
                        : 'Diğer ${rootReplies.length - 1} yanıtı gör...',
                    style: TextStyle(
                      color: Colors.grey[600],
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ));
        }
      }
    }

    if (rootComments.length > 2) {
      widgetList.add(Padding(
        padding: EdgeInsets.symmetric(vertical: 8.0, horizontal: rootHPad),
        child: InkWell(
          onTap: _toggleRootList,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              Text(
                _isRootListExpanded
                    ? 'Daha az yorum göster'
                    : 'Tüm ${rootComments.length} yorumu gör...',
                style: TextStyle(
                  color: Colors.grey[600],
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                _isRootListExpanded
                    ? Icons.keyboard_arrow_up
                    : Icons.keyboard_arrow_down,
                size: 18,
                color: Colors.grey[600],
              ),
            ],
          ),
        ),
      ));
    }

    return widgetList;
  }

  @override
  Widget build(BuildContext context) {
    // LayoutBuilder ile mevcut genişliği alıp tüm alt widget'lara iletiyoruz
    return LayoutBuilder(
      builder: (context, constraints) {
        final double availableWidth = constraints.maxWidth;

        return Padding(
          padding: const EdgeInsets.only(top: 8.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Text(
                  'Yorumlar',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              if (_replyingToId != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12.0),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(12),
                        topRight: Radius.circular(12),
                      ),
                      border: Border.all(color: Colors.blue.shade100),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.reply,
                            size: 15, color: Colors.blue.shade700),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '$_replyingToName kişisine yanıt veriliyor',
                            style: TextStyle(
                              color: Colors.blue.shade700,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        InkWell(
                          onTap: _cancelReplyMode,
                          child: Icon(Icons.close,
                              size: 16, color: Colors.blue.shade700),
                        ),
                      ],
                    ),
                  ),
                ),
              _ExpandableCommentInput(
                key: _inputKey,
                onSubmitted: _handleSend,
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6.0),
                child: Divider(thickness: 1, height: 1),
              ),
              if (widget.comments.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32.0),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.chat_bubble_outline_rounded,
                            size: 36, color: Colors.grey[300]),
                        const SizedBox(height: 8),
                        Text('Henüz yorum yok.',
                            style: TextStyle(color: Colors.grey[400])),
                      ],
                    ),
                  ),
                )
              else
                ..._buildCommentList(availableWidth),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ExpandableCommentInput
// ─────────────────────────────────────────────────────────────────────────────

class _ExpandableCommentInput extends StatefulWidget {
  final Function(String) onSubmitted;
  const _ExpandableCommentInput({Key? key, required this.onSubmitted})
      : super(key: key);

  @override
  State<_ExpandableCommentInput> createState() =>
      _ExpandableCommentInputState();
}

class _ExpandableCommentInputState extends State<_ExpandableCommentInput>
    with SingleTickerProviderStateMixin {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _isExpanded = false;

  void openInputAndFocus() {
    setState(() => _isExpanded = true);
    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted) _focusNode.requestFocus();
    });
  }

  void _toggleInput() {
    setState(() => _isExpanded = !_isExpanded);
    if (_isExpanded) {
      Future.delayed(const Duration(milliseconds: 100), () {
        _focusNode.requestFocus();
      });
    } else {
      _focusNode.unfocus();
    }
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isNotEmpty) {
      widget.onSubmitted(text);
      _controller.clear();
      _focusNode.unfocus();
      setState(() => _isExpanded = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 6.0),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
        child: _isExpanded ? _buildActiveInput() : _buildInactiveButton(),
      ),
    );
  }

  Widget _buildInactiveButton() {
    return GestureDetector(
      onTap: _toggleInput,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 10.0, horizontal: 14.0),
        decoration: BoxDecoration(
          color: Colors.grey[100],
          borderRadius: BorderRadius.circular(24.0),
        ),
        child: Row(
          children: [
            const Icon(Icons.edit, size: 15, color: Colors.blueAccent),
            const SizedBox(width: 10),
            Text(
              'Yorum yazmak için dokun...',
              style: TextStyle(color: Colors.grey[600], fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveInput() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            controller: _controller,
            focusNode: _focusNode,
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(
              hintText: 'Yorumunuzu yazın...',
              filled: true,
              fillColor: Colors.white,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide:
                    BorderSide(color: Colors.blueAccent.withOpacity(0.5)),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        CircleAvatar(
          radius: 20,
          backgroundColor: Colors.blueAccent,
          child: IconButton(
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
            onPressed: _submit,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _CommentItem
// ─────────────────────────────────────────────────────────────────────────────

class _CommentItem extends StatelessWidget {
  final Comment comment;
  final bool isReply;
  final bool isOwnComment;
  final Function(String id, String name) onReplyPressed;
  final void Function(String nickName)? onUserTap;
  final Future<void> Function(String commentId, String nickName)?
      onReportPressed;
  final Future<void> Function(String commentId)? onDeletePressed;

  /// Sol kenar boşluğu (responsive olarak dışarıdan gelir)
  final double hPad;

  const _CommentItem({
    required this.comment,
    required this.isReply,
    required this.isOwnComment,
    required this.onReplyPressed,
    this.onUserTap,
    this.onReportPressed,
    this.onDeletePressed,
    this.hPad = 16.0,
  });

  @override
  Widget build(BuildContext context) {
    final double pfpSize = isReply ? 24.0 : 30.0;
    final bool showMenu =
        (onReportPressed != null) || (onDeletePressed != null);

    return Padding(
      padding: EdgeInsets.only(
        top: 6.0,
        bottom: 6.0,
        left: hPad,
        right: 8.0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Avatar ────────────────────────────────────────────────────
              GestureDetector(
                onTap: () {
                  if (onUserTap != null &&
                      comment.nickName.isNotEmpty &&
                      comment.nickName != 'Unknown') {
                    onUserTap!(comment.nickName);
                  }
                },
                child: Container(
                  width: pfpSize,
                  height: pfpSize,
                  margin: const EdgeInsets.only(right: 8, top: 3),
                  child: ClipOval(
                    child: comment.pfpImageUrl.isNotEmpty
                        ? Image.network(
                            comment.pfpImageUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (ctx, err, stack) => Container(
                              color: Colors.grey[200],
                              child: Icon(Icons.person,
                                  color: Colors.grey, size: pfpSize * 0.65),
                            ),
                          )
                        : Container(
                            color: Colors.grey[200],
                            child: Icon(Icons.person,
                                color: Colors.grey, size: pfpSize * 0.65),
                          ),
                  ),
                ),
              ),

              // ── İçerik ────────────────────────────────────────────────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Nick satırı: Wrap ile taşma tamamen önlendi ─────────
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      runSpacing: 2,
                      children: [
                        GestureDetector(
                          onTap: () {
                            if (onUserTap != null &&
                                comment.nickName.isNotEmpty &&
                                comment.nickName != 'Unknown') {
                              onUserTap!(comment.nickName);
                            }
                          },
                          child: Text(
                            comment.nickName,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: isOwnComment
                                  ? const Color(0xFF2BAE9A)
                                  : Colors.deepPurple,
                            ),
                          ),
                        ),
                        if (isOwnComment)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2BAE9A).withOpacity(0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Sen',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF2BAE9A),
                              ),
                            ),
                          ),
                        if (comment.createdAt.isNotEmpty)
                          Text(
                            _formatDate(comment.createdAt),
                            style: TextStyle(
                              color: Colors.grey[500],
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      comment.text,
                      style: TextStyle(
                        color: Colors.black87.withOpacity(0.8),
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),

              // ── 3 nokta menü ───────────────────────────────────────────────
              if (showMenu)
                SizedBox(
                  width: 26,
                  height: 26,
                  child: PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    iconSize: 15,
                    icon: Icon(Icons.more_horiz,
                        size: 15, color: Colors.grey[400]),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    itemBuilder: (_) => [
                      if (onDeletePressed != null)
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(children: [
                            Icon(Icons.delete_outline_rounded,
                                size: 15, color: Colors.red[400]),
                            const SizedBox(width: 8),
                            Text(
                              'Yorumu sil',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.red[400],
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ]),
                        ),
                      if (!isOwnComment && onReportPressed != null)
                        PopupMenuItem(
                          value: 'report',
                          child: Row(children: [
                            Icon(Icons.flag_rounded,
                                size: 15, color: Colors.red[400]),
                            const SizedBox(width: 8),
                            Text(
                              'Bildir',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.red[400],
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ]),
                        ),
                    ],
                    onSelected: (val) {
                      if (val == 'delete') {
                        onDeletePressed!(comment.id);
                      } else if (val == 'report') {
                        onReportPressed!(comment.id, comment.nickName);
                      }
                    },
                  ),
                ),
            ],
          ),

          // ── Yanıtla ───────────────────────────────────────────────────────
          Padding(
            padding: EdgeInsets.only(left: pfpSize + 8, top: 3),
            child: InkWell(
              onTap: () => onReplyPressed(comment.id, comment.nickName),
              child: Text(
                'Yanıtla',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[600],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(String dateStr) {
    if (dateStr.isEmpty) return '';
    try {
      final dt = DateTime.parse(dateStr).toLocal();
      final day = dt.day.toString().padLeft(2, '0');
      final month = dt.month.toString().padLeft(2, '0');
      final year = dt.year;
      final hour = dt.hour.toString().padLeft(2, '0');
      final minute = dt.minute.toString().padLeft(2, '0');
      return '$day/$month/$year $hour:$minute';
    } catch (_) {
      return dateStr;
    }
  }
}
