// lib/profile/wishlist/wishlist_item_model.dart

class WishlistItemModel {
  final int wishlistId;
  final int coordId;
  final String name;
  final String imageUrl;
  final double? latitude;
  final double? longitude;
  final int? cityId;
  final int? typeId;
  final String addedAt;

  const WishlistItemModel({
    required this.wishlistId,
    required this.coordId,
    required this.name,
    required this.imageUrl,
    this.latitude,
    this.longitude,
    this.cityId,
    this.typeId,
    required this.addedAt,
  });

  factory WishlistItemModel.fromJson(Map<String, dynamic> json) {
    return WishlistItemModel(
      wishlistId: (json['wishlist_id'] as num?)?.toInt() ?? 0,
      coordId: (json['coord_id'] as num).toInt(),
      name: json['name'] as String? ?? '',
      imageUrl: json['imageUrl'] as String? ?? '',
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      cityId: (json['city_id'] as num?)?.toInt(),
      typeId: (json['type_id'] as num?)?.toInt(),
      addedAt: json['added_at'] as String? ?? '',
    );
  }

  bool get hasCoords => latitude != null && longitude != null;
}
