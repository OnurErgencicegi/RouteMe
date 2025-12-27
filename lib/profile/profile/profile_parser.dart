import 'package:flutter/foundation.dart';
import '../routes/routes_model.dart';
// Sadece Geliştirdiğimiz Global Modeli Import Et
import 'package:routeappyeni/social/funciton/activity_model.dart';

Future<ProfileParseResult> parseProfileDataInIsolate(
  Map<String, dynamic> profileData,
) async {
  return compute(_parseProfileData, profileData);
}

ProfileParseResult _parseProfileData(Map<String, dynamic> profileData) {
  try {
    final routesJson = profileData['routes'] as List? ?? [];

    // İşte veri buradan geliyor:
    final activitiesJson = profileData['recent_activities'] as List? ?? [];

    // Profilin genel bilgileri (Activity içinde yoksa bunları basacağız)
    final String fallbackPfp = profileData['profile_image_url'] ?? '';
    final String fallbackUserName = profileData['user_name'] ?? 'Kullanıcı';

    // Routes işlemleri (Aynı kalıyor)
    final routes = routesJson
        .map((e) => RouteModel.fromJson(e as Map<String, dynamic>))
        .toList();

    // 🔥 TEK SEFERDE PARSE ETME İŞLEMİ
    // Hem grid hem feed için bu listeyi kullanacağız.
    final allActivities = activitiesJson.map((json) {
      return ActivityModel.fromJson(
        json as Map<String, dynamic>,
        fallbackName: fallbackUserName, // JSON'da nick yoksa bunu kullan
        fallbackPfp: fallbackPfp, // JSON'da pfp yoksa bunu kullan
      );
    }).toList();

    final visitedCountryIds =
        (profileData['visited_country_ids'] as List? ?? [])
            .map((e) => e.toString())
            .toList();

    return ProfileParseResult(
      userName: profileData['user_name'] ?? '',
      profileImageUrl: profileData['profile_image_url'],
      wallpaperImageUrl: profileData['wallpaper_image_url'],
      routes: routes,

      // Artık 'activities' ve 'moments' diye ayırmıyoruz. Tek liste.
      userActivities: allActivities,

      visitedCountryIds: visitedCountryIds,
    );
  } catch (e) {
    debugPrint('❌ Profile parsing error in isolate: $e');
    rethrow;
  }
}

// Result sınıfını da sadeleştirdik
class ProfileParseResult {
  final String userName;
  final String? profileImageUrl;
  final String? wallpaperImageUrl;
  final List<RouteModel> routes;

  final List<ActivityModel> userActivities; // Tek kaynak

  final List<String> visitedCountryIds;

  ProfileParseResult({
    required this.userName,
    required this.profileImageUrl,
    required this.wallpaperImageUrl,
    required this.routes,
    required this.userActivities,
    required this.visitedCountryIds,
  });
}
