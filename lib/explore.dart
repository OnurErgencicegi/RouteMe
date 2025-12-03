import 'package:flutter/material.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';

class Explore extends StatefulWidget {
  const Explore({Key? key}) : super(key: key);

  @override
  State<Explore> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<Explore> {
  late Future<List<Map<String, dynamic>>> _activitiesFuture;
  List<Map<String, dynamic>> activities = [];

  @override
  void initState() {
    super.initState();
    _loadActivities();
  }

  void _loadActivities() {
    _activitiesFuture = ApiProvider().fetchExploreFeed();
    _activitiesFuture.then((data) {
      setState(() {
        activities = data;
      });
    });
  }

  void _toggleLike(int index) async {
    if (_likeLock) return; // Eğer lock aktifse çık
    _likeLock = true; // Lock'u aç

    final activity = activities[index];
    final activityId = activity['id'];
    final liked = activity['liked_by_user'] ?? false;

    debugPrint(
        "🔄 Toggle like pressed for activity_id: $activityId, currently liked: $liked");

    // Optimistic UI update
    setState(() {
      activities[index]['liked_by_user'] = !liked;
      activities[index]['likes'] = (activity['likes'] ?? 0) + (liked ? -1 : 1);
    });

    try {
      await ApiProvider().toggleLike(activityId);
    } catch (e) {
      // Hata durumunda UI geri al
      setState(() {
        activities[index]['liked_by_user'] = liked;
        activities[index]['likes'] = activity['likes'];
      });
      debugPrint("🛑 Error toggling like: $e");
    } finally {
      _likeLock = false; // Lock'u kapat
    }
  }

  bool _likeLock = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore Feed'),
        centerTitle: true,
      ),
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

              return Card(
                margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Kullanıcı profil fotoğrafı + nick_name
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
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              activity['nick_name'] ?? "Bilinmeyen",
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 8),

                      // Post Image + Coord overlay
                      if (activity['postImage'] != null &&
                          activity['postImage'].isNotEmpty)
                        Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                activity['postImage'],
                                width: double.infinity,
                                height: 180,
                                fit: BoxFit.cover,
                              ),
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
                                      child: Image.network(
                                        activity['imageUrl'],
                                        width: 40,
                                        height: 40,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      activity['name'] ?? "Bilinmeyen",
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        shadows: [
                                          Shadow(
                                            blurRadius: 4,
                                            color: Colors.black45,
                                            offset: Offset(1, 1),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),

                      const SizedBox(height: 8),

                      // Caption
                      if (activity['postCaption'] != null &&
                          activity['postCaption'].isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4.0),
                          child: Text(activity['postCaption']),
                        ),

                      // Like tuşu ve sayısı
                      Row(
                        children: [
                          IconButton(
                            icon: Icon(
                              liked ? Icons.favorite : Icons.favorite_border,
                              color: liked ? Colors.pink : Colors.grey,
                            ),
                            onPressed: () => _toggleLike(index),
                          ),
                          Text('$likesCount'),
                        ],
                      ),

                      // Tarih
                      Padding(
                        padding: const EdgeInsets.only(top: 4.0),
                        child: Text(
                          activity['created_at'] ?? "",
                          style:
                              const TextStyle(fontSize: 12, color: Colors.grey),
                        ),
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
