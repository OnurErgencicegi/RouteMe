import 'package:flutter/foundation.dart';
import '../activities/activites_model.dart';
import '../moments/moments_model.dart';
import '../routes/routes_model.dart';

/// 🔥 ISOLATE-BASED PARSING - Offloads heavy JSON parsing to background thread
/// This prevents ANR by keeping the main thread free for UI rendering

/// Parse profile data in isolate (top-level function for compute)
Future<ProfileParseResult> parseProfileDataInIsolate(
  Map<String, dynamic> profileData,
) async {
  return compute(_parseProfileData, profileData);
}

/// Actual parsing function that runs in isolate (must be top-level)
ProfileParseResult _parseProfileData(Map<String, dynamic> profileData) {
  try {
    final routesJson = profileData['routes'] as List? ?? [];
    final activitiesJson = profileData['recent_activities'] as List? ?? [];
    final momentsJson = activitiesJson; // Same source

    // Parse routes
    final routes = routesJson
        .map((e) => RouteModel.fromJson(e as Map<String, dynamic>))
        .toList();

    // Parse activities
    final activities = activitiesJson
        .map((e) => ActivityModel.fromJson(e as Map<String, dynamic>))
        .toList();

    // Parse moments (can be heavy if many comments)
    final moments = momentsJson
        .map((e) => MomentModel.fromJson(e as Map<String, dynamic>))
        .toList();

    // Extract visited country IDs
    final visitedCountryIds = (profileData['visited_country_ids'] as List? ?? [])
        .map((e) => e.toString())
        .toList();

    return ProfileParseResult(
      userName: profileData['user_name'] ?? '',
      profileImageUrl: profileData['profile_image_url'],
      wallpaperImageUrl: profileData['wallpaper_image_url'],
      routes: routes,
      activities: activities,
      moments: moments,
      visitedCountryIds: visitedCountryIds,
    );
  } catch (e) {
    debugPrint('❌ Profile parsing error in isolate: $e');
    rethrow;
  }
}

/// Result class for parsed profile data
class ProfileParseResult {
  final String userName;
  final String? profileImageUrl;
  final String? wallpaperImageUrl;
  final List<RouteModel> routes;
  final List<ActivityModel> activities;
  final List<MomentModel> moments;
  final List<String> visitedCountryIds;

  ProfileParseResult({
    required this.userName,
    required this.profileImageUrl,
    required this.wallpaperImageUrl,
    required this.routes,
    required this.activities,
    required this.moments,
    required this.visitedCountryIds,
  });
}

