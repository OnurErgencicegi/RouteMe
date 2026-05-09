import 'package:flutter/foundation.dart';
import '../routes/routes_model.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';

Future<ProfileParseResult> parseProfileDataInIsolate(
  Map<String, dynamic> profileData,
) async {
  return compute(_parseProfileData, profileData);
}

ProfileParseResult _parseProfileData(Map<String, dynamic> profileData) {
  try {
    final routesJson = profileData['routes'] as List? ?? [];
    final activitiesJson = profileData['recent_activities'] as List? ?? [];
    final momentsJson = profileData['moments'] as List? ?? [];

    final String fallbackPfp = profileData['profile_image_url'] ?? '';
    final String fallbackUserName = profileData['user_name'] ?? 'Kullanıcı';

    final routes = routesJson
        .map((e) => RouteModel.fromJson(e as Map<String, dynamic>))
        .toList();

    final allActivities = activitiesJson.map((json) {
      return ActivityModel.fromJson(
        json as Map<String, dynamic>,
        fallbackName: fallbackUserName,
        fallbackPfp: fallbackPfp,
      );
    }).toList();

    final userMoments = momentsJson.map((json) {
      return ActivityModel.fromJson(
        json as Map<String, dynamic>,
        fallbackName: fallbackUserName,
        fallbackPfp: fallbackPfp,
      );
    }).toList();

// moments'ı activities'e merge et
    final existingIds = allActivities.map((a) => a.id).toSet();
    for (final m in userMoments) {
      if (!existingIds.contains(m.id)) allActivities.add(m);
    }

    final visitedCountryIds =
        (profileData['visited_country_ids'] as List? ?? [])
            .map((e) => e.toString())
            .toList();

    return ProfileParseResult(
      userName: profileData['user_name'] ?? '',
      profileImageUrl: profileData['profile_image_url'],
      wallpaperImageUrl: profileData['wallpaper_image_url'],
      biography: profileData['biography'] as String? ?? '',
      isPrivate: profileData['is_private'] as bool? ?? false,
      followerCount: profileData['follower_count'] as int? ?? 0,
      followingCount: profileData['following_count'] as int? ?? 0,
      routes: routes,
      userActivities: allActivities,
      userMoments: userMoments,
      visitedCountryIds: visitedCountryIds,
      checkinVisibility:
          profileData['checkin_visibility'] as String? ?? 'only_me',
      wishlistVisibility:
          profileData['wishlist_visibility'] as String? ?? 'only_me',
    );
  } catch (e) {
    debugPrint('❌ Profile parsing error in isolate: $e');
    rethrow;
  }
}

class ProfileParseResult {
  final String userName;
  final String? profileImageUrl;
  final String? wallpaperImageUrl;
  final String biography;
  final bool isPrivate;
  final int followerCount;
  final int followingCount;
  final List<RouteModel> routes;
  final List<ActivityModel> userActivities;
  final List<ActivityModel> userMoments;
  final List<String> visitedCountryIds;
  final String checkinVisibility;
  final String wishlistVisibility;

  ProfileParseResult({
    required this.userName,
    required this.profileImageUrl,
    required this.wallpaperImageUrl,
    required this.biography,
    required this.isPrivate,
    required this.followerCount,
    required this.followingCount,
    required this.routes,
    required this.userActivities,
    required this.userMoments,
    required this.visitedCountryIds,
    required this.checkinVisibility,
    required this.wishlistVisibility,
  });
}
