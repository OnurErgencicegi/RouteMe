// 📁 lib/map+directions/map/marker_clusterer.dart
//
// ── NEDEN VAR ─────────────────────────────────────────────────────────────
// İstanbul'da ~25.800 nokta var. Eskiden bunların HEPSİ için her yeniden
// çizimde bir Marker + GestureDetector üretiliyordu ve flutter_map'in
// MarkerLayer'ı da her karede hepsini ekrana izdüşürüyordu → telefon donuyordu.
//
// Bu sınıf, noktaları zoom seviyesine göre kümeler ve yalnızca ekranda
// görünen (biraz payla genişletilmiş) bölgeyi döndürür:
//
//   zoom < 16  → mesafeye dayalı KÜMELER (sayıyla). Kümeler gerçek yerlerin
//                üzerinde durur; kaydırırken yerinde kalır, zıplamaz.
//                Her yarım zoom adımının kümeleri bir kez hesaplanıp saklanır
//                (kümeler ekranda 64–90 px aralıkla durur).
//   zoom >= 16 → TEK NOKTALAR. Puanı yüksek olan önce gelir, ekranda birbirine
//                çok yakın olanlar elenir (üst üste binmesin), en fazla
//                [maxIndividuals] tane döner.
//
// ── NOT ───────────────────────────────────────────────────────────────────
// Saf Dart: Flutter'a bağımlı değil (birim testi kolay). Skor hesabı mevcut
// ImportanceScorer'dan gelir; böylece pin önemi eskisiyle aynı kalır.

import 'dart:math' as math;
import 'dart:typed_data';

import 'importance_scorer.dart' show ImportanceScorer;

const double _tilePx = 256.0; // flutter_map karo boyutu (TomTom tileSize=256)
const int _gridMul = 4194304; // 2^22: ızgara hücre anahtarı çarpanı
const int _bucketCount = 8192; // tek nokta sorgusu için kaba ızgara (2^13)

// ── Mercator yardımcıları (dünya koordinatı: x,y ∈ [0,1]) ─────────────────
double _worldX(double lng) => (lng + 180.0) / 360.0;

double _worldY(double lat) {
  final double clamped =
      lat < -85.05112878 ? -85.05112878 : (lat > 85.05112878 ? 85.05112878 : lat);
  final double s = math.sin(clamped * math.pi / 180.0);
  return 0.5 - math.log((1.0 + s) / (1.0 - s)) / (4.0 * math.pi);
}

double _lngOf(double x) => x * 360.0 - 180.0;

double _latOf(double y) {
  final double n = math.pi - 2.0 * math.pi * y;
  return 180.0 / math.pi * math.atan(0.5 * (math.exp(n) - math.exp(-n)));
}

double? _toDouble(dynamic v) {
  if (v == null) return null;
  if (v is double) return v;
  if (v is int) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

int _toInt(dynamic v) {
  if (v == null) return 0;
  if (v is int) return v;
  if (v is double) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

// ── Genel tipler ───────────────────────────────────────────────────────────

/// Coğrafi dikdörtgen (derece). flutter_map'e bağımlı değildir.
class GeoBounds {
  final double south;
  final double north;
  final double west;
  final double east;

  const GeoBounds({
    required this.south,
    required this.north,
    required this.west,
    required this.east,
  });

  /// Merkez + zoom + ekran boyutundan (mantıksal piksel) görünür alan.
  /// Harita henüz çizilmediyse (kamera yoksa) yaklaşık değer için kullanılır.
  factory GeoBounds.fromCenter({
    required double lat,
    required double lng,
    required double zoom,
    required double widthPx,
    required double heightPx,
  }) {
    final double world = _tilePx * math.pow(2.0, zoom);
    final double cx = _worldX(lng);
    final double cy = _worldY(lat);
    final double hw = widthPx / 2.0 / world;
    final double hh = heightPx / 2.0 / world;
    return GeoBounds(
      south: _latOf(cy + hh),
      north: _latOf(cy - hh),
      west: _lngOf(cx - hw),
      east: _lngOf(cx + hw),
    );
  }
}

/// Haritada tek bir öğe: küme ([count] > 1) ya da tek nokta ([count] == 1).
class ClusterItem {
  final double lat;
  final double lng;
  final double x; // dünya koordinatı
  final double y;
  final int count;

  /// Tek nokta için kendi indeksi; küme için kümedeki en yüksek puanlı noktanın
  /// indeksi (kümeye kararlı bir kimlik olarak da kullanılır).
  final int index;
  final bool hasMustSee;

  /// Fotoğrafı gösterilecek yerin indeksi: kümedeki (ya da tek noktadaki)
  /// fotoğraflı "görülmesi gereken" yerlerin en yüksek puanlısı; yoksa -1.
  /// Bir küme yakınlaştırılıp bölündüğünde aynı yer, içinde kaldığı parçada
  /// yine seçilir: fotoğraf yerinden oynamaz.
  final int photoIndex;

  /// Kümedeki fotoğraflı yer sayısı (tek nokta için 0 ya da 1).
  final int photoCount;

  // Kümedeki noktaları kapsayan kutu (kümeye dokununca oraya yakınlaşmak için)
  final double minLat;
  final double maxLat;
  final double minLng;
  final double maxLng;

  const ClusterItem({
    required this.lat,
    required this.lng,
    required this.x,
    required this.y,
    required this.count,
    required this.index,
    required this.hasMustSee,
    this.photoIndex = -1,
    this.photoCount = 0,
    required this.minLat,
    required this.maxLat,
    required this.minLng,
    required this.maxLng,
  });

  bool get isCluster => count > 1;
}

class _WorldRect {
  final double x0;
  final double x1;
  final double y0;
  final double y1;
  const _WorldRect(this.x0, this.x1, this.y0, this.y1);

  factory _WorldRect.of(GeoBounds b) =>
      _WorldRect(_worldX(b.west), _worldX(b.east), _worldY(b.north), _worldY(b.south));
}

/// [MarkerClusterer.query] sonucu. Hangi kamera durumları için hâlâ geçerli
/// olduğunu [covers] ile söyler (gereksiz yeniden hesaplamayı önler).
class ClusterQueryResult {
  final List<ClusterItem> items;
  final bool clustered;

  /// Zoom durumu anahtarı (küme seviyesi veya tek nokta yarım-zoom adımı).
  final int stateKey;

  final double _x0;
  final double _x1;
  final double _y0;
  final double _y1;

  ClusterQueryResult._(
    this.items,
    this.clustered,
    this.stateKey,
    this._x0,
    this._x1,
    this._y0,
    this._y1,
  );

  /// Görünür alan [view] bu sonucun (paylı) alanı içinde kalıyor ve zoom durumu
  /// değişmediyse true: yeniden hesaplamaya gerek yok.
  bool covers(GeoBounds view, double zoom) {
    if (MarkerClusterer.zoomStateKey(zoom) != stateKey) return false;
    final _WorldRect w = _WorldRect.of(view);
    return w.x0 >= _x0 && w.x1 <= _x1 && w.y0 >= _y0 && w.y1 <= _y1;
  }
}

class _Acc {
  int count = 1;
  double sumX;
  double sumY;
  int bestIndex;
  double bestScore;
  bool must;
  int photos;
  double minLat;
  double maxLat;
  double minLng;
  double maxLng;

  _Acc(int i, double x, double y, double score, bool isMust, bool isPhoto,
      double lat, double lng)
      : photos = isPhoto ? 1 : 0,
        sumX = x,
        sumY = y,
        bestIndex = i,
        bestScore = score,
        must = isMust,
        minLat = lat,
        maxLat = lat,
        minLng = lng,
        maxLng = lng;

  void add(int i, double x, double y, double score, bool isMust, bool isPhoto,
      double lat, double lng) {
    count++;
    if (isPhoto) photos++;
    sumX += x;
    sumY += y;
    if (score > bestScore) {
      bestScore = score;
      bestIndex = i;
    }
    if (isMust) must = true;
    if (lat < minLat) minLat = lat;
    if (lat > maxLat) maxLat = lat;
    if (lng < minLng) minLng = lng;
    if (lng > maxLng) maxLng = lng;
  }
}

// ── Kümeleyici ─────────────────────────────────────────────────────────────

class MarkerClusterer {
  /// Bu zoom ve üstünde kümeleme yok, tek noktalar gösterilir.
  static const double individualMinZoom = 16.0;

  /// Kümeleme yarıçapı (ekran pikseli). Küme merkezleri birbirinden en az bu
  /// kadar uzak olur; küme işaretleri (en fazla 56 px) üst üste binmez.
  static const double clusterRadiusPx = 64.0;

  /// Bellekte tutulan küme seviyesi sayısı (en son kullanılanlar kalır).
  static const int _maxCachedLevels = 6;

  /// Tek nokta modunda iki pin arasındaki en az mesafe (ekran pikseli).
  static const double individualSpacingPx = 34.0;

  /// Geçerli (koordinatı olan, filtrelerden geçen) noktalar.
  final List<Map<String, dynamic>> points;

  final Float64List _lat;
  final Float64List _lng;
  final Float64List _x;
  final Float64List _y;
  final Float64List _score;
  final Uint8List _must;

  /// Haritada fotoğrafıyla gösterilebilen yer mi (1/0). Bkz. [photoEligible].
  final Uint8List _photo;

  /// Önem sırası (bkz. [_photoFirst]); bir kez hesaplanır.
  List<int>? _order;

  final Map<int, List<ClusterItem>> _levels = <int, List<ClusterItem>>{};

  /// Kullanıcının dokunduğu fotoğrafın yeri (indeks) ya da -1. Bu yer hangi
  /// kümeye düşerse düşsün o kümenin fotoğrafı odur: kümeler zoom seviyeleri
  /// arasında iç içe olmadığından, puana göre seçim tek başına fotoğrafın
  /// yakınlaşınca yerinde kalmasını garanti etmez.
  int _pinned = -1;
  int get pinnedIndex => _pinned;

  /// Sıralama: dokunulan fotoğraf, sonra fotoğraflı yerler, sonra puan.
  int _photoFirst(int a, int b) {
    if (a == _pinned) return b == _pinned ? 0 : -1;
    if (b == _pinned) return 1;
    final int p = _photo[b].compareTo(_photo[a]);
    if (p != 0) return p;
    final int c = _score[b].compareTo(_score[a]);
    return c != 0 ? c : a.compareTo(b);
  }

  /// [index] fotoğraflı bir yer değilse yok sayılır.
  void pinPhoto(int index) {
    if (index < 0 || index >= points.length || _photo[index] != 1) return;
    if (index == _pinned) return;
    _pinned = index;
    _levels.clear();
    _order = null;
  }

  /// Aynı yeri id ile sabitler (kümeleyici yeniden kurulduğunda).
  void pinPhotoById(int coordId) {
    for (int i = 0; i < points.length; i++) {
      if (_toInt(points[i]['id']) == coordId) {
        pinPhoto(i);
        return;
      }
    }
  }
  Map<int, List<int>>? _grid;

  MarkerClusterer._(
    this.points,
    this._lat,
    this._lng,
    this._x,
    this._y,
    this._score,
    this._must,
    this._photo,
  );

  /// [locations] içinden geçerli koordinatlı noktaları alır.
  /// [mustSeeOnly]: sadece must_see noktalar. [excludeIds]: dışarıda bırakılacak id'ler
  /// (ör. wishlist; onlar ayrı katmanda çiziliyor).
  factory MarkerClusterer(
    List<Map<String, dynamic>> locations, {
    bool mustSeeOnly = false,
    Set<int> excludeIds = const <int>{},
  }) {
    final List<Map<String, dynamic>> kept = <Map<String, dynamic>>[];
    final List<double> lat = <double>[];
    final List<double> lng = <double>[];
    final List<double> xs = <double>[];
    final List<double> ys = <double>[];
    final List<double> score = <double>[];
    final List<int> must = <int>[];
    final List<int> photo = <int>[];

    for (final Map<String, dynamic> loc in locations) {
      final double? la = _toDouble(loc['latitude']);
      final double? ln = _toDouble(loc['longitude']);
      if (la == null || ln == null) continue;
      if (la.isNaN || ln.isNaN || la.abs() > 90.0 || ln.abs() > 180.0) continue;

      final bool isMust = loc['must_see'] == true;
      if (mustSeeOnly && !isMust) continue;
      if (excludeIds.isNotEmpty && excludeIds.contains(_toInt(loc['id']))) continue;

      kept.add(loc);
      lat.add(la);
      lng.add(ln);
      xs.add(_worldX(ln));
      ys.add(_worldY(la));
      must.add(isMust ? 1 : 0);
      photo.add(photoEligible(loc) ? 1 : 0);
      score.add(ImportanceScorer.calculate(
        coordRating: _toDouble(loc['coord_rating']),
        mustSee: isMust,
        ratingsTotal: _toInt(loc['ratings_total']),
      ));
    }

    return MarkerClusterer._(
      kept,
      Float64List.fromList(lat),
      Float64List.fromList(lng),
      Float64List.fromList(xs),
      Float64List.fromList(ys),
      Float64List.fromList(score),
      Uint8List.fromList(must),
      Uint8List.fromList(photo),
    );
  }

  int get length => points.length;

  Map<String, dynamic> locationAt(int index) => points[index];
  double scoreAt(int index) => _score[index];
  bool mustSeeAt(int index) => _must[index] == 1;
  bool photoAt(int index) => _photo[index] == 1;

  /// Bu yer haritada fotoğrafıyla gösterilebilir mi?
  ///
  /// Vikipedi (Wikimedia) görselleri küçük boyutta ve ücretsiz iner. Bunun
  /// dışındaki adresler uygulamanın kendi deposundadır (çoğu işletme
  /// fotoğrafı): harita kaydırıldıkça her biri o depodan ineceği için yalnızca
  /// "görülmesi gereken" yerlerde kullanılır. Böylece haritadaki fotoğraf
  /// sayısı ve depoya giden istek kendiliğinden sınırlı kalır.
  static bool photoEligible(Map<String, dynamic> loc) {
    final Object? img = loc['imageUrl'];
    if (img is! String || img.isEmpty) return false;
    return loc['must_see'] == true || img.contains('wikimedia.org');
  }

  /// Dünya koordinatı (0..1): işaret yerleşimi aynı izdüşümü kullanır.
  static double worldX(double lng) => _worldX(lng);
  static double worldY(double lat) => _worldY(lat);

  /// Aynı değeri veren iki zoom için sonuç da aynıdır (yarım zoom adımı).
  static int zoomStateKey(double zoom) {
    final int half = (zoom * 2.0).floor();
    if (zoom < individualMinZoom) return half < 0 ? 0 : half;
    return 1000 + half;
  }

  /// [zoom]'un içinde olduğu yarım adımın tabanı: o adımın en uzak görünümü.
  /// Yerleşim bu zoom'a göre hesaplanırsa adım boyunca hiçbir şey üst üste
  /// binmez (yakınlaştıkça işaretler yalnızca birbirinden uzaklaşır).
  static double baseZoom(double zoom) {
    final double b = (zoom * 2.0).floor() / 2.0;
    return b < 0 ? 0 : b;
  }

  /// [view] görünür alanını [padding] kadar (görünür boyutun oranı, her yönde)
  /// genişleterek öğeleri döndürür. Kaydırma sırasında kenarlar boş kalmasın diye.
  ClusterQueryResult query(
    GeoBounds view,
    double zoom, {
    double padding = 0.5,
    int maxIndividuals = 800,
    double individualSpacing = individualSpacingPx,
  }) {
    final _WorldRect w = _WorldRect.of(view);
    final double padX = (w.x1 - w.x0) * padding;
    final double padY = (w.y1 - w.y0) * padding;
    final double x0 = w.x0 - padX;
    final double x1 = w.x1 + padX;
    final double y0 = w.y0 - padY;
    final double y1 = w.y1 + padY;

    final bool clustered = zoom < individualMinZoom;
    final List<ClusterItem> items = clustered
        ? _clustersIn((zoom * 2.0).floor(), x0, x1, y0, y1)
        : _individualsIn(
            baseZoom(zoom), x0, x1, y0, y1, maxIndividuals, individualSpacing);

    return ClusterQueryResult._(
      items,
      clustered,
      zoomStateKey(zoom),
      x0,
      x1,
      y0,
      y1,
    );
  }

  // ── Küme modu ────────────────────────────────────────────────────────────

  List<ClusterItem> _clustersIn(
    int half,
    double x0,
    double x1,
    double y0,
    double y1,
  ) {
    final List<ClusterItem> all = _clustersAt(half);
    final List<ClusterItem> out = <ClusterItem>[];
    for (final ClusterItem c in all) {
      if (c.x < x0 || c.x > x1 || c.y < y0 || c.y > y1) continue;
      out.add(c);
    }
    return out;
  }

  /// Tüm noktaların [half] yarım-zoom adımındaki (zoom = half / 2) kümeleri.
  /// Bir kez hesaplanır; en son kullanılan [_maxCachedLevels] seviye saklanır.
  ///
  /// Mesafeye dayalı kümeleme (Google Maps "NonHierarchicalDistanceBased" gibi):
  /// noktalar önem sırasıyla gezilir; henüz bir kümeye girmemiş her nokta yeni
  /// bir küme başlatır ve [clusterRadiusPx] içindeki boştaki komşuları toplar.
  /// Küme, en önemli üyesinin (gerçek bir yerin) üzerinde durur.
  /// Eski sabit ızgara yöntemi balonları dama tahtası gibi dizip yan yana
  /// hücrelerde üst üste bindiriyordu.
  List<ClusterItem> _clustersAt(int half) {
    final int lv = half < 0 ? 0 : half;
    final List<ClusterItem>? cached = _levels.remove(lv);
    if (cached != null) {
      _levels[lv] = cached; // en son kullanılan sona
      return cached;
    }

    final int n = points.length;
    final double r = clusterRadiusPx / (_tilePx * math.pow(2.0, lv / 2.0));
    final double r2 = r * r;

    final Map<int, List<int>> grid = <int, List<int>>{};
    for (int i = 0; i < n; i++) {
      final int key = (_x[i] / r).floor() * _gridMul + (_y[i] / r).floor();
      (grid[key] ??= <int>[]).add(i);
    }

    // Kümeler önce fotoğraflı "görülmesi gereken" yerlerin üzerine kurulur
    // (dokunulan fotoğraf en başta), sonra diğerleri önem sırasıyla. Böylece
    // fotoğraf her zaman kendi yerinin tam üzerinde durur ve iki fotoğraflı
    // yer aynı kümede birbirini saklamaz. Eşitlikte indeks (kararlı sonuç).
    final List<int> order =
        _order ??= (List<int>.generate(n, (int i) => i)..sort(_photoFirst));

    final Uint8List used = Uint8List(n);
    final List<ClusterItem> out = <ClusterItem>[];

    for (final int s in order) {
      if (used[s] == 1) continue;
      used[s] = 1;
      final double sx = _x[s];
      final double sy = _y[s];
      final _Acc a = _Acc(s, sx, sy, _score[s], _must[s] == 1, _photo[s] == 1,
          _lat[s], _lng[s]);

      final int cx = (sx / r).floor();
      final int cy = (sy / r).floor();
      for (int dx = -1; dx <= 1; dx++) {
        for (int dy = -1; dy <= 1; dy++) {
          final List<int>? near = grid[(cx + dx) * _gridMul + (cy + dy)];
          if (near == null) continue;
          for (final int j in near) {
            if (used[j] == 1) continue;
            final double ddx = _x[j] - sx;
            final double ddy = _y[j] - sy;
            if (ddx * ddx + ddy * ddy > r2) continue;
            used[j] = 1;
            a.add(j, _x[j], _y[j], _score[j], _must[j] == 1, _photo[j] == 1,
                _lat[j], _lng[j]);
          }
        }
      }

      if (a.count == 1) {
        out.add(_single(s));
      } else {
        out.add(ClusterItem(
          lat: _lat[s],
          lng: _lng[s],
          x: sx,
          y: sy,
          count: a.count,
          index: a.bestIndex,
          hasMustSee: a.must,
          photoIndex: _photo[s] == 1 ? s : -1,
          photoCount: a.photos,
          minLat: a.minLat,
          maxLat: a.maxLat,
          minLng: a.minLng,
          maxLng: a.maxLng,
        ));
      }
    }
    _levels[lv] = out;
    if (_levels.length > _maxCachedLevels) _levels.remove(_levels.keys.first);
    return out;
  }

  ClusterItem _single(int i) => ClusterItem(
        lat: _lat[i],
        lng: _lng[i],
        x: _x[i],
        y: _y[i],
        count: 1,
        index: i,
        hasMustSee: _must[i] == 1,
        photoIndex: _photo[i] == 1 ? i : -1,
        photoCount: _photo[i],
        minLat: _lat[i],
        maxLat: _lat[i],
        minLng: _lng[i],
        maxLng: _lng[i],
      );

  // ── Tek nokta modu ───────────────────────────────────────────────────────

  void _ensureGrid() {
    if (_grid != null) return;
    final Map<int, List<int>> g = <int, List<int>>{};
    for (int i = 0; i < points.length; i++) {
      int bx = (_x[i] * _bucketCount).floor();
      int by = (_y[i] * _bucketCount).floor();
      if (bx < 0) bx = 0;
      if (by < 0) by = 0;
      if (bx > _bucketCount - 1) bx = _bucketCount - 1;
      if (by > _bucketCount - 1) by = _bucketCount - 1;
      (g[bx * _bucketCount + by] ??= <int>[]).add(i);
    }
    _grid = g;
  }

  List<ClusterItem> _individualsIn(
    double zoom,
    double x0,
    double x1,
    double y0,
    double y1,
    int cap,
    double spacing,
  ) {
    _ensureGrid();
    final Map<int, List<int>> grid = _grid!;

    int bx0 = (x0 * _bucketCount).floor();
    int bx1 = (x1 * _bucketCount).floor();
    int by0 = (y0 * _bucketCount).floor();
    int by1 = (y1 * _bucketCount).floor();
    if (bx0 < 0) bx0 = 0;
    if (by0 < 0) by0 = 0;
    if (bx1 > _bucketCount - 1) bx1 = _bucketCount - 1;
    if (by1 > _bucketCount - 1) by1 = _bucketCount - 1;

    // Alandaki adaylar
    final List<int> cand = <int>[];
    for (int bx = bx0; bx <= bx1; bx++) {
      for (int by = by0; by <= by1; by++) {
        final List<int>? list = grid[bx * _bucketCount + by];
        if (list == null) continue;
        for (final int i in list) {
          final double px = _x[i];
          final double py = _y[i];
          if (px < x0 || px > x1 || py < y0 || py > y1) continue;
          cand.add(i);
        }
      }
    }

    // Fotoğraflı yerler önce, sonra puanı yüksek olan; eşitlikte indeks
    cand.sort(_photoFirst);

    // Ekranda birbirine çok yakın olanları ele (üst üste binmesin).
    // [spacing] <= 0 ise eleme yapılmaz.
    final double worldPx = _tilePx * math.pow(2.0, zoom);
    final Map<int, List<int>> occupied = <int, List<int>>{};
    final List<ClusterItem> out = <ClusterItem>[];

    for (final int i in cand) {
      if (spacing <= 0) {
        out.add(_single(i));
        if (out.length >= cap) break;
        continue;
      }
      final double px = _x[i] * worldPx;
      final double py = _y[i] * worldPx;
      final int cx = (px / spacing).floor();
      final int cy = (py / spacing).floor();

      bool blocked = false;
      for (int dx = -1; dx <= 1 && !blocked; dx++) {
        for (int dy = -1; dy <= 1 && !blocked; dy++) {
          final List<int>? near = occupied[(cx + dx) * _gridMul + (cy + dy)];
          if (near == null) continue;
          for (final int j in near) {
            final double ddx = px - _x[j] * worldPx;
            final double ddy = py - _y[j] * worldPx;
            if (ddx * ddx + ddy * ddy < spacing * spacing) {
              blocked = true;
              break;
            }
          }
        }
      }
      if (blocked) continue;

      (occupied[cx * _gridMul + cy] ??= <int>[]).add(i);
      out.add(_single(i));
      if (out.length >= cap) break;
    }
    return out;
  }
}
