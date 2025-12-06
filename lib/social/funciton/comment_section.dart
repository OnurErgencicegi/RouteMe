import 'package:flutter/material.dart';
import 'comment_model.dart';

// Bu dosya sadece comment'leri ActivityCard'dan ayırmak ve yönetmek için

class CommentSection extends StatelessWidget {
  final List<Comment> comments;

  const CommentSection({Key? key, required this.comments}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (comments.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: comments.map((comment) {
          final isReply = comment.parentId != null;
          return Padding(
            padding: EdgeInsets.only(
              top: 2.0,
              bottom: 2.0,
              left: isReply ? 20.0 : 0.0, // Yanıt ise sağa kaydır
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  margin: const EdgeInsets.only(right: 6),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(15),
                    child:
                        Image.network(comment.pfpImageUrl, fit: BoxFit.cover),
                  ),
                ),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: "${comment.nickName}: ",
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.black,
                          ),
                        ),
                        TextSpan(
                          text: comment.text,
                          style: const TextStyle(color: Colors.black),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}
