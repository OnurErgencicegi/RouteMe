// 📁 lib/map+directions/map/map_marker_engine.dart
//
// Harita ekranının "hangi işaretler, nerede, nasıl çizilsin" kararını verir:
//   1. Yerleri kümeler / görünür alana indirger   (marker_clusterer.dart)
//   2. Fotoğraf, simge, nokta ve adları yerleştirir (marker_layout.dart)
//   3. Sonucu flutter_map Marker listesine çevirir  (place_markers.dart)
//
// map.dart yalnızca: build() ile işaret listelerini alır, needsRebuild() ile
// kamera hareketinde yeniden hesaplamanın gerekip gerekmediğini sorar.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' show Marker;
import 'package:latlong2/latlong.dart' hide Path;

import 'marker_clusterer.dart';
import 'marker_layout.dart';
import 'place_markers.dart';

typedef ClusterTapCallback = void Function(ClusterItem cluster);
typedef PlaceTapCallback = void Function(Map<String, dynamic> place);

class MapMarkerEngine {
  MarkerClusterer? _clusterer;
  List<Map<String, dynamic>>? _sourceRef;
  int _sourceLen = -1;
  bool _sourceMustSee = false;
  int _sourceExcludeHash = 0;
  ClusterQueryResult? _last;

  /// Ölçülmüş yer adları (ölçüm pahalı; aynı ad yeniden ölçülmez).
  final Map<String, LabelSpec> _labels = <String, LabelSpec>{};

  /// Tek yer modunda yerleşime giren en fazla aday ve adaylar arası en az
  /// uzaklık (daha yakın duranlar zaten ayrı ayrı gösterilemez).
  static const int _maxCandidates = 2500;
  static const double _candidateSpacing = 8;

  /// Bu zoom'un altında (ülke / bölge görünümü) yer adı yazılmaz.
  static const double _labelMinZoom = 11.5;

  /// Şehir değişince / önbellek temizlenince bellek ve durum sıfırlanır.
  void reset() {
    _clusterer = null;
    _sourceRef = null;
    _sourceLen = -1;
    _last = null;
    _labels.clear();
  }

  /// Kamera [view]/[zoom] için son hesaplanan sonuç artık yetersizse true.
  bool needsRebuild(GeoBounds view, double zoom) {
    final ClusterQueryResult? last = _last;
    return last == null || !last.covers(view, zoom);
  }

  int? _pinnedId;

  /// Kullanıcı fotoğraflı bir kümeye dokundu: o fotoğrafın yeri, harita
  /// yakınlaşıp küme bölündükten sonra da fotoğrafıyla görünür.
  void pinPhotoOf(ClusterItem item) {
    final MarkerClusterer? c = _clusterer;
    if (c == null || item.photoIndex < 0 || item.photoIndex >= c.length) return;
    _pinnedId = _parseInt(c.locationAt(item.photoIndex)['id']);
    c.pinPhoto(item.photoIndex);
  }

  /// [source] listesinden, [view] görünür alanı için işaret listeleri üretir.
  ///
  /// [wishlist]: istek listesindeki yerler; kümelere girmez ([excludeIds] ile
  /// dışarıda tutulur), her zaman tek tek çizilir ve ayrı listede döner.
  /// [hideId]: seçili yer; işareti çizilmez (yerinde önizleme kartı durur),
  /// ama yerleşimdeki yerini korur, böylece seçim diğer işaretleri oynatmaz.
  ({List<Marker> regular, List<Marker> wishlist}) build({
    required List<Map<String, dynamic>> source,
    required bool mustSeeOnly,
    required Set<int> excludeIds,
    required List<Map<String, dynamic>> wishlist,
    required Set<int> visitedIds,
    required GeoBounds view,
    required double zoom,
    required PlaceTapCallback onPlaceTap,
    required ClusterTapCallback onClusterTap,
    int? hideId,
  }) {
    final MarkerClusterer clusterer =
        _clustererFor(source, mustSeeOnly, excludeIds);
    if (_pinnedId != null && clusterer.pinnedIndex < 0) {
      clusterer.pinPhotoById(_pinnedId!);
    }
    final ClusterQueryResult res = clusterer.query(
      view,
      zoom,
      maxIndividuals: _maxCandidates,
      individualSpacing: _candidateSpacing,
    );
    _last = res;

    // Yerleşim, bu zoom adımının tabanındaki (en uzak) görünüme göre yapılır:
    // adım boyunca yakınlaştıkça işaretler yalnızca birbirinden uzaklaşır.
    final double base = MarkerClusterer.baseZoom(zoom);
    final double px = 256.0 * math.pow(2.0, base);
    final double screen = 256.0 * math.pow(2.0, zoom);
    final double viewW = ((MarkerClusterer.worldX(view.east) -
                MarkerClusterer.worldX(view.west)) *
            screen)
        .clamp(240.0, 1600.0)
        .toDouble();
    final double viewH = ((MarkerClusterer.worldY(view.south) -
                MarkerClusterer.worldY(view.north)) *
            screen)
        .clamp(320.0, 2400.0)
        .toDouble();
    final LayoutSpec spec = LayoutSpec(
      clustered: res.clustered,
      viewW: viewW,
      viewH: viewH,
      labels: base >= _labelMinZoom,
    );

    final List<ClusterItem> found = res.items;
    final List<LayoutItem> items = <LayoutItem>[
      for (int i = 0; i < found.length; i++)
        _layoutItem(clusterer, found[i], i, px),
    ];

    final List<Map<String, dynamic>> wishLocs = <Map<String, dynamic>>[];
    final List<LayoutItem> fixed = <LayoutItem>[];
    for (final Map<String, dynamic> loc in wishlist) {
      final double? lat = _toDouble(loc['latitude']);
      final double? lng = _toDouble(loc['longitude']);
      if (lat == null || lng == null || lat.isNaN || lng.isNaN) continue;
      fixed.add(LayoutItem(
        id: -1 - wishLocs.length,
        x: MarkerClusterer.worldX(lng) * px,
        y: MarkerClusterer.worldY(lat) * px,
        photo: MarkerClusterer.photoEligible(loc),
        mustSee: loc['must_see'] == true,
        fixed: true,
        name: _nameOf(loc),
      ));
      wishLocs.add(loc);
    }

    final List<PlacedMark> placed = layoutMarks(
      spec: spec,
      fixed: fixed,
      items: items,
      measure: _measure,
    );

    final _Built regular = _Built();
    final _Built wish = _Built();

    for (final PlacedMark m in placed) {
      final LayoutItem it = m.item;

      if (it.fixed) {
        final Map<String, dynamic> loc = wishLocs[-1 - it.id];
        final int id = _parseInt(loc['id']);
        if (id == hideId) continue;
        _addPlace(
          wish,
          m,
          spec,
          loc: loc,
          key: 'w$id',
          seed: id,
          point: LatLng(_toDouble(loc['latitude'])!, _toDouble(loc['longitude'])!),
          visited: visitedIds.contains(id),
          wish: true,
          onTap: () => onPlaceTap(loc),
        );
        continue;
      }

      final ClusterItem c = found[it.id];
      final LatLng point = LatLng(c.lat, c.lng);

      if (c.isCluster) {
        void tap() => onClusterTap(c);
        if (m.kind == MarkKind.tile) {
          final Map<String, dynamic> loc = clusterer.locationAt(c.photoIndex);
          regular.add(
            _tileMarker(
              key: 'T${c.photoIndex}',
              seed: c.photoIndex,
              point: point,
              spec: spec,
              loc: loc,
              chip: '+${GlassCluster.labelFor(c.count - 1)}',
              stacked: c.photoCount > 1,
              onTap: tap,
            ),
            _orderTile,
          );
          _addLabel(regular, m, 'L${c.photoIndex}', c.photoIndex, point, tap);
        } else {
          final double box =
              LayoutSpec.clusterSize(c.count) + GlassCluster.pad;
          regular.add(
            Marker(
              key: ValueKey<String>('K${c.index}'),
              point: point,
              width: box,
              height: box,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: tap,
                child: MarkerPop(
                  seed: c.index,
                  child: GlassCluster.get(c.count, hasMustSee: c.hasMustSee),
                ),
              ),
            ),
            _orderCluster,
          );
        }
        continue;
      }

      final Map<String, dynamic> loc = clusterer.locationAt(c.index);
      final int id = _parseInt(loc['id']);
      if (hideId != null && id == hideId) continue;
      _addPlace(
        regular,
        m,
        spec,
        loc: loc,
        key: '${c.index}',
        seed: c.index,
        point: point,
        visited: visitedIds.contains(id),
        wish: false,
        onTap: () => onPlaceTap(loc),
      );
    }

    return (regular: regular.sorted(), wishlist: wish.sorted());
  }

  // ── İç ──────────────────────────────────────────────────────────────────

  // Çizim sırası (sonra gelen üstte): nokta, simge, küme, büyük simge, ad,
  // fotoğraf.
  static const int _orderDot = 0;
  static const int _orderCoin = 1;
  static const int _orderCluster = 2;
  static const int _orderFeature = 3;
  static const int _orderLabel = 4;
  static const int _orderTile = 5;

  MarkerClusterer _clustererFor(
    List<Map<String, dynamic>> source,
    bool mustSeeOnly,
    Set<int> excludeIds,
  ) {
    final int excludeHash =
        excludeIds.isEmpty ? 0 : Object.hashAllUnordered(excludeIds);
    final MarkerClusterer? current = _clusterer;
    if (current != null &&
        identical(source, _sourceRef) &&
        source.length == _sourceLen &&
        mustSeeOnly == _sourceMustSee &&
        excludeHash == _sourceExcludeHash) {
      return current;
    }
    final MarkerClusterer fresh = MarkerClusterer(
      source,
      mustSeeOnly: mustSeeOnly,
      excludeIds: excludeIds,
    );
    _clusterer = fresh;
    _sourceRef = source;
    _sourceLen = source.length;
    _sourceMustSee = mustSeeOnly;
    _sourceExcludeHash = excludeHash;
    _last = null;
    return fresh;
  }

  LayoutItem _layoutItem(
      MarkerClusterer clusterer, ClusterItem c, int id, double px) {
    final bool photo = c.photoIndex >= 0;
    String? name;
    if (photo) {
      name = _nameOf(clusterer.locationAt(c.photoIndex));
    } else if (!c.isCluster) {
      name = _nameOf(clusterer.locationAt(c.index));
    }
    return LayoutItem(
      id: id,
      x: c.x * px,
      y: c.y * px,
      count: c.count,
      photo: photo,
      mustSee: c.hasMustSee,
      name: name,
    );
  }

  static String? _nameOf(Map<String, dynamic> loc) {
    final String name = (loc['name'] ?? '').toString().trim();
    return name.isEmpty ? null : name;
  }

  ({double w, double h})? _measure(String name) {
    final LabelSpec s = _label(name, TextAlign.center);
    return (w: s.w, h: s.h);
  }

  LabelSpec _label(String name, TextAlign align) {
    final String key =
        align == TextAlign.center ? name : '$name\u0000${align.index}';
    final LabelSpec? hit = _labels[key];
    if (hit != null) return hit;
    if (_labels.length > 600) _labels.clear();
    return _labels[key] = LabelSpec(name, align: align);
  }

  /// Tek bir yerin işaretini (ve varsa adını) [out]'a ekler.
  void _addPlace(
    _Built out,
    PlacedMark m,
    LayoutSpec spec, {
    required Map<String, dynamic> loc,
    required String key,
    required int seed,
    required LatLng point,
    required bool visited,
    required bool wish,
    required VoidCallback onTap,
  }) {
    final int typeId = _parseInt(loc['type_id'], fallback: 1);
    final bool must = loc['must_see'] == true;

    Marker coin(String prefix, double size, {required bool gold}) {
      final double box = size + 14;
      return Marker(
        key: ValueKey<String>('$prefix$key'),
        point: point,
        width: box,
        height: box,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: MarkerPop(
            seed: seed,
            child: PlaceCoin.get(
              typeId: typeId,
              size: size,
              gold: gold,
              visited: visited,
              wish: wish,
            ),
          ),
        ),
      );
    }

    switch (m.kind) {
      case MarkKind.tile:
        out.add(
          _tileMarker(
            key: 'T$key',
            seed: seed,
            point: point,
            spec: spec,
            loc: loc,
            visited: visited,
            wish: wish,
            onTap: onTap,
          ),
          _orderTile,
        );
        break;
      case MarkKind.feature:
        out.add(coin('G', LayoutSpec.featureSize, gold: must), _orderFeature);
        break;
      case MarkKind.coin:
        out.add(coin('C', LayoutSpec.coinSize, gold: must), _orderCoin);
        break;
      case MarkKind.dot:
        out.add(
          Marker(
            key: ValueKey<String>('D$key'),
            point: point,
            width: 22,
            height: 22,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: MarkerPop(seed: seed, child: const PlaceDot()),
            ),
          ),
          _orderDot,
        );
        break;
      case MarkKind.heart:
        out.add(
          Marker(
            key: ValueKey<String>('H$key'),
            point: point,
            width: 24,
            height: 24,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: MarkerPop(seed: seed, child: const WishHeart()),
            ),
          ),
          _orderCoin,
        );
        break;
      case MarkKind.cluster:
        break; // kümeler build() içinde çizilir
    }

    _addLabel(out, m, 'L$key', seed, point, onTap);
  }

  Marker _tileMarker({
    required String key,
    required int seed,
    required LatLng point,
    required LayoutSpec spec,
    required Map<String, dynamic> loc,
    required VoidCallback onTap,
    String? chip,
    bool stacked = false,
    bool visited = false,
    bool wish = false,
  }) {
    return Marker(
      key: ValueKey<String>(key),
      point: point,
      width: spec.tileW + PhotoTile.margin * 2,
      height: spec.tileH + PhotoTile.margin * 2,
      child: MarkerPop(
        seed: seed,
        fade: true,
        child: PhotoTile(
          imageUrl: markerPhotoUrl((loc['imageUrl'] ?? '').toString()),
          width: spec.tileW,
          height: spec.tileH,
          typeId: _parseInt(loc['type_id'], fallback: 1),
          chip: chip,
          stacked: stacked,
          visited: visited,
          wish: wish,
          onTap: onTap,
        ),
      ),
    );
  }

  /// Yerleşim bir ad kutusu verdiyse adı ayrı bir işaret olarak ekler. Kutu,
  /// yerin noktasına göre sabit bir uzaklıkta durur (hizalama ile).
  void _addLabel(
    _Built out,
    PlacedMark m,
    String key,
    int seed,
    LatLng point,
    VoidCallback onTap,
  ) {
    final PlacedLabel? label = m.label;
    final String? name = m.item.name;
    if (label == null || name == null) return;
    final LabelSpec spec = _label(
      name,
      label.side == LabelSide.right
          ? TextAlign.left
          : (label.side == LabelSide.left ? TextAlign.right : TextAlign.center),
    );
    out.add(
      Marker(
        key: ValueKey<String>(key),
        point: point,
        width: label.w,
        height: label.h,
        // flutter_map: kutunun sol kenarı = nokta + (hizalama.x - 1) * genişlik / 2
        alignment: Alignment(
          1 + 2 * label.dx / label.w,
          1 + 2 * label.dy / label.h,
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: MarkerPop(
            seed: seed,
            fadeOnly: true,
            child: HaloLabel(spec: spec),
          ),
        ),
      ),
      _orderLabel,
    );
  }

  static double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  static int _parseInt(dynamic v, {int fallback = 0}) {
    if (v == null) return fallback;
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }
}

/// Çizim sırasına göre dizilecek işaretler (aynı sıradakiler eklenme
/// sırasını korur).
class _Built {
  final List<Marker> _markers = <Marker>[];
  final List<int> _orders = <int>[];

  void add(Marker marker, int order) {
    _markers.add(marker);
    _orders.add(order);
  }

  List<Marker> sorted() {
    final List<int> idx = List<int>.generate(_markers.length, (int i) => i)
      ..sort((int a, int b) {
        final int c = _orders[a].compareTo(_orders[b]);
        return c != 0 ? c : a.compareTo(b);
      });
    return <Marker>[for (final int i in idx) _markers[i]];
  }
}
