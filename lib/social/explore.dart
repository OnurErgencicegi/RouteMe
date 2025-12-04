import 'package:flutter/material.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'funciton/comment_model.dart';

class Explore extends StatefulWidget {
  const Explore({Key? key}) : super(key: key);

  @override
  State<Explore> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<Explore> {
  late Future<List<Map<String, dynamic>>> _activitiesFuture;
  List<Map<String, dynamic>> activities = [];
  bool _likeLock = false;

  @override
  void initState() {
    super.initState();
    _loadActivities();
  }

  void _loadActivities() {
    _activitiesFuture = ApiProvider().fetchExploreFeed();
    _activitiesFuture.then((data) {
      setState(() {
        activities = data.map((activity) {
          activity['comments'] = (activity['comments'] ?? [])
              .map((c) => Comment.fromJson(c))
              .toList();
          return activity;
        }).toList();
      });
    });
  }

  void _toggleLike(int index) async {
    if (_likeLock) return;
    _likeLock = true;

    final activity = activities[index];
    final activityId = activity['id'];
    final liked = activity['liked_by_user'] ?? false;

    setState(() {
      activities[index]['liked_by_user'] = !liked;
      activities[index]['likes'] = (activity['likes'] ?? 0) + (liked ? -1 : 1);
    });

    try {
      await ApiProvider().toggleLike(activityId);
    } catch (e) {
      setState(() {
        activities[index]['liked_by_user'] = liked;
        activities[index]['likes'] = activity['likes'];
      });
      debugPrint("🛑 Error toggling like: $e");
    } finally {
      _likeLock = false;
    }
  }

  List<Comment> parseComments(List<dynamic> commentsJson) {
    return commentsJson.map((c) => Comment.fromJson(c)).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Explore Feed'), centerTitle: true),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _activitiesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Hata: ${snapshot.error}'));
          }
          if (activities.isEmpty) {
            return const Center(child: Text('Aktivite bulunamadı.'));
          }

          return ListView.builder(
            itemCount: activities.length,
            itemBuilder: (context, index) {
              final activity = activities[index];
              final liked = activity['liked_by_user'] ?? false;
              final likesCount = activity['likes'] ?? 0;
              final comments = (activity['comments'] as List<dynamic>?)
                      ?.map((c) => c is Comment
                          ? c
                          : Comment.fromJson(c as Map<String, dynamic>))
                      .toList() ??
                  [];

              return Card(
                margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                elevation: 2,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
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
                              child: Image.network(
                                  activity['pfp_image_url'] ?? '',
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
                        Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(activity['postImage'],
                                  width: double.infinity,
                                  height: 180,
                                  fit: BoxFit.cover),
                            ),
                            if (activity['imageUrl'] != null &&
                                activity['imageUrl'] != "")
                              Positioned(
                                top: 8,
                                left: 8,
                                child: Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.network(activity['imageUrl'],
                                          width: 40,
                                          height: 40,
                                          fit: BoxFit.cover),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(activity['name'] ?? "Bilinmeyen",
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                            shadows: [
                                              Shadow(
                                                  blurRadius: 4,
                                                  color: Colors.black45,
                                                  offset: Offset(1, 1))
                                            ])),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      const SizedBox(height: 8),
                      if (activity['postCaption'] != null &&
                          activity['postCaption'].isNotEmpty)
                        Padding(
                            padding: const EdgeInsets.only(top: 4.0),
                            child: Text(activity['postCaption'])),
                      Row(
                        children: [
                          IconButton(
                            icon: Icon(
                                liked ? Icons.favorite : Icons.favorite_border,
                                color: liked ? Colors.pink : Colors.grey),
                            onPressed: () => _toggleLike(index),
                          ),
                          Text('$likesCount'),
                        ],
                      ),
                      if (comments.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: comments.map((comment) {
                              return Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 2.0),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 30,
                                      height: 30,
                                      margin: const EdgeInsets.only(right: 6),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(15),
                                        child: Image.network(
                                            comment.pfpImageUrl,
                                            fit: BoxFit.cover),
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
                                                    color: Colors.black)),
                                            TextSpan(
                                                text: comment.text,
                                                style: const TextStyle(
                                                    color: Colors.black)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.only(top: 4.0),
                        child: Text(activity['created_at'] ?? "",
                            style: const TextStyle(
                                fontSize: 12, color: Colors.grey)),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
