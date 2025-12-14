import 'package:flutter/material.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';
import 'funciton/comment_model.dart';
import 'funciton/activity_card_module.dart';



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
    } finally {
      _likeLock = false;
    }
  }

  // --- YENİ EKLENEN NAVİGASYON FONKSİYONU ---
  void _navigateToUserProfile(String userId) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VisitProfileScreen(userId: userId),
      ),
    );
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
              return ActivityCard(
                activity: activity,
                onLikePressed: () => _toggleLike(index),

                // --- BURASI GÜNCELLENDİ ---
                // ActivityCard'a tıklama fonksiyonunu gönderiyoruz.
                // Backend'den gelen veride 'user_id' olması gerekiyor.
                onUserTap: () {
                  // Güvenlik için null check ve string dönüşümü
                  final userId = activity['user_id']?.toString();
                  if (userId != null) {
                    _navigateToUserProfile(userId);
                  } else {
                    debugPrint("Hata: User ID null geldi.");
                  }
                },
              );
            },
          );
        },
      ),
    );
  }
}
