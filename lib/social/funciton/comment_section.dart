import 'package:flutter/material.dart';
import 'package:routeappyeni/social/funciton/comment_model.dart';

class CommentSection extends StatefulWidget {
  final List<Comment> comments;
  final Function(String text, String? parentId) onCommentSubmitted;

  // ✅ YENİ: Yorumdaki kullanıcıya tıklandığında çağrılacak callback
  final void Function(String nickName)? onUserTap;

  const CommentSection({
    Key? key,
    required this.comments,
    required this.onCommentSubmitted,
    this.onUserTap,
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
    setState(() {
      _isRootListExpanded = !_isRootListExpanded;
    });
  }

  List<Widget> _buildCommentList() {
    if (widget.comments.isEmpty) return [];

    final List<Comment> rootComments = [];
    final Map<String, List<Comment>> replies = {};

    for (var comment in widget.comments) {
      bool isRoot = comment.parentId == null ||
          comment.parentId!.trim().isEmpty ||
          comment.parentId == "null";

      if (isRoot) {
        rootComments.add(comment);
      } else {
        if (!replies.containsKey(comment.parentId)) {
          replies[comment.parentId!] = [];
        }
        replies[comment.parentId!]!.add(comment);
      }
    }

    final List<Widget> widgetList = [];
    int rootCountToShow = _isRootListExpanded ? rootComments.length : 2;
    if (rootCountToShow > rootComments.length) {
      rootCountToShow = rootComments.length;
    }

    for (int i = 0; i < rootCountToShow; i++) {
      var root = rootComments[i];

      widgetList.add(_CommentItem(
        comment: root,
        isReply: false,
        onReplyPressed: _handleReplyPressed,
        onUserTap: widget.onUserTap, // ✅ YENİ: Callback iletiliyor
      ));

      if (replies.containsKey(root.id)) {
        final rootReplies = replies[root.id]!;
        final bool isExpanded = _expandedCommentIds.contains(root.id);
        final int replyCountToShow = isExpanded ? rootReplies.length : 1;

        for (int j = 0; j < replyCountToShow && j < rootReplies.length; j++) {
          widgetList.add(_CommentItem(
            comment: rootReplies[j],
            isReply: true,
            onReplyPressed: _handleReplyPressed,
            onUserTap: widget.onUserTap, // ✅ YENİ: Callback iletiliyor
          ));
        }

        if (rootReplies.length > 1) {
          widgetList.add(Padding(
            padding: const EdgeInsets.only(left: 56.0, bottom: 8.0, top: 0),
            child: InkWell(
              onTap: () => _toggleReplies(root.id),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 20, height: 1, color: Colors.grey[400]),
                  const SizedBox(width: 8),
                  Text(
                    isExpanded
                        ? "Yanıtları gizle"
                        : "Diğer ${rootReplies.length - 1} yanıtı gör...",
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
      widgetList.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 16.0),
          child: InkWell(
            onTap: _toggleRootList,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                Text(
                  _isRootListExpanded
                      ? "Daha az yorum göster"
                      : "Tüm ${rootComments.length} yorumu gör...",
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
                )
              ],
            ),
          ),
        ),
      );
    }

    return widgetList;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Text(
              "Yorumlar",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          if (_replyingToId != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                    Icon(Icons.reply, size: 16, color: Colors.blue.shade700),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "${_replyingToName} kişisine yanıt veriliyor",
                        style: TextStyle(
                            color: Colors.blue.shade700,
                            fontWeight: FontWeight.w600,
                            fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    InkWell(
                      onTap: _cancelReplyMode,
                      child: Icon(Icons.close,
                          size: 18, color: Colors.blue.shade700),
                    )
                  ],
                ),
              ),
            ),
          _ExpandableCommentInput(
            key: _inputKey,
            onSubmitted: _handleSend,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8.0),
            child: Divider(thickness: 1, height: 1),
          ),
          if (widget.comments.isEmpty)
            Padding(
              padding: const EdgeInsets.all(40.0),
              child: Center(
                child: Column(
                  children: [
                    Icon(Icons.chat_bubble_outline_rounded,
                        size: 40, color: Colors.grey[300]),
                    const SizedBox(height: 10),
                    Text("Henüz yorum yok.",
                        style: TextStyle(color: Colors.grey[400])),
                  ],
                ),
              ),
            )
          else
            ..._buildCommentList(),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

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
    setState(() {
      _isExpanded = true;
    });
    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted) _focusNode.requestFocus();
    });
  }

  void _toggleInput() {
    setState(() {
      _isExpanded = !_isExpanded;
    });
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
      setState(() {
        _isExpanded = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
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
        padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 16.0),
        decoration: BoxDecoration(
          color: Colors.grey[100],
          borderRadius: BorderRadius.circular(24.0),
        ),
        child: Row(
          children: [
            const Icon(Icons.edit, size: 16, color: Colors.blueAccent),
            const SizedBox(width: 12),
            Text(
              "Yorum yazmak için dokun...",
              style: TextStyle(color: Colors.grey[600], fontSize: 14),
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
              hintText: "Yorumunuzu yazın...",
              filled: true,
              fillColor: Colors.white,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide:
                    BorderSide(color: Colors.blueAccent.withOpacity(0.5)),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        CircleAvatar(
          radius: 22,
          backgroundColor: Colors.blueAccent,
          child: IconButton(
            icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
            onPressed: _submit,
          ),
        ),
      ],
    );
  }
}

class _CommentItem extends StatelessWidget {
  final Comment comment;
  final bool isReply;
  final Function(String id, String name) onReplyPressed;
  final void Function(String nickName)? onUserTap; // ✅ YENİ

  const _CommentItem({
    required this.comment,
    required this.isReply,
    required this.onReplyPressed,
    this.onUserTap, // ✅ YENİ
  });

  @override
  Widget build(BuildContext context) {
    final double leftPadding = isReply ? 40.0 : 16.0;
    final double pfpSize = isReply ? 24.0 : 32.0;

    return Padding(
      padding: EdgeInsets.only(
          top: 8.0, bottom: 8.0, left: leftPadding, right: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ✅ Avatar - Tıklanabilir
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
                  margin: const EdgeInsets.only(right: 10, top: 4),
                  child: ClipOval(
                    child: (comment.pfpImageUrl.isNotEmpty)
                        ? Image.network(
                            comment.pfpImageUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (ctx, err, stack) => Container(
                              color: Colors.grey[200],
                              child: Icon(Icons.person,
                                  color: Colors.grey, size: pfpSize * 0.7),
                            ),
                          )
                        : Container(
                            color: Colors.grey[200],
                            child: Icon(Icons.person,
                                color: Colors.grey, size: pfpSize * 0.7),
                          ),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        // ✅ Nickname - Tıklanabilir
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
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: Colors.deepPurple, // Tıklanabilir görünüm
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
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
                    const SizedBox(height: 2),
                    Text(
                      comment.text,
                      style: TextStyle(
                          color: Colors.black87.withOpacity(0.8), fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: EdgeInsets.only(left: pfpSize + 10, top: 4),
            child: InkWell(
              onTap: () {
                onReplyPressed(comment.id, comment.nickName);
              },
              child: Text(
                "Yanıtla",
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey[600]),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(String dateStr) {
    if (dateStr.length > 10 && dateStr.contains(' ')) {
      return dateStr;
    }
    return dateStr;
  }
}
