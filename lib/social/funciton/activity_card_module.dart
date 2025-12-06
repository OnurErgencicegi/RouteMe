import 'package:flutter/material.dart';
import 'package:routeappyeni/social/funciton/comment_model.dart';
import 'comment_section.dart';

// Ortak ActivityCard Widget
class ActivityCard extends StatelessWidget {
  final Map<String, dynamic> activity;
  final VoidCallback? onLikePressed;

  const ActivityCard({Key? key, required this.activity, this.onLikePressed})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    final liked = activity['liked_by_user'] ?? false;
    final likesCount = activity['likes'] ?? 0;
    final comments = (activity['comments'] as List<dynamic>? ?? [])
        .map((c) =>
            c is Comment ? c : Comment.fromJson(c as Map<String, dynamic>))
        .toList();

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.network(activity['pfp_image_url'] ?? '',
                        fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    activity['nick_name'] ?? "Bilinmeyen",
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 16),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (activity['postImage'] != null &&
                activity['postImage'].isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(activity['postImage'],
                    width: double.infinity, height: 180, fit: BoxFit.cover),
              ),
            if (activity['postCaption'] != null &&
                activity['postCaption'].isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4.0),
                child: Text(activity['postCaption']),
              ),
            Row(
              children: [
                IconButton(
                  icon: Icon(liked ? Icons.favorite : Icons.favorite_border,
                      color: liked ? Colors.pink : Colors.grey),
                  onPressed: onLikePressed,
                ),
                Text('$likesCount'),
              ],
            ),
            CommentSection(comments: comments),
            Padding(
              padding: const EdgeInsets.only(top: 4.0),
              child: Text(activity['created_at'] ?? "",
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ),
          ],
        ),
      ),
    );
  }
}
