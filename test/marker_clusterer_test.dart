// 📁 test/marker_clusterer_test.dart
//
// Çalıştırma:  flutter test test/marker_clusterer_test.dart

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:routeappyeni/map+directions/map/marker_clusterer.dart';

/// İstanbul civarında rastgele ama tekrarlanabilir noktalar.
List<Map<String, dynamic>> fakePoints(int n, {int seed = 7}) {
  final rnd = math.Random(seed);
  return List.generate(n, (i) {
    return <String, dynamic>{
      'id': i + 1,
      'latitude': 40.95 + rnd.nextDouble() * 0.15,
      'longitude': 28.80 + rnd.nextDouble() * 0.40,
      'coord_rating': 3.0 + rnd.nextDouble() * 2.0,
      'ratings_total': rnd.nextInt(3000),
      'must_see': rnd.nextInt(100) < 3,
      'type_id': 1 + rnd.nextInt(10),
    };
  });
}

// Tüm noktaları kapsayan görünür alan
const GeoBounds allView =
    GeoBounds(south: 40.90, north: 41.15, west: 28.70, east: 29.30);

double worldX(double lng) => (lng + 180.0) / 360.0;
double worldY(double lat) {
  final s = math.sin(lat * math.pi / 180.0);
  return 0.5 - math.log((1.0 + s) / (1.0 - s)) / (4.0 * math.pi);
}

void main() {
  group('Kümeleme', () {
    test('her zoom seviyesinde küme sayılarının toplamı nokta sayısına eşit', () {
      final pts = fakePoints(3000);
      final c = MarkerClusterer(pts);
      expect(c.length, 3000);
      for (final zoom in [5.0, 8.0, 10.5, 13.0, 15.9]) {
        final res = c.query(allView, zoom, padding: 0);
        final total = res.items.fold<int>(0, (sum, it) => sum + it.count);
        expect(total, 3000, reason: 'zoom=$zoom');
        expect(res.clustered, isTrue);
      }
    });

    test('zoom arttıkça öğe sayısı azalmaz', () {
      final c = MarkerClusterer(fakePoints(3000));
      var prev = 0;
      for (final zoom in [6.0, 9.0, 12.0, 14.0, 15.0]) {
        final n = c.query(allView, zoom, padding: 0).items.length;
        expect(n, greaterThanOrEqualTo(prev), reason: 'zoom=$zoom');
        prev = n;
      }
    });

    test('küme sınırları üyelerini kapsar ve merkez bu sınırların içindedir', () {
      final c = MarkerClusterer(fakePoints(1500));
      final res = c.query(allView, 12.0, padding: 0);
      for (final it in res.items.where((i) => i.isCluster)) {
        expect(it.minLat <= it.maxLat && it.minLng <= it.maxLng, isTrue);
        expect(it.lat, inInclusiveRange(it.minLat - 1e-9, it.maxLat + 1e-9));
        expect(it.lng, inInclusiveRange(it.minLng - 1e-9, it.maxLng + 1e-9));
      }
    });

    test('tek noktalı hücre küme olmaz ve kendi konumunu döner', () {
      final pts = [
        {'id': 1, 'latitude': 41.0, 'longitude': 29.0, 'must_see': false},
      ];
      final c = MarkerClusterer(pts);
      final res = c.query(allView, 10.0, padding: 0);
      expect(res.items, hasLength(1));
      expect(res.items.first.isCluster, isFalse);
      expect(res.items.first.lat, 41.0);
      expect(c.locationAt(res.items.first.index)['id'], 1);
    });
  });

  group('Tek nokta modu (zoom >= 16)', () {
    test('üst sınıra uyar, tekil döner ve pinler arası mesafe korunur', () {
      final c = MarkerClusterer(fakePoints(8000));
      const zoom = 17.0;
      final res = c.query(allView, zoom, padding: 0, maxIndividuals: 300);
      expect(res.clustered, isFalse);
      expect(res.items.length, lessThanOrEqualTo(300));
      expect(res.items.every((i) => !i.isCluster), isTrue);

      final worldPx = 256.0 * math.pow(2.0, zoom);
      final xs = res.items.map((i) => worldX(i.lng) * worldPx).toList();
      final ys = res.items.map((i) => worldY(i.lat) * worldPx).toList();
      var minDist = double.infinity;
      for (var a = 0; a < xs.length; a++) {
        for (var b = a + 1; b < xs.length; b++) {
          final dx = xs[a] - xs[b];
          final dy = ys[a] - ys[b];
          minDist = math.min(minDist, math.sqrt(dx * dx + dy * dy));
        }
      }
      expect(minDist, greaterThanOrEqualTo(MarkerClusterer.individualSpacingPx - 1e-6));
    });

    test('sadece görünür alanın içindeki noktalar döner', () {
      final c = MarkerClusterer(fakePoints(5000));
      const view = GeoBounds(south: 41.00, north: 41.02, west: 29.00, east: 29.03);
      final res = c.query(view, 17.0, padding: 0);
      expect(res.items, isNotEmpty);
      for (final it in res.items) {
        expect(it.lat, inInclusiveRange(41.00 - 1e-3, 41.02 + 1e-3));
        expect(it.lng, inInclusiveRange(29.00 - 1e-3, 29.03 + 1e-3));
      }
    });

    test('puanı yüksek olan, yakınındaki düşük puanlıya göre öncelikli', () {
      final pts = [
        {'id': 1, 'latitude': 41.0, 'longitude': 29.0, 'coord_rating': 2.0, 'ratings_total': 0},
        {'id': 2, 'latitude': 41.0, 'longitude': 29.000001, 'coord_rating': 5.0, 'ratings_total': 5000},
      ];
      final c = MarkerClusterer(pts);
      final res = c.query(allView, 18.0, padding: 0);
      expect(res.items, hasLength(1));
      expect(c.locationAt(res.items.first.index)['id'], 2);
    });
  });

  group('Filtreler ve veri temizliği', () {
    test('mustSeeOnly yalnızca must_see noktaları tutar', () {
      final pts = fakePoints(2000);
      final expected = pts.where((p) => p['must_see'] == true).length;
      final c = MarkerClusterer(pts, mustSeeOnly: true);
      expect(c.length, expected);
      expect(c.points.every((p) => p['must_see'] == true), isTrue);
    });

    test('excludeIds listesindeki id\'ler dışarıda kalır', () {
      final pts = fakePoints(100);
      final c = MarkerClusterer(pts, excludeIds: {1, 2, 3});
      expect(c.length, 97);
      expect(c.points.any((p) => p['id'] == 2), isFalse);
    });

    test('geçersiz koordinatlar atlanır, sayı metni kabul edilir', () {
      final pts = <Map<String, dynamic>>[
        {'id': 1, 'latitude': null, 'longitude': 29.0},
        {'id': 2, 'latitude': 'abc', 'longitude': 29.0},
        {'id': 3, 'latitude': double.nan, 'longitude': 29.0},
        {'id': 4, 'latitude': 123.0, 'longitude': 29.0}, // enlem aralık dışı
        {'id': 5, 'latitude': '41.0', 'longitude': '29.0'},
        {'id': 6, 'latitude': 41, 'longitude': 29}, // int
      ];
      final c = MarkerClusterer(pts);
      expect(c.length, 2);
      expect(c.points.map((p) => p['id']), [5, 6]);
    });

    test('boş liste hata vermez', () {
      final c = MarkerClusterer(const []);
      expect(c.query(allView, 12.0).items, isEmpty);
      expect(c.query(allView, 17.0).items, isEmpty);
    });

    test('girdi listesi değiştirilmez', () {
      final pts = fakePoints(200);
      final before = pts.map((p) => Map<String, dynamic>.from(p)).toList();
      final c = MarkerClusterer(pts);
      c.query(allView, 12.0);
      c.query(allView, 17.0);
      expect(pts, before);
    });
  });

  group('Yeniden hesaplama kararı (covers)', () {
    final c = MarkerClusterer(fakePoints(2000));
    const view = GeoBounds(south: 41.00, north: 41.04, west: 29.00, east: 29.06);

    test('aynı seviyede, payın içinde kalan kaydırma yeniden hesap gerektirmez', () {
      final res = c.query(view, 14.2);
      expect(res.covers(view, 14.2), isTrue);
      // Kümeler yarım zoom adımında yeniden hesaplanır (14.0–14.5 aynı adım)
      expect(res.covers(view, 14.45), isTrue);
      const nudged = GeoBounds(south: 41.005, north: 41.045, west: 29.01, east: 29.07);
      expect(res.covers(nudged, 14.2), isTrue);
    });

    test('seviye değişince ya da bölgeden çıkınca yeniden hesap gerekir', () {
      final res = c.query(view, 14.2);
      expect(res.covers(view, 15.1), isFalse);
      expect(res.covers(view, 14.6), isFalse);
      expect(res.covers(view, 13.9), isFalse);
      const far = GeoBounds(south: 41.10, north: 41.14, west: 29.20, east: 29.26);
      expect(res.covers(far, 14.2), isFalse);
    });

    test('tek nokta modunda yarım zoom adımı değişince yeniden hesap gerekir', () {
      final res = c.query(view, 16.1);
      expect(res.covers(view, 16.4), isTrue);
      expect(res.covers(view, 16.6), isFalse);
    });
  });

  group('Fotoğraf kuralı', () {
    test('Vikipedi görseli ya da görülmesi gereken yer fotoğraflı sayılır', () {
      const wiki = 'http://commons.wikimedia.org/wiki/Special:FilePath/A.jpg';
      const own = 'https://proje.supabase.co/storage/v1/object/public/x/loc_1.avif';
      expect(MarkerClusterer.photoEligible({'imageUrl': wiki}), isTrue);
      expect(
          MarkerClusterer.photoEligible({'imageUrl': own, 'must_see': true}),
          isTrue);
      // İşletme fotoğrafı (kendi depomuz) haritada indirilmez
      expect(MarkerClusterer.photoEligible({'imageUrl': own}), isFalse);
      expect(MarkerClusterer.photoEligible({'imageUrl': ''}), isFalse);
      expect(MarkerClusterer.photoEligible({'must_see': true}), isFalse);
    });

    test('küme fotoğraflı yerin üzerinde durur ve fotoğraf sayısını bilir', () {
      const wiki = 'http://commons.wikimedia.org/wiki/Special:FilePath/A.jpg';
      final pts = <Map<String, dynamic>>[
        {'id': 1, 'latitude': 41.0, 'longitude': 29.0, 'coord_rating': 5.0},
        {'id': 2, 'latitude': 41.0001, 'longitude': 29.0001, 'imageUrl': wiki},
        {'id': 3, 'latitude': 41.0002, 'longitude': 29.0, 'imageUrl': wiki},
      ];
      final c = MarkerClusterer(pts);
      final res = c.query(allView, 10.0, padding: 0);
      expect(res.items, hasLength(1));
      final it = res.items.first;
      expect(it.count, 3);
      expect(it.photoCount, 2);
      expect(c.locationAt(it.photoIndex)['id'], 2);
      expect(it.lat, 41.0001);
    });

    test('dokunulan fotoğraf, yakınlaşınca da kümesinin fotoğrafı kalır', () {
      const wiki = 'http://commons.wikimedia.org/wiki/Special:FilePath/A.jpg';
      final pts = <Map<String, dynamic>>[
        for (int i = 0; i < 6; i++)
          {
            'id': i + 1,
            'latitude': 41.0 + i * 0.0004,
            'longitude': 29.0,
            'imageUrl': wiki,
            'must_see': true,
          },
      ];
      final c = MarkerClusterer(pts);
      c.pinPhotoById(5);
      for (final zoom in [10.0, 12.5, 14.0, 15.5]) {
        final res = c.query(allView, zoom, padding: 0);
        final holder = res.items.firstWhere((it) => it.photoIndex == 4,
            orElse: () => res.items.first);
        expect(c.locationAt(holder.photoIndex)['id'], 5, reason: 'zoom=$zoom');
      }
    });
  });

  group('GeoBounds.fromCenter', () {
    test('merkezi içerir ve genişlik zoom ile orantılı küçülür', () {
      final b15 = GeoBounds.fromCenter(
          lat: 41.0, lng: 29.0, zoom: 15, widthPx: 400, heightPx: 800);
      final b16 = GeoBounds.fromCenter(
          lat: 41.0, lng: 29.0, zoom: 16, widthPx: 400, heightPx: 800);
      expect(b15.south, lessThan(41.0));
      expect(b15.north, greaterThan(41.0));
      expect(b15.west, lessThan(29.0));
      expect(b15.east, greaterThan(29.0));
      // 400 px, zoom 15'te 400 / (256 * 2^15) * 360 derece boylam
      expect(b15.east - b15.west, closeTo(400 / (256 * math.pow(2, 15)) * 360, 1e-9));
      expect((b15.east - b15.west) / (b16.east - b16.west), closeTo(2.0, 1e-9));
    });
  });
}
