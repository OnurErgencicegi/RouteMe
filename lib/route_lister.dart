// 📁 lib/route_lister.dart
//
// DEĞİŞİKLİKLER:
//   • creatorPfpUrl, creatorNickname, onCreatorTap parametreleri eklendi.
//   • Header: sol = pfp + nickname (tıklanabilir), orta = rota adı, sağ = kalp butonu.

import 'package:routeappyeni/auth/guest.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart' show Polyline;
import 'package:latlong2/latlong.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/routes_page.dart' show routeDisplayName;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF4F6F8);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

// ─────────────────────────────────────────────────────────────────────────────

class RouteLister extends StatefulWidget {
  final List<Map<String, dynamic>> orderedCoords;
  final void Function(Map<String, dynamic> coord) onCoordTapped;

  /// Rota ID — like endpoint için gerekli.
  final int routeId;

  /// Rota adı — header ortasında gösterilir.
  final String routeName;

  /// API erişimi için provider.
  final ApiProvider apiProvider;

  /// Rotayı oluşturan kişinin profil fotoğrafı URL'si.
  final String? creatorPfpUrl;

  /// Rotayı oluşturan kişinin kullanıcı adı.
  final String? creatorNickname;

  /// Profil fotoğrafı veya isme tıklandığında çağrılır.
  final void Function(String nickname)? onCreatorTap;

  /// Haritada çizilen yol; toplam ve duraklar arası mesafe bundan ölçülür.
  final List<Polyline> polylines;

  /// Yürüyerek mi, araçla mı.
  final bool isWalking;
  final VoidCallback onToggleMode;

  const RouteLister({
    super.key,
    required this.orderedCoords,
    required this.onCoordTapped,
    required this.routeId,
    required this.routeName,
    required this.apiProvider,
    this.creatorPfpUrl,
    this.creatorNickname,
    this.onCreatorTap,
    this.polylines = const [],
    this.isWalking = true,
    required this.onToggleMode,
  });

  @override
  State<RouteLister> createState() => _RouteListerState();
}

class _RouteListerState extends State<RouteLister>
    with SingleTickerProviderStateMixin {
  static const double _snapExpanded = 0.62;
  static const double _snapCollapsed = 0.13;

  late AnimationController _animController;
  late Animation<double> _heightFactor;
  double _currentFactor = _snapExpanded;

  // ── Like state ─────────────────────────────────────────────────────────────
  bool _isLiked = false;
  int _likeCount = 0;
  bool _likeLoading = true;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _heightFactor = Tween<double>(
      begin: _snapExpanded,
      end: _snapExpanded,
    ).animate(CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
    ));

    _fetchLikeStatus();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  // ── Like ───────────────────────────────────────────────────────────────────

  Future<void> _fetchLikeStatus() async {
    try {
      final result = await widget.apiProvider.checkRouteLike(widget.routeId);
      if (!mounted) return;
      setState(() {
        _isLiked = result['liked'] as bool? ?? false;
        _likeCount = (result['like_count'] as num?)?.toInt() ?? 0;
        _likeLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _likeLoading = false);
      debugPrint('⚠️ RouteLister: checkRouteLike hatası → $e');
    }
  }

  Future<void> _toggleLike() async {
    if (!requireAccount(context)) return;
    if (_likeLoading) return;

    setState(() {
      _isLiked = !_isLiked;
      _likeCount += _isLiked ? 1 : -1;
      _likeLoading = true;
    });

    try {
      final result = await widget.apiProvider.toggleRouteLike(widget.routeId);
      if (!mounted) return;
      if (result != null) {
        setState(() {
          _isLiked = result['liked'] as bool? ?? _isLiked;
          _likeCount = (result['like_count'] as num?)?.toInt() ?? _likeCount;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLiked = !_isLiked;
        _likeCount += _isLiked ? 1 : -1;
      });
      debugPrint('❌ RouteLister: toggleRouteLike hatası → $e');
    } finally {
      if (mounted) setState(() => _likeLoading = false);
    }
  }

  // ── Snap ───────────────────────────────────────────────────────────────────

  void _snapTo(double target) {
    _heightFactor = Tween<double>(
      begin: _currentFactor,
      end: target,
    ).animate(CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
    ));
    _animController
      ..reset()
      ..forward();
    setState(() => _currentFactor = target);
  }

  void _onDragUpdate(DragUpdateDetails d) {
    final screenH = MediaQuery.of(context).size.height;
    final delta = -d.delta.dy / screenH;
    final next = (_currentFactor + delta).clamp(_snapCollapsed, _snapExpanded);
    setState(() {
      _currentFactor = next;
      _heightFactor = AlwaysStoppedAnimation(next);
    });
  }

  void _onDragEnd(DragEndDetails d) {
    final velocity = d.primaryVelocity ?? 0;
    if (velocity > 400) {
      _snapTo(_snapCollapsed);
    } else if (velocity < -400) {
      _snapTo(_snapExpanded);
    } else {
      final mid = (_snapExpanded + _snapCollapsed) / 2;
      _snapTo(_currentFactor >= mid ? _snapExpanded : _snapCollapsed);
    }
  }

  // ── Mesafe ─────────────────────────────────────────────────────────────────

  static const _dist = Distance();

  /// Çizilen yol üzerinde, her durağa kadar olan mesafe (metre). Durak yola en
  /// yakın noktasına oturtulur; arama hep ileri doğru gider ki yol kendi
  /// üstünden geçse de sıra bozulmasın. Yol yoksa boş liste döner.
  List<double> _alongRoute(List<Map<String, dynamic>> stops) {
    final pts = <LatLng>[for (final p in widget.polylines) ...p.points];
    if (pts.length < 2 || stops.isEmpty) return const [];
    final cum = List<double>.filled(pts.length, 0);
    for (var i = 1; i < pts.length; i++) {
      cum[i] = cum[i - 1] + _dist.as(LengthUnit.Meter, pts[i - 1], pts[i]);
    }
    final out = <double>[];
    var from = 0;
    for (final s in stops) {
      final target = LatLng(
        (s['latitude'] as num).toDouble(),
        (s['longitude'] as num).toDouble(),
      );
      var best = from;
      var bestD = double.infinity;
      for (var i = from; i < pts.length; i++) {
        final dLat = pts[i].latitude - target.latitude;
        final dLng = pts[i].longitude - target.longitude;
        final d = dLat * dLat + dLng * dLng;
        if (d < bestD) {
          bestD = d;
          best = i;
        }
      }
      out.add(cum[best]);
      from = best;
    }
    return out;
  }

  String _km(double meters) {
    if (meters < 950) return '${(meters / 50).round() * 50} m';
    return '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
  }

  /// Kaba süre: yürüyerek saatte 4,5 km, araçla şehir içinde saatte 30 km.
  String _duration(double meters) {
    final minutes =
        (meters / 1000 / (widget.isWalking ? 4.5 : 30) * 60).round();
    if (minutes < 1) return '1 dk';
    if (minutes < 60) return '$minutes dk';
    final h = minutes ~/ 60, m = minutes % 60;
    return m == 0 ? '$h sa' : '$h sa $m dk';
  }

  /// Rotanın Google Haritalar yol tarifi bağlantısı. Başlangıç verilmez;
  /// Haritalar, açan kişinin o anki konumundan başlatır.
  Uri _mapsUri(List<Map<String, dynamic>> stops) {
    String ll(Map<String, dynamic> c) =>
        '${(c['latitude'] as num).toDouble()},${(c['longitude'] as num).toDouble()}';
    final mid = stops.sublist(0, stops.length - 1);
    return Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': ll(stops.last),
      if (mid.isNotEmpty) 'waypoints': mid.take(9).map(ll).join('|'),
      'travelmode': widget.isWalking ? 'walking' : 'driving',
    });
  }

  /// Rotayı Google Haritalar bağlantısı olarak paylaşır.
  Future<void> _shareRoute(List<Map<String, dynamic>> stops) async {
    if (stops.isEmpty) return;
    HapticFeedback.selectionClick();
    await Share.share(
      '${routeDisplayName(widget.routeName)} · ${stops.length} durak\n'
      '${_mapsUri(stops)}',
      subject: routeDisplayName(widget.routeName),
    );
  }

  // ── Yol tarifi ─────────────────────────────────────────────────────────────

  /// Rotayı Google Haritalar'da açar. Başlangıç verilmez; Haritalar kullanıcının
  /// o anki konumundan başlatır. Haritalar en fazla 9 ara durak kabul eder.
  Future<void> _startNavigation(List<Map<String, dynamic>> stops) async {
    if (stops.isEmpty) return;
    HapticFeedback.mediumImpact();
    final trimmed = stops.length - 1 > 9;
    final uri = _mapsUri(stops);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication)
        .catchError((_) => false);
    if (!mounted) return;
    if (!ok) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Google Haritalar açılamadı')));
    } else if (trimmed) {
      messenger.showSnackBar(const SnackBar(
          content: Text(
              'Google Haritalar en fazla 10 durak alıyor; ilk 9 durak ve son durak gönderildi')));
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final screenH = MediaQuery.of(context).size.height;

    final filteredCoords = widget.orderedCoords
        .where((loc) => loc['latitude'] != null && loc['longitude'] != null)
        .toList();
    final stops = filteredCoords
        .where((loc) => loc['is_current_location'] != true)
        .toList();

    final along = _alongRoute(filteredCoords);
    final total = along.isEmpty ? null : along.last;
    final facts = [
      '${stops.length} durak',
      if (total != null && total > 0) _km(total),
      if (total != null && total > 0) 'yaklaşık ${_duration(total)}',
    ].join(' · ');

    final nick = widget.creatorNickname;
    final hasNick = nick != null && nick.isNotEmpty;

    return Align(
      alignment: Alignment.bottomCenter,
      child: AnimatedBuilder(
        animation: _heightFactor,
        builder: (_, child) {
          // Kapalı halde başlık (ad + özet satırı) her zaman sığmalı.
          final double minH = MediaQuery.textScalerOf(context).scale(96) +
              MediaQuery.paddingOf(context).bottom;
          final double h = screenH * _heightFactor.value;
          return SizedBox(height: h < minH ? minH : h, child: child);
        },
        child: Container(
          decoration: const BoxDecoration(
            color: _cardColor,
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            boxShadow: [
              BoxShadow(
                color: Color(0x1A000000),
                blurRadius: 24,
                offset: Offset(0, -6),
              ),
            ],
          ),
          child: Column(
            children: [
              // ── Tutamaç + başlık: buradan sürüklenir ─────────────────────
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragUpdate: _onDragUpdate,
                onVerticalDragEnd: _onDragEnd,
                onTap: () => _snapTo(
                  _currentFactor >= (_snapExpanded + _snapCollapsed) / 2
                      ? _snapCollapsed
                      : _snapExpanded,
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 10),
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD9DDE2),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 0, 14, 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  routeDisplayName(widget.routeName),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    color: _textPrimary,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  facts,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFF6E6E6E),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          _LikeButton(
                            isLiked: _isLiked,
                            likeCount: _likeCount,
                            loading: _likeLoading,
                            onTap: _toggleLike,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Kapalı halde yalnızca başlık görünür; gerisi yer açılınca
              // çizilir ki taşma olmasın.
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    if (box.maxHeight < 150) return const SizedBox.shrink();
                    return Column(
                      children: [
                        // ── Oluşturan + yürü/araç ────────────────────────────────────
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 0, 14, 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    if (hasNick &&
                                        widget.onCreatorTap != null) {
                                      widget.onCreatorTap!(nick);
                                    }
                                  },
                                  child: Row(
                                    children: [
                                      _CreatorAvatar(url: widget.creatorPfpUrl),
                                      if (hasNick) ...[
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            nick,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: _textPrimary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                              _ModeSwitch(
                                isWalking: widget.isWalking,
                                onToggle: widget.onToggleMode,
                              ),
                            ],
                          ),
                        ),

                        // ── Başla ────────────────────────────────────────────────────
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                          child: SizedBox(
                            height: 48,
                            child: Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: stops.isEmpty
                                        ? null
                                        : () => _startNavigation(stops),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: _teal,
                                      minimumSize: const Size.fromHeight(48),
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12)),
                                    ),
                                    icon: const Icon(Icons.navigation_rounded,
                                        size: 18),
                                    label: const Text(
                                      'Yol tarifini başlat',
                                      style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                OutlinedButton.icon(
                                  onPressed: stops.isEmpty
                                      ? null
                                      : () => _shareRoute(stops),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: _textPrimary,
                                    minimumSize: const Size(0, 48),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14),
                                    side: const BorderSide(
                                        color: Color(0xFFD9DDE2)),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                  ),
                                  icon: const Icon(Icons.ios_share_rounded,
                                      size: 18),
                                  label: const Text(
                                    'Paylaş',
                                    style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        Container(height: 1, color: _border),

                        // ── Duraklar ─────────────────────────────────────────────────
                        Expanded(
                          child: filteredCoords.isEmpty
                              ? _buildEmpty()
                              : ListView.builder(
                                  padding: EdgeInsets.only(
                                      top: 6,
                                      bottom: 12 +
                                          MediaQuery.paddingOf(context).bottom),
                                  itemCount: filteredCoords.length,
                                  itemBuilder: (context, index) {
                                    final location = filteredCoords[index];
                                    final isCurrent =
                                        location['is_current_location'] == true;
                                    final number = filteredCoords
                                        .take(index + 1)
                                        .where((l) =>
                                            l['is_current_location'] != true)
                                        .length;
                                    final leg =
                                        (index > 0 && along.length > index)
                                            ? along[index] - along[index - 1]
                                            : null;
                                    final raw =
                                        (location['name'] as String?)?.trim();
                                    final name = (raw == null ||
                                            raw.isEmpty ||
                                            raw.toLowerCase() ==
                                                'custom selected location')
                                        ? 'Seçilen konum'
                                        : raw;
                                    return _StopRow(
                                      number: isCurrent ? null : number,
                                      name: isCurrent ? 'Bulunduğun yer' : name,
                                      detail: isCurrent
                                          ? 'Başlangıç'
                                          : (leg != null && leg > 0
                                              ? '${index == 1 && filteredCoords.first['is_current_location'] == true ? 'Senden' : 'Öncekinden'} ${_km(leg)} · ${_duration(leg)}'
                                              : null),
                                      imageUrl:
                                          location['imageUrl'] as String? ?? '',
                                      isFirst: index == 0,
                                      isLast:
                                          index == filteredCoords.length - 1,
                                      onTap: () {
                                        _snapTo(_snapCollapsed);
                                        widget.onCoordTapped(location);
                                      },
                                    );
                                  },
                                ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: _tealPale,
              shape: BoxShape.circle,
              border: Border.all(color: _tealMid, width: 1.5),
            ),
            child: const Icon(Icons.route_outlined, color: _teal, size: 24),
          ),
          const SizedBox(height: 12),
          const Text(
            'Durak bulunamadı',
            style: TextStyle(
                fontSize: 14, color: _textMuted, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

// ─── Creator Avatar ───────────────────────────────────────────────────────────

class _CreatorAvatar extends StatelessWidget {
  final String? url;
  const _CreatorAvatar({this.url});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: _tealMid, width: 1.5),
      ),
      child: ClipOval(
        child: (url != null && url!.isNotEmpty)
            ? CachedNetworkImage(
                imageUrl: url!,
                fit: BoxFit.cover,
                placeholder: (_, __) => _placeholder(),
                errorWidget: (_, __, ___) => _placeholder(),
              )
            : _placeholder(),
      ),
    );
  }

  Widget _placeholder() => Container(
        color: _tealPale,
        child: const Icon(Icons.person_rounded, color: _teal, size: 18),
      );
}

// ─── Like Button ──────────────────────────────────────────────────────────────

class _LikeButton extends StatefulWidget {
  final bool isLiked;
  final int likeCount;
  final bool loading;
  final VoidCallback onTap;

  const _LikeButton({
    required this.isLiked,
    required this.likeCount,
    required this.loading,
    required this.onTap,
  });

  @override
  State<_LikeButton> createState() => _LikeButtonState();
}

class _LikeButtonState extends State<_LikeButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounce;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _bounce = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
    );
    _scale = Tween<double>(begin: 1.0, end: 1.3)
        .chain(CurveTween(curve: Curves.elasticOut))
        .animate(_bounce);
  }

  @override
  void didUpdateWidget(_LikeButton old) {
    super.didUpdateWidget(old);
    if (old.isLiked != widget.isLiked) {
      _bounce.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _bounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.isLiked ? const Color(0xFFE53E3E) : _textMuted;

    return GestureDetector(
      onTap: widget.loading ? null : widget.onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: widget.isLiked ? const Color(0xFFFFEBEB) : _bgColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: widget.isLiked
                ? const Color(0xFFE53E3E).withOpacity(0.3)
                : _border,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _scale,
              builder: (_, child) =>
                  Transform.scale(scale: _scale.value, child: child),
              child: widget.loading
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.5,
                        color: color,
                      ),
                    )
                  : Icon(
                      widget.isLiked
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: color,
                      size: 16,
                    ),
            ),
            if (widget.likeCount > 0) ...[
              const SizedBox(width: 5),
              Text(
                '${widget.likeCount}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Yürü / araç ──────────────────────────────────────────────────────────────

class _ModeSwitch extends StatelessWidget {
  final bool isWalking;
  final VoidCallback onToggle;

  const _ModeSwitch({required this.isWalking, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    Widget seg(IconData icon, String label, bool on) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: on
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onToggle();
                },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: on ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              boxShadow: on
                  ? const [
                      BoxShadow(
                          color: Color(0x14000000),
                          blurRadius: 4,
                          offset: Offset(0, 1))
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: on ? _teal : _textMuted),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: on ? _textPrimary : _textMuted,
                  ),
                ),
              ],
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: _bgColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg(Icons.directions_walk_rounded, 'Yürüyerek', isWalking),
          seg(Icons.directions_car_rounded, 'Araçla', !isWalking),
        ],
      ),
    );
  }
}

// ─── Durak satırı ─────────────────────────────────────────────────────────────

/// Soldaki numaralar dikey bir çizgiyle birbirine bağlanır; satır, durağın
/// sırasını, adını ve bir önceki duraktan uzaklığını gösterir.
class _StopRow extends StatelessWidget {
  /// Başlangıç (kullanıcının konumu) satırında null.
  final int? number;
  final String name;
  final String? detail;
  final String imageUrl;
  final bool isFirst;
  final bool isLast;
  final VoidCallback onTap;

  const _StopRow({
    required this.number,
    required this.name,
    required this.detail,
    required this.imageUrl,
    required this.isFirst,
    required this.isLast,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const line = Color(0xFF9ED9CF);
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 68,
        child: Row(
          children: [
            SizedBox(
              width: 58,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    top: isFirst ? 34 : 0,
                    bottom: isLast ? 34 : 0,
                    child: Container(width: 2, color: line),
                  ),
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: number == null ? Colors.white : _teal,
                      shape: BoxShape.circle,
                      border: Border.all(color: _teal, width: 2),
                    ),
                    child: number == null
                        ? const Icon(Icons.my_location_rounded,
                            size: 14, color: _teal)
                        : Text(
                            '$number',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                ],
              ),
            ),
            if (number != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: imageUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: imageUrl,
                        width: 48,
                        height: 48,
                        memCacheWidth: 160,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => _thumbFallback(),
                        errorWidget: (_, __, ___) => _thumbFallback(),
                      )
                    : _thumbFallback(),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _textPrimary,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (detail != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      detail!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12.5, color: Color(0xFF7A7A7A)),
                    ),
                  ],
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(left: 6, right: 14),
              child: Icon(Icons.chevron_right_rounded,
                  size: 20, color: Color(0xFFBDBDBD)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _thumbFallback() => Container(
        width: 48,
        height: 48,
        color: _tealPale,
        child: const Icon(Icons.place_rounded, color: _teal, size: 20),
      );
}
