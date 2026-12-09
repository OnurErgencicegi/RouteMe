import 'dart:math';

part 'districts_data.dart';

/// Bir ilçe ve merkezinin konumu.
class District {
  final String name;
  final double lat;
  final double lon;
  const District(this.name, this.lat, this.lon);
}

/// Elle girilmiş ilçe merkezleri (kasaba merkezi). Burada olan il için üretilmiş
/// liste yerine bu kullanılır.
const Map<int, List<District>> _handTuned = {
  7: [
    District('Muratpaşa', 36.885, 30.707),
    District('Konyaaltı', 36.868, 30.635),
    District('Kepez', 36.940, 30.700),
    District('Aksu', 36.946, 30.846),
    District('Döşemealtı', 37.024, 30.601),
    District('Serik', 36.917, 31.100),
    District('Manavgat', 36.787, 31.443),
    District('Alanya', 36.544, 31.999),
    District('Gazipaşa', 36.270, 32.317),
    District('Kemer', 36.598, 30.560),
    District('Kumluca', 36.368, 30.288),
    District('Finike', 36.300, 30.146),
    District('Demre', 36.244, 29.987),
    District('Kaş', 36.202, 29.638),
    District('Elmalı', 36.736, 29.918),
    District('Korkuteli', 37.065, 30.196),
    District('Akseki', 37.049, 31.790),
    District('İbradı', 37.097, 31.598),
    District('Gündoğmuş', 36.813, 31.999),
  ],
};

/// Bir ilin ilçeleri (81 il). Mekân verisinde ilçe bilgisi olmadığı için bir
/// mekân, merkezi en yakın olan ilçeye sayılır; sınıra yakın yerler komşu
/// ilçeye düşebilir.
List<District>? districtsOf(int cityId) =>
    _handTuned[cityId] ?? _generatedDistricts[cityId];

/// [lat],[lon] noktasına merkezi en yakın ilçe; il listede yoksa null.
District? nearestDistrict(int cityId, double lat, double lon) {
  final list = districtsOf(cityId);
  if (list == null) return null;
  District? best;
  var bestD = double.infinity;
  final k = cos(lat * pi / 180);
  for (final d in list) {
    final dy = d.lat - lat, dx = (d.lon - lon) * k;
    final dist = dx * dx + dy * dy;
    if (dist < bestD) {
      bestD = dist;
      best = d;
    }
  }
  return best;
}
