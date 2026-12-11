// 📁 lib/map+directions/map/place_preview.dart
//
// Haritada bir yere dokununca, yerinde açılan küçük kart.
//   • Kart yerin tam üstünde durur ve haritayla birlikte kayar.
//   • Arkadaki harita ve diğer işaretler soluklaşır; seçilen yerin işareti
//     yerine küçük bir nokta kalır.
//   • Karta (ya da "Detayları gör"e) dokununca mekân sayfası açılır;
//     haritaya dokununca kart kapanır.
//
// Kart bir flutter_map katmanıdır (FlutterMap.children içine konur): kamerayı
// dinler ve ekrandaki yerini her karede kendisi hesaplar.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' show MapCamera;
import 'package:latlong2/latlong.dart' hide Path;

import 'place_markers.dart';

/// Kartta gösterilen tür adları (ana sayfadaki adlarla aynı). Listede
/// olmayan türlerde tür adı yazılmaz.
const Map<int, String> kPlaceTypeLabels = <int, String>{
  1: 'Müze',
  7: 'Tarihi alan',
  8: 'Antik kent',
  9: 'İbadethane',
  10: 'Meydan',
  11: 'Park',
  18: 'Plaj',
  25: 'Mağara',
  27: 'Anıt',
  28: 'Anıt',
  39: 'Seyir noktası',
};

class PlacePreviewData {
  final int id;
  final LatLng point;
  final String name;

  /// Boş olabilir (kart o zaman fotoğrafsız, kısa hâliyle açılır).
  final String imageUrl;
  final int typeId;
  final bool mustSee;
  final bool visited;
  final bool wished;

  /// "350 m uzakta" gibi; konum bilinmiyorsa null.
  final String? distance;

  const PlacePreviewData({
    required this.id,
    required this.point,
    required this.name,
    required this.imageUrl,
    required this.typeId,
    required this.mustSee,
    required this.visited,
    required this.wished,
    this.distance,
  });

  bool get hasPhoto => imageUrl.isNotEmpty;
}

/// Harita katmanı: soluklaştırma, yerin noktası ve kart.
class PlacePreviewLayer extends StatefulWidget {
  /// null: kapalı.
  final PlacePreviewData? data;
  final VoidCallback onOpen;
  final VoidCallback onToggleWish;

  const PlacePreviewLayer({
    super.key,
    required this.data,
    required this.onOpen,
    required this.onToggleWish,
  });

  @override
  State<PlacePreviewLayer> createState() => _PlacePreviewLayerState();
}

class _PlacePreviewLayerState extends State<PlacePreviewLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    reverseDuration: const Duration(milliseconds: 170),
  );
  late final Animation<double> _pop = CurvedAnimation(
    parent: _c,
    curve: const Cubic(0.34, 1.36, 0.64, 1.0),
    reverseCurve: Curves.easeIn,
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.0, 0.45, curve: Curves.easeOut),
    reverseCurve: Curves.easeIn,
  );

  /// Kapanırken hareket bitene kadar son veri tutulur.
  PlacePreviewData? _shown;

  @override
  void initState() {
    super.initState();
    _shown = widget.data;
    if (_shown != null) _c.forward();
  }

  @override
  void didUpdateWidget(PlacePreviewLayer old) {
    super.didUpdateWidget(old);
    final PlacePreviewData? d = widget.data;
    if (d != null) {
      final bool other = _shown == null || _shown!.id != d.id;
      _shown = d;
      if (other || _c.status == AnimationStatus.reverse) {
        _c.forward(from: other ? 0.0 : _c.value);
      }
    } else if (old.data != null) {
      _c.reverse().whenCompleteOrCancel(() {
        if (mounted && widget.data == null && _c.isDismissed) {
          setState(() => _shown = null);
        }
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final PlacePreviewData? d = _shown;
    if (d == null) return const SizedBox.shrink();

    final MapCamera camera = MapCamera.of(context);
    final Offset p = camera.latLngToScreenOffset(d.point);
    final Size size = camera.nonRotatedSize;

    return Positioned.fill(
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          // Harita ve diğer işaretler soluklaşır (dokunmayı engellemez).
          Positioned.fill(
            child: IgnorePointer(
              child: FadeTransition(
                opacity: _fade,
                child: const ColoredBox(color: Color(0x75FFFFFF)),
              ),
            ),
          ),
          Positioned(
            left: p.dx - 20,
            top: p.dy - 20,
            width: 40,
            height: 40,
            child: IgnorePointer(
              child: ScaleTransition(
                scale: _pop,
                child: const CustomPaint(painter: _AnchorPainter()),
              ),
            ),
          ),
          Positioned(
            left: p.dx - PlacePreviewCard.width / 2,
            width: PlacePreviewCard.width,
            bottom: size.height - (p.dy - PlacePreviewCard.anchorGap),
            child: FadeTransition(
              opacity: _fade,
              child: ScaleTransition(
                scale: _pop,
                alignment: Alignment.bottomCenter,
                child: PlacePreviewCard(
                  data: d,
                  onOpen: widget.onOpen,
                  onToggleWish: widget.onToggleWish,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Seçilen yerin noktası: saydam hale, beyaz halka, yeşil çekirdek.
class _AnchorPainter extends CustomPainter {
  const _AnchorPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    final Paint p = Paint()..isAntiAlias = true;
    p.color = const Color(0x3817A68C);
    canvas.drawCircle(c, 14, p);
    p.color = const Color(0x240B2A33);
    canvas.drawCircle(c.translate(0, 1), 8.8, p);
    p.color = Colors.white;
    canvas.drawCircle(c, 8.5, p);
    p.color = MarkerColors.teal;
    canvas.drawCircle(c, 6, p);
  }

  @override
  bool shouldRepaint(covariant _AnchorPainter old) => false;
}

class PlacePreviewCard extends StatelessWidget {
  final PlacePreviewData data;
  final VoidCallback onOpen;
  final VoidCallback onToggleWish;

  const PlacePreviewCard({
    super.key,
    required this.data,
    required this.onOpen,
    required this.onToggleWish,
  });

  static const double width = 216;

  /// Kartın ucu ile yerin noktası arasındaki boşluk.
  static const double anchorGap = 14;

  /// Yaklaşık en büyük yükseklik (uç dahil): harita, kartın sığacağı kadar
  /// kaydırılırken kullanılır.
  static double maxHeightFor(PlacePreviewData d) => d.hasPhoto ? 262 : 142;

  static const TextStyle _title = TextStyle(
    color: MarkerColors.ink,
    fontSize: 15.5,
    height: 1.2,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.15,
    decoration: TextDecoration.none,
  );

  static const TextStyle _meta = TextStyle(
    color: MarkerColors.inkSoft,
    fontSize: 11,
    height: 1.25,
    fontWeight: FontWeight.w500,
    decoration: TextDecoration.none,
  );

  @override
  Widget build(BuildContext context) {
    final String? type = kPlaceTypeLabels[data.typeId];
    final List<String> meta = <String>[
      if (type != null) type,
      if (data.distance != null) data.distance!,
    ];

    final Widget title = Text(
      data.name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: _title,
    );

    final Widget? metaLine = (meta.isEmpty && !data.visited)
        ? null
        : Text.rich(
            TextSpan(
              children: <InlineSpan>[
                if (data.visited) ...<InlineSpan>[
                  const WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: EdgeInsets.only(right: 3),
                      child: Icon(Icons.check_circle_rounded,
                          size: 12, color: MarkerColors.teal),
                    ),
                  ),
                  TextSpan(
                    text: meta.isEmpty ? 'Gittin' : 'Gittin · ',
                    style: const TextStyle(
                      color: MarkerColors.tealDeep,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                TextSpan(text: meta.join(' · ')),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _meta,
          );

    final Widget actions = Row(
      children: <Widget>[
        Expanded(child: _PillButton(label: 'Detayları gör', onTap: onOpen)),
        const SizedBox(width: 7),
        _RoundButton(
          icon: data.wished
              ? Icons.favorite_rounded
              : Icons.favorite_border_rounded,
          color: data.wished ? MarkerColors.pink : MarkerColors.ink,
          tooltip: 'Keşke orada olsam',
          onTap: onToggleWish,
        ),
      ],
    );

    final Widget body;
    if (data.hasPhoto) {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _Photo(data: data),
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 9, 9, 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                title,
                if (metaLine != null) ...<Widget>[
                  const SizedBox(height: 3),
                  metaLine,
                ],
                const SizedBox(height: 10),
                actions,
              ],
            ),
          ),
        ],
      );
    } else {
      body = Padding(
        padding: const EdgeInsets.fromLTRB(9, 8, 9, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                SizedBox(
                  width: 44,
                  height: 44,
                  child: PlaceCoin.get(
                    typeId: data.typeId,
                    size: 36,
                    gold: data.mustSee,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      title,
                      if (metaLine != null) ...<Widget>[
                        const SizedBox(height: 2),
                        metaLine,
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            actions,
          ],
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onOpen,
      child: CustomPaint(
        painter: const _BubblePainter(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(5, 5, 5, 11 + _BubblePainter.tail),
          // Sistem yazı boyutu büyütülmüş olsa da kart taşmasın.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.1,
            child: body,
          ),
        ),
      ),
    );
  }
}

/// Kartın gövdesi: köşeleri yuvarlak beyaz kutu ve yeri gösteren uç.
class _BubblePainter extends CustomPainter {
  const _BubblePainter();

  static const double tail = 9;
  static const double radius = 24;

  @override
  void paint(Canvas canvas, Size size) {
    final double h = size.height - tail;
    final double cx = size.width / 2;
    final Path path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, size.width, h), const Radius.circular(radius)))
      ..moveTo(cx - 11, h - 0.5)
      ..quadraticBezierTo(cx - 4, h, cx - 2, h + tail - 2.5)
      ..quadraticBezierTo(cx, h + tail, cx + 2, h + tail - 2.5)
      ..quadraticBezierTo(cx + 4, h, cx + 11, h - 0.5)
      ..close();

    canvas.drawPath(
      path.shift(const Offset(0, 10)),
      Paint()
        ..color = const Color(0x3D0B2A33)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
    canvas.drawPath(
      path.shift(const Offset(0, 2)),
      Paint()
        ..color = const Color(0x260B2A33)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawPath(
      path,
      Paint()
        ..isAntiAlias = true
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _BubblePainter old) => false;
}

class _Photo extends StatelessWidget {
  final PlacePreviewData data;

  const _Photo({required this.data});

  @override
  Widget build(BuildContext context) {
    final String large = markerPhotoUrl(data.imageUrl, width: 500);
    final String small = markerPhotoUrl(data.imageUrl);
    const Widget blank = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFFEDF7F4), Color(0xFFD9ECE7)],
        ),
      ),
      child: SizedBox.expand(),
    );
    // Haritadaki küçük fotoğraf çoğu zaman telefonda hazırdır: büyük hâli
    // gelene kadar o görünür.
    final Widget waiting = small == large
        ? blank
        : CachedNetworkImage(
            imageUrl: small,
            fit: BoxFit.cover,
            memCacheWidth: 330,
            fadeInDuration: Duration.zero,
            placeholder: (_, __) => blank,
            errorWidget: (_, __, ___) => blank,
          );

    return ClipRRect(
      borderRadius: BorderRadius.circular(19),
      child: SizedBox(
        height: 122,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            CachedNetworkImage(
              imageUrl: large,
              fit: BoxFit.cover,
              memCacheWidth: 660,
              fadeInDuration: const Duration(milliseconds: 200),
              fadeOutDuration: const Duration(milliseconds: 120),
              placeholder: (_, __) => waiting,
              errorWidget: (_, __, ___) => waiting,
            ),
            if (data.mustSee)
              const Positioned(left: 8, top: 8, child: _MustSeeTag()),
            if (data.visited || data.wished)
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: data.wished ? MarkerColors.pink : MarkerColors.teal,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.8),
                  ),
                  child: Icon(
                    data.wished ? Icons.favorite_rounded : Icons.check_rounded,
                    size: 12,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MustSeeTag extends StatelessWidget {
  const _MustSeeTag();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 3.5, 8, 3.5),
      decoration: BoxDecoration(
        color: const Color(0xF2FFFFFF),
        borderRadius: BorderRadius.circular(11),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.star_rounded, size: 13, color: MarkerColors.gold),
          SizedBox(width: 3),
          Text(
            'Görülmesi gereken',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: MarkerColors.ink,
              fontSize: 10.5,
              height: 1.15,
              fontWeight: FontWeight.w700,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _PillButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: MarkerColors.teal,
      borderRadius: BorderRadius.circular(17),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 34,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  size: 17, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  const _RoundButton({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: Material(
        color: const Color(0xFFEDF3F2),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(icon, size: 17, color: color),
          ),
        ),
      ),
    );
  }
}
