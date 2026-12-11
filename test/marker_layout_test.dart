// 📁 test/marker_layout_test.dart
//
// Çalıştırma:  flutter test test/marker_layout_test.dart

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:routeappyeni/map+directions/map/marker_clusterer.dart';
import 'package:routeappyeni/map+directions/map/marker_layout.dart';

/// Yaklaşık ad kutusu: 11 px kalın yazı, en fazla 104 px, en fazla iki satır.
({double w, double h})? fakeMeasure(String name) {
  final double full = name.length * 6.1;
  if (full <= 104) return (w: full + 4, h: 13 + 4);
  return (w: 104 + 4, h: 26 + 4);
}

class Box {
  final double l, t, r, b;
  final String what;
  const Box(this.l, this.t, this.r, this.b, this.what);
  bool overlaps(Box o) => l < o.r && r > o.l && t < o.b && b > o.t;
}

/// Bir işaretin çizim kutusu (ad hariç).
Box boxOf(PlacedMark m, LayoutSpec spec) {
  double hw;
  double hh;
  switch (m.kind) {
    case MarkKind.tile:
      hw = spec.tileW / 2;
      hh = spec.tileH / 2;
      break;
    case MarkKind.feature:
      hw = hh = LayoutSpec.featureSize / 2;
      break;
    case MarkKind.coin:
      hw = hh = LayoutSpec.coinSize / 2;
      break;
    case MarkKind.dot:
      hw = hh = LayoutSpec.dotSize / 2;
      break;
    case MarkKind.cluster:
      hw = hh = LayoutSpec.clusterSize(m.item.count) / 2;
      break;
    case MarkKind.heart:
      hw = hh = LayoutSpec.heartSize / 2;
      break;
  }
  return Box(m.item.x - hw, m.item.y - hh, m.item.x + hw, m.item.y + hh,
      '${m.kind.name}#${m.item.id}');
}

Box? labelBoxOf(PlacedMark m) {
  final PlacedLabel? l = m.label;
  if (l == null) return null;
  return Box(m.item.x + l.dx, m.item.y + l.dy, m.item.x + l.dx + l.w,
      m.item.y + l.dy + l.h, 'ad#${m.item.id}');
}

List<LayoutItem> randomPlaces(int n, {int seed = 3, double size = 1200}) {
  final rnd = math.Random(seed);
  final list = List.generate(n, (i) {
    final bool must = rnd.nextInt(100) < 8;
    return LayoutItem(
      id: i,
      x: 5000 + rnd.nextDouble() * size,
      y: 9000 + rnd.nextDouble() * size,
      photo: rnd.nextInt(100) < 12,
      mustSee: must,
      name: 'Yer adı ${i * 7919 % 1000}${must ? ' ve uzun bir ek' : ''}',
    );
  });
  // Önem sırası: fotoğraflı, sonra görülmesi gereken
  list.sort((a, b) {
    final int p = (b.photo ? 1 : 0) - (a.photo ? 1 : 0);
    if (p != 0) return p;
    final int m = (b.mustSee ? 1 : 0) - (a.mustSee ? 1 : 0);
    return m != 0 ? m : a.id.compareTo(b.id);
  });
  return list;
}

const LayoutSpec street = LayoutSpec(clustered: false, viewW: 360, viewH: 546);
const LayoutSpec city = LayoutSpec(clustered: true, viewW: 360, viewH: 546);

void main() {
  group('Sokak görünümü (tek yerler)', () {
    final items = randomPlaces(1500);
    final placed = layoutMarks(
        spec: street, fixed: const [], items: items, measure: fakeMeasure);

    test('fotoğraflar birbirine değmez, aralarında boşluk kalır', () {
      final tiles = placed.where((m) => m.kind == MarkKind.tile).toList();
      expect(tiles.length, greaterThan(3));
      for (var a = 0; a < tiles.length; a++) {
        for (var b = a + 1; b < tiles.length; b++) {
          final dx = (tiles[a].item.x - tiles[b].item.x).abs();
          final dy = (tiles[a].item.y - tiles[b].item.y).abs();
          final bool apart = dx >= street.tileW + LayoutSpec.tileGap - 1e-6 ||
              dy >= street.tileH + LayoutSpec.tileGap - 1e-6;
          expect(apart, isTrue, reason: '${tiles[a].item.id}/${tiles[b].item.id}');
        }
      }
    });

    test('hiçbir işaret ya da ad başka bir işaretin ya da adın üstüne binmez',
        () {
      final boxes = <Box>[];
      for (final m in placed) {
        if (m.kind == MarkKind.dot) continue;
        boxes.add(boxOf(m, street));
        final lb = labelBoxOf(m);
        if (lb != null) boxes.add(lb);
      }
      for (var a = 0; a < boxes.length; a++) {
        for (var b = a + 1; b < boxes.length; b++) {
          expect(boxes[a].overlaps(boxes[b]), isFalse,
              reason: '${boxes[a].what} ile ${boxes[b].what}');
        }
      }
      // Noktalar da hiçbir kutunun üstünde değil
      for (final m in placed.where((m) => m.kind == MarkKind.dot)) {
        final d = boxOf(m, street);
        for (final o in boxes) {
          expect(d.overlaps(o), isFalse, reason: '${d.what} ile ${o.what}');
        }
      }
    });

    test('simgeler ve noktalar kendi aralarında aralıklı', () {
      double minDist(Iterable<PlacedMark> ms) {
        final list = ms.toList();
        var best = double.infinity;
        for (var a = 0; a < list.length; a++) {
          for (var b = a + 1; b < list.length; b++) {
            final dx = list[a].item.x - list[b].item.x;
            final dy = list[a].item.y - list[b].item.y;
            best = math.min(best, math.sqrt(dx * dx + dy * dy));
          }
        }
        return best;
      }

      expect(minDist(placed.where((m) => m.kind == MarkKind.coin)),
          greaterThanOrEqualTo(LayoutSpec.coinSpacing - 1e-6));
      expect(minDist(placed.where((m) => m.kind == MarkKind.dot)),
          greaterThanOrEqualTo(LayoutSpec.dotSpacing - 1e-6));
    });

    test('bir ekranlık alanda fotoğraf, simge ve nokta sayısı sınırlı', () {
      int most(MarkKind kind) {
        final list = placed.where((m) => m.kind == kind).toList();
        var best = 0;
        for (final c in list) {
          final n = list
              .where((o) =>
                  (o.item.x - c.item.x).abs() <= 180 &&
                  (o.item.y - c.item.y).abs() <= 273)
              .length;
          best = math.max(best, n);
        }
        return best;
      }

      expect(most(MarkKind.tile), lessThanOrEqualTo(LayoutSpec.maxTilesPerView));
      expect(most(MarkKind.coin), lessThanOrEqualTo(LayoutSpec.maxCoinsPerView));
      expect(most(MarkKind.dot), lessThanOrEqualTo(LayoutSpec.maxDotsPerView));
    });

    test('aynı girdi aynı sonucu verir', () {
      final again = layoutMarks(
          spec: street, fixed: const [], items: items, measure: fakeMeasure);
      expect(again.length, placed.length);
      for (var i = 0; i < placed.length; i++) {
        expect(again[i].item.id, placed[i].item.id);
        expect(again[i].kind, placed[i].kind);
        expect(again[i].label?.side, placed[i].label?.side);
      }
    });

    test('her yer en fazla bir kez çizilir', () {
      final ids = placed.map((m) => m.item.id).toList();
      expect(ids.toSet().length, ids.length);
    });
  });

  group('İstek listesi', () {
    test('her zaman çizilir; üst üste gelen küçük kalbe döner', () {
      const fixed = [
        LayoutItem(id: -1, x: 5600, y: 9600, photo: true, fixed: true, name: 'A'),
        LayoutItem(id: -2, x: 5610, y: 9605, fixed: true, name: 'B'),
        LayoutItem(id: -3, x: 5900, y: 9900, fixed: true, name: 'C'),
      ];
      final placed = layoutMarks(
          spec: street,
          fixed: fixed,
          items: randomPlaces(800),
          measure: fakeMeasure);
      PlacedMark of(int id) => placed.firstWhere((m) => m.item.id == id);
      expect(of(-1).kind, MarkKind.tile);
      expect(of(-2).kind, MarkKind.heart);
      expect(of(-3).kind, MarkKind.feature);
      // Diğer işaretler istek yerlerinin üstüne binmez
      final a = boxOf(of(-1), street);
      final c = boxOf(of(-3), street);
      for (final m in placed.where((m) => !m.item.fixed)) {
        final b = boxOf(m, street);
        expect(b.overlaps(a), isFalse, reason: b.what);
        expect(b.overlaps(c), isFalse, reason: b.what);
      }
    });
  });

  group('Şehir görünümü (kümeler)', () {
    // 64 px aralıklı ızgara: kümeleyicinin verdiği en sık dizilim
    final items = <LayoutItem>[
      for (int i = 0; i < 400; i++)
        LayoutItem(
          id: i,
          x: 3000 + (i % 20) * 64.0,
          y: 7000 + (i ~/ 20) * 64.0,
          count: i % 3 == 0 ? 1 : 5 + i % 40,
          photo: i % 2 == 0,
          mustSee: i % 5 == 0,
          name: 'Yer $i',
        ),
    ];
    final placed = layoutMarks(
        spec: city, fixed: const [], items: items, measure: fakeMeasure);

    test('hiçbir öğe kaybolmaz', () {
      expect(placed.length, items.length);
      expect(placed.fold<int>(0, (s, m) => s + m.item.count),
          items.fold<int>(0, (s, it) => s + it.count));
    });

    test('fotoğraflı olamayan küme sayılı kümeye, tek yer simgeye döner', () {
      for (final m in placed) {
        if (m.kind == MarkKind.tile) {
          expect(m.item.photo, isTrue);
        } else if (m.item.isCluster) {
          expect(m.kind, MarkKind.cluster);
        } else {
          expect(m.kind, m.item.mustSee ? MarkKind.feature : MarkKind.coin);
        }
      }
      expect(placed.where((m) => m.kind == MarkKind.tile).length,
          lessThanOrEqualTo(LayoutSpec.maxTiles));
    });

    test('işaretler ve adlar üst üste binmez', () {
      final boxes = <Box>[];
      for (final m in placed) {
        boxes.add(boxOf(m, city));
        final lb = labelBoxOf(m);
        if (lb != null) boxes.add(lb);
      }
      for (var a = 0; a < boxes.length; a++) {
        for (var b = a + 1; b < boxes.length; b++) {
          expect(boxes[a].overlaps(boxes[b]), isFalse,
              reason: '${boxes[a].what} ile ${boxes[b].what}');
        }
      }
    });
  });

  // Uygulamaya gömülü gerçek veriyle: Antalya, Kaleiçi çevresi.
  group('Gerçek veri (Antalya)', () {
    final file = File('assets/coords/city_7.json.gz');
    if (!file.existsSync()) return;
    final dynamic raw =
        jsonDecode(utf8.decode(gzip.decode(file.readAsBytesSync())));
    final List<Map<String, dynamic>> places = (raw is List
            ? raw
            : (raw as Map).values.firstWhere((v) => v is List) as List)
        .cast<Map<String, dynamic>>();
    final c = MarkerClusterer(places);

    Map<MarkKind, int> run(double zoom, {double lat = 36.886, double lng = 30.706}) {
      final view = GeoBounds.fromCenter(
          lat: lat, lng: lng, zoom: zoom, widthPx: 360, heightPx: 546);
      final res = c.query(view, zoom,
          padding: 0, maxIndividuals: 2500, individualSpacing: 8);
      final double px = 256.0 * math.pow(2.0, MarkerClusterer.baseZoom(zoom));
      final items = <LayoutItem>[
        for (int i = 0; i < res.items.length; i++)
          LayoutItem(
            id: i,
            x: res.items[i].x * px,
            y: res.items[i].y * px,
            count: res.items[i].count,
            photo: res.items[i].photoIndex >= 0,
            mustSee: res.items[i].hasMustSee,
            name: res.items[i].photoIndex >= 0
                ? '${c.locationAt(res.items[i].photoIndex)['name']}'
                : (res.items[i].isCluster
                    ? null
                    : '${c.locationAt(res.items[i].index)['name']}'),
          ),
      ];
      final placed = layoutMarks(
          spec: LayoutSpec(clustered: res.clustered, viewW: 360, viewH: 546),
          fixed: const [],
          items: items,
          measure: fakeMeasure);
      final counts = <MarkKind, int>{};
      var labels = 0;
      for (final m in placed) {
        counts[m.kind] = (counts[m.kind] ?? 0) + 1;
        if (m.label != null) labels++;
      }
      // ignore: avoid_print
      print('zoom $zoom: aday ${items.length} → '
          '${counts.entries.map((e) => '${e.key.name} ${e.value}').join(', ')}'
          ', ad $labels');
      return counts;
    }

    test('Kaleiçi: sokakta ve şehirde fotoğraflar görünür', () {
      final z16 = run(16.0);
      expect(z16[MarkKind.tile] ?? 0, greaterThanOrEqualTo(6));
      expect(z16[MarkKind.tile] ?? 0,
          lessThanOrEqualTo(LayoutSpec.maxTilesPerView));
      run(16.5);
      run(17.0);
      final z15 = run(15.0);
      expect(z15[MarkKind.tile] ?? 0, greaterThanOrEqualTo(3));
      run(15.5);
      run(14.0);
      run(13.0);
      run(11.0);
      // Falez / Konyaaltı çevresi (fotoğraflı yer az)
      run(16.0, lat: 36.8858, lng: 30.6797);
    });
  });
}
