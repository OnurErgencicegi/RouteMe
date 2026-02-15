import 'package:flutter/material.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';
// YENİ: Model ve Smart Card importları
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/activity_card_module.dart';

class Explore extends StatefulWidget {
  const Explore({Key? key}) : super(key: key);

  @override
  State<Explore> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<Explore> {
  late Future<List<ActivityModel>> _activitiesFuture;
  List<ActivityModel> activities = [];

  @override
  void initState() {
    super.initState();
    _loadActivities();
  }

  void _loadActivities() {
    _activitiesFuture = ApiProvider().fetchExploreFeed();

    _activitiesFuture.then((data) {
      if (mounted) {
        setState(() {
          activities = data;
        });
      }
    });
  }

  void _navigateToUserProfile(String nickName) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VisitProfileScreen(nickName: nickName),
      ),
    );
  }

  Future<void> _handleRefresh() async {
    _loadActivities();
    await _activitiesFuture;
  }

  @override
  Widget build(BuildContext context) {
    // ✅ AppBar kaldırıldı - header main.dart'ta yönetiliyor
    return Container(
      color: Colors.grey.shade50,
      child: FutureBuilder<List<ActivityModel>>(
        future: _activitiesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 60,
                    color: Colors.red.shade300,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Hata: ${snapshot.error}',
                    style: const TextStyle(fontSize: 16),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _handleRefresh,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Tekrar Dene'),
                  ),
                ],
              ),
            );
          }
          if (activities.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.explore_off,
                    size: 80,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Henüz aktivite yok',
                    style: TextStyle(
                      fontSize: 18,
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'İlk aktiviteyi paylaşan siz olun!',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
            );
          }

          // RefreshIndicator ile kullanıcı çekip yenileyebilir
          return RefreshIndicator(
            onRefresh: _handleRefresh,
            color: Colors.blue,
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: activities.length,
              itemBuilder: (context, index) {
                final activity = activities[index];

                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: ActivityCard(
                    activity: activity,
                    // Post sahibine tıklanınca
                    onUserTap: () {
                      if (activity.nickName.isNotEmpty &&
                          activity.nickName != 'Unknown') {
                        _navigateToUserProfile(activity.nickName);
                      } else {
                        debugPrint("Hata: Nickname boş.");
                      }
                    },
                    // ✅ YENİ: Yorumlardaki kullanıcılara tıklanınca
                    onCommentUserTap: (String nickName) {
                      if (nickName.isNotEmpty && nickName != 'Unknown') {
                        _navigateToUserProfile(nickName);
                      } else {
                        debugPrint("Hata: Yorum sahibi nickname boş.");
                      }
                    },
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
