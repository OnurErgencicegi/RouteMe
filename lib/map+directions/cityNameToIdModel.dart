import 'package:google_maps_flutter/google_maps_flutter.dart';

// 🔥 ŞEHİR İSİM -> ID EŞLEŞTİRMESİ (Tablo 2'den)
// Keys: Küçük harf (lowercase) tutuyoruz ki arama kolay olsun.
Map<String, int> cityNameToId = {
  'istanbul': 1,
  'plovdiv': 2,
  'sofia': 3,
  'smolyan': 4,
  'rome': 5,
  'venice': 6,
  'milan': 7,
  'paris': 8,
  'bruxelles':
      9, // Görselde 'Brussels' yazıyor ama kodunda 'bruxelles' vardı, ikisini de ekleyebilirsin
  'brussels': 9,
  'amsterdam': 10,
  'hamburg': 11,
  'berlin': 12,
  'izmir': 13,
};

// 🔥 ÜLKE İSİM -> ID EŞLEŞTİRMESİ (Tablo 1'den)
// ActivitiesTab sayfasında ID'den Ülke ismini bulmak için bunu kullanacağız.
Map<String, int> countryNameToId = {
  'turkey': 1,
  'bulgaria': 2,
  'italy': 3,
  'france': 4,
  'holland': 5,
  'germany': 6,
  'belgium': 7,
};

// 🔥 KOORDİNATLAR (Harita başlangıç noktaları için)
final Map<String, LatLng> cityNameToCoords = {
  // Türkiye
  'istanbul': const LatLng(41.0082, 28.9784),
  'izmir': const LatLng(38.4192, 27.1287),

  // Bulgaristan
  'plovdiv': const LatLng(42.1354, 24.7453),
  'sofia': const LatLng(42.6977, 23.3219),
  'smolyan': const LatLng(41.5774, 24.7120),

  // İtalya
  'rome': const LatLng(41.9028, 12.4964),
  'venice': const LatLng(45.4408, 12.3155),
  'milan': const LatLng(45.4642, 9.1900),

  // Fransa
  'paris': const LatLng(48.8566, 2.3522),

  // Belçika
  'bruxelles': const LatLng(50.8503, 4.3517),
  'brussels': const LatLng(50.8503, 4.3517),

  // Hollanda
  'amsterdam': const LatLng(52.3676, 4.9041),

  // Almanya
  'hamburg': const LatLng(53.5511, 9.9937),
  'berlin': const LatLng(52.5200, 13.4050),
};
