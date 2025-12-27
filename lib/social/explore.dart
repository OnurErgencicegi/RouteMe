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
  // DEĞİŞİKLİK: Türü List<ActivityModel> oldu
  late Future<List<ActivityModel>> _activitiesFuture;
  List<ActivityModel> activities = [];

  @override
  void initState() {
    super.initState();
    _loadActivities();
  }

  void _loadActivities() {
    // ApiProvider'ın dönüş tipini List<ActivityModel> olarak güncellediğinizi varsayıyorum.
    // Eğer ApiProvider hala Map dönüyorsa, burada dönüşüm yapmalıyız.
    // Ancak en temiz yöntem ApiProvider'ı güncellemektir.
    // Şimdilik ApiProvider'ın List<ActivityModel> döndüğünü varsayarak yazıyorum.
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
    return Scaffold(
      appBar: AppBar(title: const Text('Explore Feed'), centerTitle: true),
      body: FutureBuilder<List<ActivityModel>>(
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

          // RefreshIndicator ile kullanıcı çekip yenileyebilir
          return RefreshIndicator(
            onRefresh: _handleRefresh,
            child: ListView.builder(
              itemCount: activities.length,
              itemBuilder: (context, index) {
                final activity = activities[index];

                return ActivityCard(
                  // Sadece modeli veriyoruz, gerisini kart hallediyor
                  activity: activity,

                  // Kullanıcı profiline dokunma
                  onUserTap: () {
                    // Model kullandığımız için null check daha güvenli ve kolay
                    if (activity.nickName.isNotEmpty &&
                        activity.nickName != 'Unknown') {
                      _navigateToUserProfile(activity.nickName);
                    } else {
                      debugPrint("Hata: Nickname boş.");
                    }
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }
}
