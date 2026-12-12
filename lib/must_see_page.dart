// 📁 lib/must_see_page.dart
//
// Bir şehrin görülmeye değer yerleri, ilçelere ayrılmış tam sayfa liste.
// Ana sayfadaki "Görülmeye değer" başlığından açılır.
//
// Görünüş: teal başlık ve ilçe şeridi; altında üstüne binen bir sayfa. Soldaki
// çizgi ilçeleri birbirine bağlar, her ilçeden kartların üstünden geçen bir
// dal çıkar. Dalın ucundaki yuvarlak düğme o ilçe için rota oluşturur; basınca
// dal yeşille dolar. Başlığın altındaki satır düğmeyi anlatır; sayfa ilk kez
// açıldığında düğmenin yanında bir kez küçük bir balon çıkar.

import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:routeappyeni/create_route/send_request_to_api.dart';
import 'package:routeappyeni/map+directions/map/map.dart';
import 'package:routeappyeni/theme/app_theme.dart';

// Renkler (ana sayfanın yeni tasarımıyla aynı).
const Color _green = Color(0xFF2BAE9A);
const Color _greenLight = Color(0xFF3CC8B0);
const Color _tealDeep = Color(0xFF0E6E62);
const Color _lineSoft = Color(0xFFBFE6DF);
const Color _stopRing = Color(0xFF8FD3C7);
const Color _ink = Color(0xFF12201E);
const Color _muted = Color(0xFF7C8884);
const Color _bg = AppColors.background;

// Ölçüler (360 genişlikte çizimden).
const double _blockH = 256; // bir ilçenin yüksekliği
const double _railX = 28; // soldaki çizginin ortası
const double _nodeY = 20; // ilçe yuvarlağının ortası (ilçenin üstünden)
const double _branchY = 60; // dalın yüksekliği
const double _listLeft = 40; // kartlar bu çizginin solunda görünmez
const double _listTop = 46; // nokta + kısa çizgi + kart
const double _cardW = 121.5;
const double _cardH = 138.4;
const double _cardGap = 9;
const double _cardTop = 32; // listenin içinde kartın üstü
const double _btnBox = 44; // düğmenin dokunma alanı
const double _btn = 30; // görünen yuvarlak: çevresiyle birlikte kartlara değmez
const double _btnRight = 12;
const double _howToH = 34; // düğmeyi anlatan satır

// Balonun bir kez çıktığını telefonda hatırlamak için.
const String _hintBox = 'ui_hints';
const String _hintKey = 'must_see_route_button';

/// Türkçe büyük harf: "İzmir" → "İZMİR", "Kırşehir" → "KIRŞEHİR".
String _trUpper(String s) =>
    s.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();

class MustSeePage extends StatefulWidget {
  final int cityId;
  final String cityName;

  /// İlçe adı → o ilçedeki yerler (gösterilecek sırayla).
  final Map<String, List<Map<String, dynamic>>> byDistrict;

  /// Bir yere dokununca: haritada o yeri açar.
  /// Dokunulan yer ve içinde bulunduğu ilçe listesi.
  final void Function(
      Map<String, dynamic> place, List<Map<String, dynamic>> among) onOpenPlace;

  /// Liste görseli için küçültülmüş adres üretir.
  final String Function(String url) thumb;

  const MustSeePage({
    super.key,
    required this.cityId,
    required this.cityName,
    required this.byDistrict,
    required this.onOpenPlace,
    required this.thumb,
  });

  @override
  State<MustSeePage> createState() => _MustSeePageState();
}

class _MustSeePageState extends State<MustSeePage> {
  final _scroll = ScrollController();
  String? _busy; // rotası oluşturulmakta olan ilçe
  String? _lit; // dalı dolmuş ilçe (rota hazırlanırken ve haritadayken)
  int _inView = 0; // şeritte işaretli ilçe
  bool _autoPlay = true; // ilk ilçede bir kez kendiliğinden oynar
  bool _hint = false; // düğmenin yanındaki balon gösterilecek
  bool _hintVisible = false; // balon şu an ekranda

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadHint();
  }

  /// Balon yalnızca sayfa ilk kez açıldığında çıkar.
  Future<void> _loadHint() async {
    try {
      final box = await Hive.openBox(_hintBox);
      if (box.get(_hintKey) == true) return;
      if (mounted) setState(() => _hint = true);
      // Kaydın bitmesi beklenmez; balon hemen hazır olur.
      box.put(_hintKey, true).then((_) {}, onError: (Object e) {
        debugPrint('MustSeePage hint save: $e');
      });
    } catch (e) {
      debugPrint('MustSeePage hint: $e');
    }
  }

  void _hideHint() {
    if (_hint || _hintVisible) {
      setState(() {
        _hint = false;
        _hintVisible = false;
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  // İlçe i'ye inilince sayfanın kaydırılmış olduğu yer: ilçenin yuvarlağı
  // üstteki şeridin hemen altında durur. (Başlık 184, düğmeyi anlatan satır,
  // üstteki şerit 48.)
  double _offsetOf(int i) => 132 + _howToH + _blockH * i;

  void _onScroll() {
    final n = widget.byDistrict.length;
    final i = ((_scroll.offset - _offsetOf(0)) / _blockH)
        .round()
        .clamp(0, math.max(0, n - 1))
        .toInt();
    if (i != _inView) setState(() => _inView = i);
  }

  void _goTo(int i) {
    if (!_scroll.hasClients) return;
    final target =
        _offsetOf(i).clamp(0.0, _scroll.position.maxScrollExtent).toDouble();
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(target);
    } else {
      _scroll.animateTo(target,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOutCubic);
    }
  }

  /// İlçedeki yerlerin ortasından başlayan 8 duraklı bir rota oluşturup açar.
  /// Başlangıç ilçe merkezi değil yerlerin ortanca konumudur: alan merkezi dağda
  /// kalabilir, gezilecek yerler ise bir arada durur.
  Future<void> _createRoute(String name) async {
    if (_busy != null) return;
    final places = widget.byDistrict[name] ?? const [];
    if (places.isEmpty) return;
    double median(String key) {
      final v = places.map((p) => (p[key] as num).toDouble()).toList()..sort();
      return v[v.length ~/ 2];
    }

    final lat = median('latitude'), lon = median('longitude');
    // Rota ilçede kalsın: en uzak yere kadar olan mesafe (4–25 km arası).
    var far = 0.0;
    for (final p in places) {
      final d = Geolocator.distanceBetween(
              lat,
              lon,
              (p['latitude'] as num).toDouble(),
              (p['longitude'] as num).toDouble()) /
          1000;
      if (d > far) far = d;
    }
    final radius = far.clamp(4.0, 25.0);
    HapticFeedback.selectionClick();
    setState(() {
      _busy = name;
      _lit = name;
    });
    final result = await sendRouteRequestToApi(
      context: context,
      cityId: widget.cityId,
      latitude: lat,
      longitude: lon,
      locationCount: 8,
      mustIncludeIds: const [],
      routeName: '$name Rotası',
      maxRadiusKm: radius,
    );
    if (!mounted) return;
    setState(() => _busy = null);
    final id = result?.routeId;
    if (id != null && id > 0) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => MapScreen(routeId: id)),
      );
    }
    // Haritadan dönünce (ya da rota oluşmadıysa) dal eski hâline döner.
    if (mounted) setState(() => _lit = null);
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.byDistrict.entries.toList();
    final pad = MediaQuery.paddingOf(context);
    final autoPlay = _autoPlay;
    _autoPlay = false;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: _bg,
        // Balon ekrandayken herhangi bir yere dokunmak onu kapatır.
        body: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) {
            if (_hintVisible) _hideHint();
          },
          child: Stack(children: [
            CustomScrollView(
              controller: _scroll,
              slivers: [
                SliverToBoxAdapter(
                  child: _Header(
                    city: widget.cityName,
                    districts: [
                      for (final e in entries) (e.key, e.value.length),
                    ],
                    inView: _inView,
                    scroll: _scroll,
                    onDistrict: _goTo,
                  ),
                ),
                const SliverToBoxAdapter(child: _HowTo()),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, i) {
                      final name = entries[i].key;
                      final places = entries[i].value;
                      return _DistrictBlock(
                        key: ValueKey(name),
                        name: name,
                        places: places,
                        first: i == 0,
                        last: i == entries.length - 1,
                        lit: _lit == name,
                        busy: _busy == name,
                        disabled: _busy != null && _busy != name,
                        autoPlay: autoPlay && i == 0,
                        hint: _hint && i == 0,
                        onHintShown: () => _hintVisible = true,
                        onHintDone: _hideHint,
                        thumb: widget.thumb,
                        onOpenPlace: (p) => widget.onOpenPlace(p, places),
                        onRoute: () => _createRoute(name),
                      );
                    },
                    childCount: entries.length,
                  ),
                ),
                SliverToBoxAdapter(child: SizedBox(height: pad.bottom + 8)),
              ],
            ),
            // Kaydırınca gelen üst şerit.
            AnimatedBuilder(
              animation: _scroll,
              builder: (_, child) {
                final st = _scroll.hasClients ? _scroll.offset : 0.0;
                final o = ((st - 44) / 26).clamp(0.0, 1.0);
                if (o == 0) return const SizedBox.shrink();
                return Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: pad.top + 48,
                  child:
                      IgnorePointer(child: Opacity(opacity: o, child: child)),
                );
              },
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment(-0.22, -1.33),
                    end: Alignment(0.22, 1.33),
                    colors: [Color(0xFF1FA892), Color(0xFF12806F)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF043C35).withValues(alpha: 0.2),
                      offset: const Offset(0, 6),
                      blurRadius: 14.7,
                    ),
                  ],
                ),
                child: Padding(
                  padding: EdgeInsets.only(top: pad.top, left: 56, right: 16),
                  child: const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Görülmeye değer',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        height: 26 / 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Geri.
            Positioned(
              left: 6,
              top: pad.top,
              child: Semantics(
                button: true,
                label: 'Geri',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.maybePop(context),
                  child: const SizedBox(
                    width: 44,
                    height: 44,
                    child: Icon(Icons.arrow_back_rounded,
                        color: Colors.white, size: 24),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Düğmeyi anlatan satır: "(düğme) düğmesi o ilçe için rota oluşturur."
class _HowTo extends StatelessWidget {
  const _HowTo();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _howToH,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 16, 0),
        child: Align(
          alignment: Alignment.topLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Semantics(
              label: 'Yuvarlak rota düğmesi o ilçe için rota oluşturur.',
              excludeSemantics: true,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                ExcludeSemantics(
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(colors: [_green, _greenLight]),
                    ),
                    child: const Icon(Icons.route_rounded,
                        color: Colors.white, size: 13),
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'düğmesi o ilçe için rota oluşturur.',
                  maxLines: 1,
                  style: TextStyle(
                    color: _muted,
                    fontSize: 13.5,
                    height: 20 / 13.5,
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Başlık: şehir, "Görülmeye değer", ilçe şeridi ve üstüne binen sayfanın kenarı
// ─────────────────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  final String city;
  final List<(String, int)> districts;
  final int inView;
  final ScrollController scroll;
  final ValueChanged<int> onDistrict;

  const _Header({
    required this.city,
    required this.districts,
    required this.inView,
    required this.scroll,
    required this.onDistrict,
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return SizedBox(
      height: top + 184,
      // Kenarın gölgesi yalnızca yukarıya, başlığın üstüne düşer; kenarın
      // altına taşan kısmı kesilir (yoksa ilk ilçenin üstünde çizgi kalır).
      child: ClipRect(
        clipper: const _ClipBelow(4),
        child: _content(top),
      ),
    );
  }

  Widget _content(double top) {
    return Stack(clipBehavior: Clip.none, children: [
      const Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-0.22, -1.33),
              end: Alignment(0.22, 1.33),
              stops: [0, 0.84],
              colors: [Color(0xFF1FA892), _tealDeep],
            ),
          ),
        ),
      ),
      // Sağ üstte hafif açık bir ışık.
      Positioned.fill(
        child: LayoutBuilder(builder: (_, c) {
          final h = c.maxHeight + 4; // çizimde başlık 4 daha uzun
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.topRight,
                radius: h / math.min(c.maxWidth, c.maxHeight),
                stops: const [0, 0.56],
                colors: const [Color(0x9948D0B8), Color(0x0048D0B8)],
                transform: _ScaleX(1.3 * c.maxWidth / h),
              ),
            ),
          );
        }),
      ),
      Positioned(
        left: 20,
        right: 20,
        top: top + 54,
        child: AnimatedBuilder(
          animation: scroll,
          builder: (_, child) {
            final st = scroll.hasClients ? scroll.offset : 0.0;
            return Opacity(
              opacity: (1 - (st - 8) / 40).clamp(0.0, 1.0),
              child: child,
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _trUpper(city),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 11.5,
                  height: 14 / 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.6,
                ),
              ),
              const SizedBox(height: 3),
              const FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Görülmeye değer',
                  maxLines: 1,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 31,
                    height: 36 / 31,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: top + 122,
        height: 32,
        child: _DistrictStrip(
          districts: districts,
          selected: inView,
          onTap: onDistrict,
        ),
      ),
      // Üstüne binen sayfanın yuvarlak kenarı. Alttaki 4 birim ilk ilçenin
      // boşluğuna taşar; ikisinin rengi aynı.
      Positioned(
        left: 0,
        right: 0,
        bottom: -4,
        height: 24,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF043C35).withValues(alpha: 0.2),
                offset: const Offset(0, -10),
                blurRadius: 22,
              ),
            ],
          ),
        ),
      ),
    ]);
  }
}

/// Başlığın altından yalnızca [extra] kadar taşmaya izin verir.
class _ClipBelow extends CustomClipper<Rect> {
  final double extra;
  const _ClipBelow(this.extra);

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, 0, size.width, size.height + extra);

  @override
  bool shouldReclip(_ClipBelow old) => old.extra != extra;
}

/// Işığı yatayda genişletir (çizimdeki eliptik ışık).
class _ScaleX extends GradientTransform {
  final double sx;
  const _ScaleX(this.sx);

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    // Sağ kenar yerinde kalır: x' = sx·x + sağ·(1 − sx).
    return Matrix4.diagonal3Values(sx, 1, 1)
      ..setTranslationRaw(bounds.right * (1 - sx), 0, 0);
  }
}

class _DistrictStrip extends StatelessWidget {
  final List<(String, int)> districts;
  final int selected;
  final ValueChanged<int> onTap;

  const _DistrictStrip({
    required this.districts,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      // İlçeleri bağlayan ince hat.
      Positioned(
        left: 24,
        right: 0,
        top: 15,
        height: 2,
        child: ColoredBox(color: Colors.white.withValues(alpha: 0.55)),
      ),
      ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        clipBehavior: Clip.none,
        itemCount: districts.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) => _DistrictChip(
          name: districts[i].$1,
          count: districts[i].$2,
          on: i == selected,
          onTap: () => onTap(i),
        ),
      ),
    ]);
  }
}

class _DistrictChip extends StatelessWidget {
  final String name;
  final int count;
  final bool on;
  final VoidCallback onTap;

  const _DistrictChip({
    required this.name,
    required this.count,
    required this.on,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = on ? _tealDeep : Colors.white;
    return Semantics(
      button: true,
      selected: on,
      label: '$name, $count yer',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.only(left: 10, right: 12),
          decoration: BoxDecoration(
            color: on ? Colors.white : const Color(0xFF2B9A89),
            borderRadius: BorderRadius.circular(16),
            border: on
                ? null
                : Border.all(color: Colors.white.withValues(alpha: 0.36)),
            boxShadow: on
                ? [
                    BoxShadow(
                      color: const Color(0xFF043C35).withValues(alpha: 0.22),
                      offset: const Offset(0, 4),
                      blurRadius: 9.5,
                    ),
                  ]
                : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? _green : null,
                border: Border.all(color: on ? _green : Colors.white, width: 2),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              name,
              style: TextStyle(
                color: fg,
                fontSize: 13.5,
                fontWeight: on ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$count',
              style: TextStyle(
                color: fg.withValues(alpha: 0.78),
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Bir ilçe: çizgideki yuvarlağı, adı, kartların üstünden geçen dal ve düğme
// ─────────────────────────────────────────────────────────────────────────────

class _DistrictBlock extends StatefulWidget {
  final String name;
  final List<Map<String, dynamic>> places;
  final bool first, last;
  final bool lit, busy, disabled, autoPlay;

  /// Düğmenin yanında bir kez çıkan balon.
  final bool hint;
  final VoidCallback? onHintShown, onHintDone;
  final String Function(String) thumb;
  final ValueChanged<Map<String, dynamic>> onOpenPlace;
  final VoidCallback onRoute;

  const _DistrictBlock({
    super.key,
    required this.name,
    required this.places,
    required this.first,
    required this.last,
    required this.lit,
    required this.busy,
    required this.disabled,
    required this.autoPlay,
    this.hint = false,
    this.onHintShown,
    this.onHintDone,
    required this.thumb,
    required this.onOpenPlace,
    required this.onRoute,
  });

  @override
  State<_DistrictBlock> createState() => _DistrictBlockState();
}

class _DistrictBlockState extends State<_DistrictBlock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fill = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final Animation<double> _t =
      CurvedAnimation(parent: _fill, curve: const Cubic(0.4, 0, 0.2, 1));
  final _cards = ScrollController();
  bool _demo = false; // kendiliğinden oynayan gösteri sürüyor
  bool _bubble = false; // balon ekranda
  Timer? _bubbleIn, _bubbleOut;

  bool get _still => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    if (widget.lit) _fill.value = 1;
    if (widget.autoPlay) {
      // Sayfa açıldıktan kısa bir süre sonra dal bir kez dolar ve geri boşalır.
      Future.delayed(const Duration(milliseconds: 700), () {
        if (!mounted || widget.lit || _still) return;
        _demo = true;
        _fill.forward();
        Future.delayed(const Duration(milliseconds: 3400), () {
          if (!mounted || !_demo) return;
          _demo = false;
          if (!widget.lit) _fill.reverse();
        });
      });
    }
    if (widget.hint) _scheduleHint();
  }

  /// Balon, dal düğmeye vardığında çıkar ve birkaç saniye sonra kaybolur.
  void _scheduleHint() {
    _bubbleIn?.cancel();
    _bubbleIn = Timer(Duration(milliseconds: _still ? 300 : 1500), () {
      if (!mounted || !widget.hint) return;
      setState(() => _bubble = true);
      widget.onHintShown?.call();
      _bubbleOut = Timer(const Duration(milliseconds: 4500), () {
        if (!mounted) return;
        setState(() => _bubble = false);
        widget.onHintDone?.call();
      });
    });
  }

  @override
  void didUpdateWidget(_DistrictBlock old) {
    super.didUpdateWidget(old);
    if (widget.hint && !old.hint) _scheduleHint();
    if (!widget.hint && old.hint) {
      _bubbleIn?.cancel();
      _bubbleOut?.cancel();
      if (_bubble) setState(() => _bubble = false);
    }
    if (widget.lit == old.lit) return;
    _demo = false;
    if (_still) {
      _fill.value = widget.lit ? 1 : 0;
    } else if (widget.lit) {
      _fill.forward();
    } else {
      _fill.reverse();
    }
  }

  @override
  void dispose() {
    _bubbleIn?.cancel();
    _bubbleOut?.cancel();
    _fill.dispose();
    _cards.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (_, c) {
      final w = c.maxWidth;
      final lineEnd = w - _btnRight - _btnBox / 2; // düğmenin ortası
      return SizedBox(
        height: _blockH,
        child: Stack(clipBehavior: Clip.none, children: [
          // Soldaki çizgi ve dal.
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _BranchPainter(
                  t: _t,
                  first: widget.first,
                  last: widget.last,
                  lineEnd: lineEnd,
                ),
              ),
            ),
          ),
          // İlçenin yuvarlağı.
          Positioned(
            left: _railX - 8,
            top: _nodeY - 8,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: _green, width: 3.5),
              ),
            ),
          ),
          // İlçenin adı ve yer sayısı.
          Positioned(
            left: 50,
            right: 16,
            top: 6,
            height: 28,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text(
                    widget.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 22,
                      height: 28 / 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${widget.places.length} yer',
                  style: const TextStyle(color: _muted, fontSize: 14),
                ),
              ],
            ),
          ),
          // Kartlar: üstlerindeki noktalarla birlikte yana kayar.
          Positioned(
            left: _listLeft,
            right: 0,
            top: _listTop,
            height: _cardTop + _cardH,
            child: ListView.separated(
              controller: _cards,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(left: 50 - _listLeft, right: 16),
              itemCount: widget.places.length,
              separatorBuilder: (_, __) => const SizedBox(width: _cardGap),
              itemBuilder: (_, j) => _StopCard(
                place: widget.places[j],
                thumb: widget.thumb,
                onTap: () => widget.onOpenPlace(widget.places[j]),
                lit: _StopLit(
                  t: _t,
                  cards: _cards,
                  // Noktanın ilçe içindeki yeri (kaydırılmamışken).
                  x: 50 + j * (_cardW + _cardGap) + _cardW / 2,
                  lineEnd: lineEnd,
                ),
              ),
            ),
          ),
          // Rota düğmesi: dalın ucunda.
          Positioned(
            right: _btnRight,
            top: _branchY - _btnBox / 2,
            child: _RouteButton(
              district: widget.name,
              t: _t,
              busy: widget.busy,
              disabled: widget.disabled,
              onTap: widget.onRoute,
            ),
          ),
          // Bir kez çıkan balon: düğmenin solunda, oku düğmeyi gösterir.
          Positioned(
            right: _btnRight + _btnBox / 2 + _btn / 2 + 7,
            top: _branchY - 15,
            height: 30,
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _bubble ? 1 : 0,
                duration: Duration(milliseconds: _still ? 0 : 220),
                child: AnimatedSlide(
                  offset: _bubble ? Offset.zero : const Offset(0.06, 0),
                  duration: Duration(milliseconds: _still ? 0 : 260),
                  curve: Curves.easeOutCubic,
                  child: const _HintBubble(),
                ),
              ),
            ),
          ),
        ]),
      );
    });
  }
}

/// "Bu ilçe için rota oluştur" balonu; sağındaki ok düğmeyi gösterir.
class _HintBubble extends StatelessWidget {
  const _HintBubble();

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _ink,
          borderRadius: BorderRadius.circular(8),
          boxShadow: [
            BoxShadow(
              color: _ink.withValues(alpha: 0.18),
              offset: const Offset(0, 4),
              blurRadius: 10,
            ),
          ],
        ),
        child: const Text(
          'Bu ilçe için rota oluştur',
          maxLines: 1,
          style: TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      CustomPaint(size: const Size(6, 12), painter: _ArrowRight()),
    ]);
  }
}

class _ArrowRight extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(size.width, size.height / 2)
        ..lineTo(0, size.height)
        ..close(),
      Paint()..color = _ink,
    );
  }

  @override
  bool shouldRepaint(_ArrowRight old) => false;
}

/// Soldaki çizgi (ilçeleri bağlar) ve ilçenin dalı. Basınca dal yeşille dolar.
class _BranchPainter extends CustomPainter {
  final Animation<double> t;
  final bool first, last;
  final double lineEnd;

  _BranchPainter({
    required this.t,
    required this.first,
    required this.last,
    required this.lineEnd,
  }) : super(repaint: t);

  Path _branch() => Path()
    ..moveTo(_railX, _nodeY + 8)
    ..lineTo(_railX, _branchY - 10)
    ..quadraticBezierTo(_railX, _branchY, _railX + 10, _branchY)
    ..lineTo(lineEnd, _branchY);

  @override
  void paint(Canvas canvas, Size size) {
    // Ana çizgi: ilk ilçenin yuvarlağından son ilçeninkine.
    final rail = Paint()..color = _green;
    final top = first ? _nodeY : 0.0;
    final bottom = last ? _nodeY : size.height;
    if (bottom > top) {
      canvas.drawRect(
          Rect.fromLTRB(_railX - 1.5, top, _railX + 1.5, bottom), rail);
    }

    final path = _branch();
    canvas.drawPath(
      path,
      Paint()
        ..color = _lineSoft
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    final v = t.value;
    if (v <= 0) return;
    final m = path.computeMetrics().first;
    canvas.drawPath(
      m.extractPath(0, m.length * v),
      Paint()
        ..color = _green
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_BranchPainter old) =>
      old.first != first || old.last != last || old.lineEnd != lineEnd;
}

/// Bir kartın üstündeki noktanın ne zaman yeşile döneceğini söyler: yeşil dal
/// noktaya varınca. Kartlar kaydırılmışsa noktanın yeri de kayar.
class _StopLit {
  final Animation<double> t;
  final ScrollController cards;
  final double x;
  final double lineEnd;

  const _StopLit({
    required this.t,
    required this.cards,
    required this.x,
    required this.lineEnd,
  });

  Listenable get listenable => Listenable.merge([t, cards]);

  bool get value {
    final v = t.value;
    if (v <= 0) return false;
    final sx = x - (cards.hasClients ? cards.offset : 0.0);
    if (sx < _listLeft || sx > lineEnd) return false;
    // Dalın uzunluğu: aşağı inen kısım, kıvrım, sağa giden kısım.
    const down = _branchY - 10 - (_nodeY + 8);
    const curve = 15.3;
    final len = down + curve + (lineEnd - _railX - 10);
    return v * len >= down + curve + (sx - _railX - 10);
  }
}

class _StopCard extends StatelessWidget {
  final Map<String, dynamic> place;
  final String Function(String) thumb;
  final VoidCallback onTap;
  final _StopLit lit;

  const _StopCard({
    required this.place,
    required this.thumb,
    required this.onTap,
    required this.lit,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _cardW,
      child: Column(children: [
        // Dalın üstündeki nokta ve karta inen kısa çizgi.
        SizedBox(
          height: _cardTop,
          child: Stack(alignment: Alignment.topCenter, children: [
            Positioned(
              top: 20,
              height: 11,
              child: Container(width: 2, color: _lineSoft),
            ),
            Positioned(
              top: _branchY - _listTop - 9,
              child: SizedBox(
                width: 18,
                height: 18,
                child: Center(
                  child: ListenableBuilder(
                    listenable: lit.listenable,
                    builder: (_, __) {
                      final on = lit.value;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        width: on ? 18 : 10,
                        height: on ? 18 : 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: on ? _green : Colors.white,
                          border: Border.all(
                            color: on ? _green : _stopRing,
                            width: on ? 2.5 : 1.5,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ]),
        ),
        _PlaceCard(place: place, thumb: thumb, onTap: onTap),
      ]),
    );
  }
}

class _PlaceCard extends StatelessWidget {
  final Map<String, dynamic> place;
  final String Function(String) thumb;
  final VoidCallback onTap;

  const _PlaceCard({
    required this.place,
    required this.thumb,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: SizedBox(
          width: _cardW,
          height: _cardH,
          child: Stack(fit: StackFit.expand, children: [
            CachedNetworkImage(
              imageUrl: thumb(place['imageUrl'] as String? ?? ''),
              fit: BoxFit.cover,
              memCacheWidth: 400,
              placeholder: (_, __) => const ColoredBox(color: AppColors.teal),
              errorWidget: (_, __, ___) =>
                  const ColoredBox(color: AppColors.teal),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.78),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.4, 1.0],
                ),
              ),
            ),
            Positioned(
              left: 9,
              right: 9,
              bottom: 9,
              child: Text(
                place['name'] as String? ?? '',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Dalın ucundaki yuvarlak düğme. Yazısı yok; simgesi rota.
class _RouteButton extends StatelessWidget {
  final String district;
  final Animation<double> t;
  final bool busy;
  final bool disabled;
  final VoidCallback onTap;

  const _RouteButton({
    required this.district,
    required this.t,
    required this.busy,
    required this.disabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: !disabled && !busy,
      label: '$district için rota oluştur',
      excludeSemantics: true,
      child: Tooltip(
        message: 'Rota oluştur',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: (busy || disabled) ? null : onTap,
          child: SizedBox(
            width: _btnBox,
            height: _btnBox,
            child: Center(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: disabled ? 0.45 : 1,
                child: AnimatedBuilder(
                  animation: t,
                  builder: (_, child) {
                    // Dal düğmeye varınca düğme biraz büyür, çevresi parlar.
                    final h = ((t.value - 0.8) / 0.2).clamp(0.0, 1.0);
                    return Transform.scale(
                      scale: 1 + 0.07 * h,
                      child: Container(
                        width: _btn,
                        height: _btn,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [_green, _greenLight],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: _green.withValues(alpha: 0.34),
                              offset: const Offset(0, 4),
                              blurRadius: 7.8,
                            ),
                            if (h > 0)
                              BoxShadow(
                                color: _green.withValues(alpha: 0.26 * h),
                                spreadRadius: 7,
                              ),
                            const BoxShadow(color: _bg, spreadRadius: 3),
                          ],
                        ),
                        child: child,
                      ),
                    );
                  },
                  child: Center(
                    child: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.route_rounded,
                            color: Colors.white, size: 18),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
