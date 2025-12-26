class ActivityModel {
  final int activityId;
  final String createdAt;

  final String name;
  final String imageUrl;
  final int typeId;

  final double? latitude;
  final double? longitude;
  final int? cityId;
  final int? countryId;

  const ActivityModel({
    required this.activityId,
    required this.createdAt,
    required this.name,
    required this.imageUrl,
    required this.typeId,
    required this.latitude,
    required this.longitude,
    required this.cityId,
    required this.countryId,
  });

  /// Backend (routeflaskapi) is the source of truth. Key aliases are handled
  /// here so UI code can stay simple.
  factory ActivityModel.fromJson(Map<String, dynamic> json) {
    return ActivityModel(
      activityId: _parseInt(json['activity_id'] ?? json['id']),
      // Backend already formats created_at as string; no created_at_formatted key.
      createdAt: json['created_at'] ?? '',
      name: json['name'] ?? '',
      imageUrl: json['imageUrl'] ?? '',
      // type_id may be null; default to 1 as safe fallback.
      typeId: _parseInt(json['type_id']) == 0 ? 1 : _parseInt(json['type_id']),
      // get_user_profile returns bare latitude/longitude fields.
      latitude: _parseDouble(json['latitude']),
      longitude: _parseDouble(json['longitude']),
      cityId: _parseInt(json['city_id']),
      countryId: _parseInt(json['country_id']),
    );
  }

  static int _parseInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    return int.tryParse(v.toString()) ?? 0;
  }

  static double? _parseDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }
}
