import 'package:flutter/material.dart';

// Üst başlıklar (category types)
class CategoryType {
  final int id;
  final String name;

  CategoryType({
    required this.id,
    required this.name,
  });
}

// Alt kategoriler (category)
class Category {
  final int id;
  final String name;
  final IconData icon;
  final int categoryTypeId; // ilişki için
  bool isSelected;

  Category({
    required this.id,
    required this.name,
    required this.icon,
    required this.categoryTypeId,
    this.isSelected = false,
  });
}

// Üst başlıklar listesi
final List<CategoryType> categoryTypes = [
  CategoryType(id: 1, name: 'Tarihi ve Kültürel Mekanlar'),
  CategoryType(id: 2, name: 'Doğal Alanlar ve Kültürel'),
  CategoryType(id: 3, name: 'Kültürel Alışveriş Noktaları'),
  CategoryType(id: 4, name: 'Kültürel ve Sanatsal Yerler'),
  CategoryType(id: 5, name: 'Eğlence ve Aktivite Mekânları'),
  CategoryType(id: 6, name: 'Kültürel ve Bölgesel Yemek Mekanları'),
];

// Kategoriler listesi (id, name, icon, categoryTypeId)
final List<Category> categories = [
  Category(id: 1, name: 'Museum', icon: Icons.museum, categoryTypeId: 1),
  Category(
      id: 2,
      name: 'Historical Place',
      icon: Icons.account_balance,
      categoryTypeId: 1),
  Category(id: 3, name: 'Landmark', icon: Icons.place, categoryTypeId: 1),
  Category(
      id: 4, name: 'Library', icon: Icons.local_library, categoryTypeId: 1),
  Category(
      id: 5,
      name: 'Tourist Attraction',
      icon: Icons.card_travel,
      categoryTypeId: 1),
  Category(
      id: 6, name: 'Historic Site', icon: Icons.history_edu, categoryTypeId: 1),
  Category(
      id: 7,
      name: 'Archaeological Site',
      icon: Icons.architecture,
      categoryTypeId: 1),
  Category(
      id: 8,
      name: 'Place of Worship',
      icon: Icons.account_balance_outlined,
      categoryTypeId: 1),
  Category(id: 9, name: 'Square', icon: Icons.crop_square, categoryTypeId: 1),
  Category(id: 10, name: 'Park', icon: Icons.park, categoryTypeId: 2),
  Category(
      id: 11,
      name: 'Botanical Garden',
      icon: Icons.local_florist,
      categoryTypeId: 2),
  Category(id: 12, name: 'Marketplace', icon: Icons.store, categoryTypeId: 3),
  Category(id: 13, name: 'Bazaar', icon: Icons.storefront, categoryTypeId: 3),
  Category(id: 14, name: 'Coast', icon: Icons.beach_access, categoryTypeId: 2),
  Category(
      id: 15,
      name: 'Family Entertainment Activities',
      icon: Icons.family_restroom,
      categoryTypeId: 5),
  Category(id: 16, name: 'Amusement Park', icon: Icons.toys, categoryTypeId: 5),
  Category(id: 17, name: 'Art Gallery', icon: Icons.brush, categoryTypeId: 4),
  Category(id: 18, name: 'Aquarium', icon: Icons.pool, categoryTypeId: 5),
  Category(id: 19, name: 'Zoo', icon: Icons.pets, categoryTypeId: 5),
  Category(id: 20, name: 'Theater', icon: Icons.theaters, categoryTypeId: 4),
  Category(
      id: 21,
      name: 'Art, Design & Alternative Culture',
      icon: Icons.color_lens,
      categoryTypeId: 4),
  Category(
      id: 22, name: 'Night Life', icon: Icons.nightlife, categoryTypeId: 5),
  Category(id: 23, name: 'Forest', icon: Icons.forest, categoryTypeId: 2),
  Category(
      id: 24,
      name: 'Waterfall',
      icon: Icons.waterfall_chart,
      categoryTypeId: 2),
  Category(id: 25, name: 'Cave', icon: Icons.cottage, categoryTypeId: 2),
  Category(
      id: 26,
      name: 'Nature Reserve',
      icon: Icons.nature_people,
      categoryTypeId: 2),
  Category(id: 27, name: 'Monument', icon: Icons.gavel, categoryTypeId: 1),
  Category(id: 28, name: 'Memorial', icon: Icons.memory, categoryTypeId: 1),
  Category(id: 29, name: 'Shopping Mall', icon: Icons.store, categoryTypeId: 3),
  Category(
      id: 30,
      name: 'Flea Market',
      icon: Icons.shopping_basket,
      categoryTypeId: 3),
  Category(
      id: 31,
      name: 'Artisan Market',
      icon: Icons.store_mall_directory,
      categoryTypeId: 3),
  Category(
      id: 32,
      name: 'Souvenir Shop',
      icon: Icons.card_giftcard,
      categoryTypeId: 3),
  Category(
      id: 33,
      name: 'Cultural Center Shop',
      icon: Icons.local_activity,
      categoryTypeId: 3),
  Category(
      id: 34,
      name: 'Handicraft Shops',
      icon: Icons.handyman,
      categoryTypeId: 3),
  Category(id: 35, name: 'Cinema', icon: Icons.movie, categoryTypeId: 4),
  Category(
      id: 36, name: 'Opera House', icon: Icons.music_note, categoryTypeId: 4),
  Category(
      id: 37, name: 'Live Music', icon: Icons.queue_music, categoryTypeId: 4),
  Category(
      id: 38, name: 'Go-Kart', icon: Icons.directions_car, categoryTypeId: 4),
  Category(
      id: 39, name: 'View Point', icon: Icons.landscape, categoryTypeId: 2),
  Category(id: 40, name: 'Dock', icon: Icons.dock, categoryTypeId: 2),
  Category(id: 41, name: 'Fast Food', icon: Icons.fastfood, categoryTypeId: 6),
  Category(
      id: 42,
      name: 'Street Food',
      icon: Icons.restaurant_menu,
      categoryTypeId: 6),
  Category(
      id: 43, name: 'Casual Dining', icon: Icons.restaurant, categoryTypeId: 6),
  Category(id: 44, name: 'Fine Dining', icon: Icons.dining, categoryTypeId: 6),
  Category(
      id: 45,
      name: 'Buffet / Açık Büfe',
      icon: Icons.set_meal,
      categoryTypeId: 6),
  Category(
      id: 46,
      name: 'Cafe / Coffee Shop',
      icon: Icons.local_cafe,
      categoryTypeId: 6),
  Category(
      id: 47,
      name: 'Food Truck',
      icon: Icons.local_shipping,
      categoryTypeId: 6),
  Category(
      id: 48,
      name: 'Brunch Spots',
      icon: Icons.breakfast_dining,
      categoryTypeId: 6),
  Category(id: 49, name: 'Turkish', icon: Icons.flag, categoryTypeId: 6),
  Category(id: 50, name: 'Italian', icon: Icons.local_pizza, categoryTypeId: 6),
  Category(id: 51, name: 'American', icon: Icons.fastfood, categoryTypeId: 6),
  Category(
      id: 52, name: 'Mexican', icon: Icons.local_dining, categoryTypeId: 6),
  Category(
      id: 53, name: 'Chinese', icon: Icons.ramen_dining, categoryTypeId: 6),
  Category(
      id: 54, name: 'Japanese', icon: Icons.ramen_dining, categoryTypeId: 6),
  Category(id: 55, name: 'Indian', icon: Icons.spa, categoryTypeId: 6),
  Category(id: 56, name: 'Thai', icon: Icons.ramen_dining, categoryTypeId: 6),
  Category(
      id: 57,
      name: 'Middle Eastern',
      icon: Icons.restaurant,
      categoryTypeId: 6),
  Category(
      id: 58, name: 'Mediterranean', icon: Icons.restaurant, categoryTypeId: 6),
  Category(id: 59, name: 'Korean', icon: Icons.ramen_dining, categoryTypeId: 6),
  Category(
      id: 60, name: 'Vietnamese', icon: Icons.ramen_dining, categoryTypeId: 6),
  Category(id: 61, name: 'Vegan', icon: Icons.eco, categoryTypeId: 6),
  Category(
      id: 62, name: 'Vegetarian', icon: Icons.eco_outlined, categoryTypeId: 6),
  Category(id: 63, name: 'Gluten-Free', icon: Icons.no_food, categoryTypeId: 6),
  Category(
      id: 64,
      name: 'Organic / Healthy Food',
      icon: Icons.nature,
      categoryTypeId: 6),
  Category(
      id: 65,
      name: 'Grill / BBQ',
      icon: Icons.outdoor_grill,
      categoryTypeId: 6),
  Category(id: 66, name: 'Seafood', icon: Icons.set_meal, categoryTypeId: 6),
  Category(
      id: 67, name: 'Steakhouse', icon: Icons.local_dining, categoryTypeId: 6),
  Category(
      id: 68, name: 'Bakery & Dessert', icon: Icons.cake, categoryTypeId: 6),
  Category(
      id: 69,
      name: 'Ice Cream & Gelato',
      icon: Icons.icecream,
      categoryTypeId: 6),
  Category(
      id: 70,
      name: 'Pancake & Waffle House',
      icon: Icons.breakfast_dining,
      categoryTypeId: 6),
];
