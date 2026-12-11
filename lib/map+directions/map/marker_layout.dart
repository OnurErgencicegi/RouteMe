// 📁 lib/map+directions/map/marker_layout.dart
//
// Haritadaki işaretlerin yerleşimi: hangi yer fotoğrafıyla, hangisi simgeyle,
// hangisi noktayla görünecek ve adlar nereye yazılacak.
//
// Kurallar (önem sırasıyla yerleşir; sonra gelen, önce gelene yer açtırmaz):
//   1. İstek listesindeki yerler her zaman çizilir.
//   2. Fotoğraflar birbirine değmez ve bir ekranlık alanda en fazla
//      [LayoutSpec.maxTilesPerView] tane olur.
//   3. Fotoğrafı olmayan ya da sığmayan "görülmesi gereken" yerler büyük
//      (altın halkalı) simgeyle çizilir.
//   4. Adlar: önce altına, sığmazsa sağına, soluna, üstüne yazılır; hiçbir
//      yere sığmazsa yazılmaz.
//   5. Diğer yerler aralıklı küçük simgelerdir; sığmayanlar noktaya döner.
//
// Küme modunda (uzak görünüm) öğeler zaten birbirinden uzaktır: hepsi çizilir,
// yalnızca fotoğraf sayısı ve adlar yukarıdaki kurallara uyar.
//
// Saf Dart: Flutter'a bağımlı değil (birim testi kolay). Koordinatlar
// "taban zoom"daki pikseldir (bkz. MarkerClusterer.baseZoom): aynı yarım zoom
// adımı boyunca yerleşim değişmez, yakınlaştıkça işaretler yalnızca
// birbirinden uzaklaşır.

/// Bir yerin haritadaki çizim biçimi.
enum MarkKind {
  /// Fotoğraf (tek yer ya da fotoğraflı küme).
  tile,

  /// Büyük simge: "görülmesi gereken" yer ya da istek listesindeki yer.
  feature,

  /// Küçük simge.
  coin,

  /// Nokta: simgesi sığmayan yer.
  dot,

  /// Sayılı küme.
  cluster,

  /// Küçük kalp: başka bir istek yerinin altında kalan istek yeri.
  heart,
}

enum LabelSide { below, right, left, above }

/// Yerleştirilecek öğe (tek yer ya da küme).
class LayoutItem {
  /// Çağıranın verdiği kimlik (sonucu kendi verisiyle eşlemek için).
  final int id;

  /// Taban zoom'daki piksel konumu.
  final double x;
  final double y;

  /// 1: tek yer; büyükse küme.
  final int count;

  /// Fotoğrafı var (küme için: üzerinde durduğu yerin fotoğrafı).
  final bool photo;

  /// Tek yer: "görülmesi gereken". Küme: içinde böyle bir yer var.
  final bool mustSee;

  /// İstek listesinde: her zaman çizilir.
  final bool fixed;

  /// Yazılacak ad; null ise ad yazılmaz.
  final String? name;

  const LayoutItem({
    required this.id,
    required this.x,
    required this.y,
    this.count = 1,
    this.photo = false,
    this.mustSee = false,
    this.fixed = false,
    this.name,
  });

  bool get isCluster => count > 1;
}

/// Yerleşmiş bir adın kutusu; konum, öğenin noktasına göredir.
class PlacedLabel {
  /// Kutunun sol kenarı − nokta x.
  final double dx;

  /// Kutunun üst kenarı − nokta y.
  final double dy;
  final double w;
  final double h;
  final LabelSide side;

  const PlacedLabel({
    required this.dx,
    required this.dy,
    required this.w,
    required this.h,
    required this.side,
  });
}

class PlacedMark {
  final LayoutItem item;
  final MarkKind kind;
  PlacedLabel? label;

  PlacedMark(this.item, this.kind);
}

/// Bir adın kaplayacağı kutu (boşluk payı dahil); null: ad yazılmaz.
typedef LabelMeasure = ({double w, double h})? Function(String name);

/// Boyutlar ve sınırlar (mantıksal piksel).
class LayoutSpec {
  /// Küme modu (uzak görünüm) mü?
  final bool clustered;

  /// Görünür alanın boyutu: "bir ekranda en fazla" sınırları buna göredir.
  final double viewW;
  final double viewH;

  /// Adlar yazılsın mı (çok uzak görünümde yazılmaz).
  final bool labels;

  const LayoutSpec({
    required this.clustered,
    required this.viewW,
    required this.viewH,
    this.labels = true,
  });

  /// Fotoğraf kutusu.
  double get tileW => clustered ? 48 : 52;
  double get tileH => clustered ? 56 : 60;

  static const double featureSize = 35;
  static const double coinSize = 27;
  static const double dotSize = 9;
  static const double heartSize = 16;

  /// İki fotoğraf kutusu arasında kalacak en az boşluk.
  static const double tileGap = 6;

  /// İki simge merkezi arasındaki en az uzaklık.
  static const double coinSpacing = 44;

  /// İki nokta arasındaki en az uzaklık.
  static const double dotSpacing = 19;

  /// Bir ekranlık alandaki en fazla fotoğraf / simge / nokta.
  static const int maxTilesPerView = 12;
  static const int maxCoinsPerView = 34;
  static const int maxDotsPerView = 48;

  /// Hazırlanan bölgenin tamamındaki en fazla fotoğraf.
  static const int maxTiles = 48;

  /// Fotoğraflı kümenin köşesindeki "+N" etiketinin taşma payı.
  static const double chipOverRight = 9;
  static const double chipOverTop = 7;
  static const double chipHeight = 18;
  static const double chipMaxWidth = 40;

  /// Sayılı kümenin çapı.
  static double clusterSize(int count) {
    if (count < 10) return 30;
    if (count < 40) return 36;
    if (count < 100) return 42;
    if (count < 1000) return 48;
    return 52;
  }
}

// ── Çakışma ızgaraları ─────────────────────────────────────────────────────

const int _keyMul = 4194304; // 2^22

class _Rect {
  final double l;
  final double t;
  final double r;
  final double b;
  const _Rect(this.l, this.t, this.r, this.b);
}

/// Kutular için kaba ızgara: "bu kutu yerleşmiş bir kutuyla kesişiyor mu?"
class _RectGrid {
  static const double _cell = 96;
  final Map<int, List<_Rect>> _cells = <int, List<_Rect>>{};

  void add(double l, double t, double r, double b) {
    final _Rect rect = _Rect(l, t, r, b);
    final int cx1 = (r / _cell).floor();
    final int cy1 = (b / _cell).floor();
    for (int cx = (l / _cell).floor(); cx <= cx1; cx++) {
      for (int cy = (t / _cell).floor(); cy <= cy1; cy++) {
        (_cells[cx * _keyMul + cy] ??= <_Rect>[]).add(rect);
      }
    }
  }

  bool hits(double l, double t, double r, double b) {
    final int cx1 = (r / _cell).floor();
    final int cy1 = (b / _cell).floor();
    for (int cx = (l / _cell).floor(); cx <= cx1; cx++) {
      for (int cy = (t / _cell).floor(); cy <= cy1; cy++) {
        final List<_Rect>? list = _cells[cx * _keyMul + cy];
        if (list == null) continue;
        for (final _Rect o in list) {
          if (o.l < r && o.r > l && o.t < b && o.b > t) return true;
        }
      }
    }
    return false;
  }
}

/// Noktalar için ızgara: yakınlık ve "şu dikdörtgende kaç tane var" soruları.
class _PointGrid {
  final double cell;
  final Map<int, List<double>> _cells = <int, List<double>>{};

  _PointGrid(this.cell);

  void add(double x, double y) {
    (_cells[(x / cell).floor() * _keyMul + (y / cell).floor()] ??= <double>[])
      ..add(x)
      ..add(y);
  }

  /// [d] uzaklığından yakın bir nokta var mı? ([d] <= [cell] olmalı.)
  bool anyWithin(double x, double y, double d) {
    final int cx = (x / cell).floor();
    final int cy = (y / cell).floor();
    final double d2 = d * d;
    for (int ix = cx - 1; ix <= cx + 1; ix++) {
      for (int iy = cy - 1; iy <= cy + 1; iy++) {
        final List<double>? list = _cells[ix * _keyMul + iy];
        if (list == null) continue;
        for (int k = 0; k < list.length; k += 2) {
          final double dx = list[k] - x;
          final double dy = list[k + 1] - y;
          if (dx * dx + dy * dy < d2) return true;
        }
      }
    }
    return false;
  }

  /// Dikdörtgenin içindeki nokta sayısı [limit]'e ulaşıyor mu?
  bool reaches(double l, double t, double r, double b, int limit) {
    int n = 0;
    final int cx1 = (r / cell).floor();
    final int cy1 = (b / cell).floor();
    for (int cx = (l / cell).floor(); cx <= cx1; cx++) {
      for (int cy = (t / cell).floor(); cy <= cy1; cy++) {
        final List<double>? list = _cells[cx * _keyMul + cy];
        if (list == null) continue;
        for (int k = 0; k < list.length; k += 2) {
          final double px = list[k];
          final double py = list[k + 1];
          if (px >= l && px <= r && py >= t && py <= b) {
            if (++n >= limit) return true;
          }
        }
      }
    }
    return false;
  }
}

// ── Yerleşim ───────────────────────────────────────────────────────────────

/// [fixed] (istek listesi) ve önem sırasına dizilmiş [items] için yerleşimi
/// hesaplar. Sonuç her çağrıda aynıdır (rastgelelik yok).
List<PlacedMark> layoutMarks({
  required LayoutSpec spec,
  required List<LayoutItem> fixed,
  required List<LayoutItem> items,
  required LabelMeasure measure,
}) {
  final List<PlacedMark> out = <PlacedMark>[];
  final List<PlacedMark> named = <PlacedMark>[];

  /// Yerleşmiş her şey: işaret kutuları ve adlar.
  final _RectGrid solid = _RectGrid();

  /// Fotoğraf kutuları ve istek yerleri: yeni fotoğraf bunlara değemez.
  final _RectGrid tileBoxes = _RectGrid();
  final _PointGrid tilePoints = _PointGrid(128);
  int tileCount = 0;

  final double tw = spec.tileW / 2;
  final double th = spec.tileH / 2;
  const double fh = LayoutSpec.featureSize / 2;
  final double halfW = spec.viewW / 2;
  final double halfH = spec.viewH / 2;

  void addTile(LayoutItem it) {
    final PlacedMark m = PlacedMark(it, MarkKind.tile);
    out.add(m);
    named.add(m);
    tileBoxes.add(it.x - tw, it.y - th, it.x + tw, it.y + th);
    solid.add(it.x - tw, it.y - th, it.x + tw, it.y + th);
    if (it.isCluster) {
      // Köşedeki "+N" etiketi
      final double r = it.x + tw + LayoutSpec.chipOverRight;
      final double t = it.y - th - LayoutSpec.chipOverTop;
      solid.add(r - LayoutSpec.chipMaxWidth, t, r, t + LayoutSpec.chipHeight);
    }
    tilePoints.add(it.x, it.y);
    tileCount++;
  }

  bool tileFits(LayoutItem it) {
    if (tileCount >= LayoutSpec.maxTiles) return false;
    const double g = LayoutSpec.tileGap;
    if (tileBoxes.hits(
        it.x - tw - g, it.y - th - g, it.x + tw + g, it.y + th + g)) {
      return false;
    }
    return !tilePoints.reaches(it.x - halfW, it.y - halfH, it.x + halfW,
        it.y + halfH, LayoutSpec.maxTilesPerView);
  }

  void addFeature(LayoutItem it) {
    final PlacedMark m = PlacedMark(it, MarkKind.feature);
    out.add(m);
    named.add(m);
    solid.add(it.x - fh, it.y - fh, it.x + fh, it.y + fh);
  }

  // 1. İstek listesi: her zaman çizilir. Başka bir istek yerinin altında
  //    kalan, küçük bir kalbe döner.
  for (final LayoutItem it in fixed) {
    final double bw = it.photo ? tw : fh;
    final double bh = it.photo ? th : fh;
    if (tileBoxes.hits(it.x - bw, it.y - bh, it.x + bw, it.y + bh)) {
      const double s = LayoutSpec.heartSize / 2;
      out.add(PlacedMark(it, MarkKind.heart));
      solid.add(it.x - s, it.y - s, it.x + s, it.y + s);
      continue;
    }
    if (it.photo) {
      addTile(it);
    } else {
      addFeature(it);
      tileBoxes.add(it.x - fh, it.y - fh, it.x + fh, it.y + fh);
    }
  }

  void placeLabels() {
    if (!spec.labels) return;
    for (final PlacedMark m in named) {
      final String? name = m.item.name;
      if (name == null || name.isEmpty) continue;
      final ({double w, double h})? size = measure(name);
      if (size == null) continue;
      final double w = size.w;
      final double h = size.h;
      final double x = m.item.x;
      final double y = m.item.y;
      final bool tile = m.kind == MarkKind.tile;
      final double bw = tile ? tw : fh;
      final double bh = tile ? th : fh;
      // Üst köşede "+N" etiketi ya da rozet olabilir: üstteki ad biraz açılır
      final double topExtra = tile ? 9 : 5;
      for (final LabelSide side in LabelSide.values) {
        double l;
        double t;
        switch (side) {
          case LabelSide.below:
            l = x - w / 2;
            t = y + bh + 2;
            break;
          case LabelSide.right:
            l = x + bw + 4;
            t = y - h / 2;
            break;
          case LabelSide.left:
            l = x - bw - 4 - w;
            t = y - h / 2;
            break;
          case LabelSide.above:
            l = x - w / 2;
            t = y - bh - topExtra - h;
            break;
        }
        if (solid.hits(l, t, l + w, t + h)) continue;
        solid.add(l, t, l + w, t + h);
        m.label = PlacedLabel(dx: l - x, dy: t - y, w: w, h: h, side: side);
        break;
      }
    }
  }

  if (spec.clustered) {
    // Öğeler birbirinden uzak: hepsi çizilir.
    for (final LayoutItem it in items) {
      if (it.photo && tileFits(it)) {
        addTile(it);
      } else if (it.isCluster) {
        final double r = LayoutSpec.clusterSize(it.count) / 2 + 2;
        out.add(PlacedMark(it, MarkKind.cluster));
        solid.add(it.x - r, it.y - r, it.x + r, it.y + r);
      } else if (it.mustSee) {
        addFeature(it);
      } else {
        const double r = LayoutSpec.coinSize / 2;
        out.add(PlacedMark(it, MarkKind.coin));
        solid.add(it.x - r, it.y - r, it.x + r, it.y + r);
      }
    }
    placeLabels();
    return out;
  }

  // 2. Fotoğraflar
  final List<LayoutItem> afterTiles = <LayoutItem>[];
  for (final LayoutItem it in items) {
    if (it.photo && tileFits(it)) {
      addTile(it);
    } else {
      afterTiles.add(it);
    }
  }

  // 3. Görülmesi gereken yerler (fotoğrafsız ya da fotoğrafı sığmayan)
  final _PointGrid coinNear = _PointGrid(LayoutSpec.coinSpacing);
  final _PointGrid coinCount = _PointGrid(128);
  final List<LayoutItem> afterFeatures = <LayoutItem>[];
  for (final LayoutItem it in afterTiles) {
    const double c = fh + 3;
    if (it.mustSee && !solid.hits(it.x - c, it.y - c, it.x + c, it.y + c)) {
      addFeature(it);
      coinNear.add(it.x, it.y);
    } else {
      afterFeatures.add(it);
    }
  }

  // 4. Adlar: simgelerden önce yerleşir, simgeler adların üstüne binmez.
  placeLabels();

  // 5. Küçük simgeler
  final List<LayoutItem> afterCoins = <LayoutItem>[];
  for (final LayoutItem it in afterFeatures) {
    const double r = LayoutSpec.coinSize / 2;
    const double c = r + 3;
    if (coinNear.anyWithin(it.x, it.y, LayoutSpec.coinSpacing) ||
        solid.hits(it.x - c, it.y - c, it.x + c, it.y + c) ||
        coinCount.reaches(it.x - halfW, it.y - halfH, it.x + halfW,
            it.y + halfH, LayoutSpec.maxCoinsPerView)) {
      afterCoins.add(it);
      continue;
    }
    out.add(PlacedMark(it, MarkKind.coin));
    solid.add(it.x - r, it.y - r, it.x + r, it.y + r);
    coinNear.add(it.x, it.y);
    coinCount.add(it.x, it.y);
  }

  // 6. Noktalar
  final _PointGrid dotNear = _PointGrid(LayoutSpec.dotSpacing);
  final _PointGrid dotCount = _PointGrid(128);
  for (final LayoutItem it in afterCoins) {
    const double c = LayoutSpec.dotSize / 2 + 5;
    if (dotNear.anyWithin(it.x, it.y, LayoutSpec.dotSpacing) ||
        solid.hits(it.x - c, it.y - c, it.x + c, it.y + c) ||
        dotCount.reaches(it.x - halfW, it.y - halfH, it.x + halfW,
            it.y + halfH, LayoutSpec.maxDotsPerView)) {
      continue;
    }
    out.add(PlacedMark(it, MarkKind.dot));
    dotNear.add(it.x, it.y);
    dotCount.add(it.x, it.y);
  }

  return out;
}
