// lib/profile/routes/routes_tab.dart

import 'package:routeappyeni/auth/guest.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import '../../map+directions/map/map.dart';
import 'route_progress_card.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _bgColor = Color(0xFFF4F6F8);
const _cardColor = Color(0xFFFFFFFF);
const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFF3EC9B4);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);
const _border = Color(0xFFEDEBE6);
const _likeRed = Color(0xFFFF4757);
const _likePale = Color(0xFFFFF0F1);

const _accents = [
  Color(0xFF2BAE9A),
  Color(0xFF4A9CC8),
  Color(0xFF5BA85A),
  Color(0xFFD4845A),
  Color(0xFF9B7FD4),
  Color(0xFFD4A843),
];

// ─── RoutesTab ────────────────────────────────────────────────────────────────

class RoutesTab extends StatefulWidget {
  final List<Map<String, dynamic>> routes;
  final bool isOwnProfile;
  final String? profileUserId;
  const RoutesTab(
      {super.key,
      required this.routes,
      this.isOwnProfile = true,
      this.profileUserId});
  @override
  State<RoutesTab> createState() => _RoutesTabState();
}

class _RoutesTabState extends State<RoutesTab> with TickerProviderStateMixin {
  late final TabController _tabController;
  final ApiProvider _api = ApiProvider();

  // ── Stagger animasyonu ────────────────────────────────────────────────────
  late AnimationController _stagger;
  final List<Animation<double>> _cardAnims = [];

  // ── Like state ────────────────────────────────────────────────────────────
  final Map<int, bool> _likedMap = {};
  final Map<int, int> _likeCountMap = {};
  final Set<int> _loadingSet = {};

  // ── Liked Routes ──────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _likedRoutes = [];
  bool _likedLoading = false;
  bool _likedLoaded = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
    )..addListener(_onTabChanged);
    _buildStagger();
    _loadLikeStates();
  }

  void _buildStagger() {
    final count = widget.routes.length.clamp(0, 20);
    _stagger = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 500 + count * 60),
    );
    for (int i = 0; i < count; i++) {
      final start = (i * 0.07).clamp(0.0, 0.65);
      final end = (start + 0.35).clamp(0.0, 1.0);
      _cardAnims.add(CurvedAnimation(
        parent: _stagger,
        curve: Interval(start, end, curve: Curves.easeOutCubic),
      ));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _stagger.forward());
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    _stagger.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (_tabController.index == 1 && !_likedLoaded) _loadLikedRoutes();
  }

  // ── Like işlemleri ────────────────────────────────────────────────────────

  Future<void> _loadLikeStates() async {
    final ids = widget.routes.map(_rid).where((id) => id > 0).toList();
    if (ids.isEmpty) return;
    try {
      final statuses = await _api.batchRouteLikeStatus(ids);
      if (!mounted) return;
      setState(() {
        for (final entry in statuses.entries) {
          _likedMap[entry.key] = entry.value['liked'] as bool? ?? false;
          _likeCountMap[entry.key] =
              (entry.value['like_count'] as num?)?.toInt() ?? 0;
        }
      });
    } catch (_) {}
  }

  Future<void> _loadLikedRoutes() async {
    if (_likedLoading) return;
    setState(() => _likedLoading = true);
    try {
      final data = widget.isOwnProfile
          ? await _api.fetchLikedRoutes(limit: 50)
          : await _api.fetchUserLikedRoutes(widget.profileUserId!, limit: 50);

      final likedIds = <int>{};
      final newCounts = <int, int>{};
      for (final r in data) {
        final id = (r['route_id'] as num?)?.toInt() ?? 0;
        if (id > 0) {
          likedIds.add(id);
          newCounts[id] = (r['like_count'] as num?)?.toInt() ?? 0;
        }
      }

      setState(() async {
        _likedRoutes = data;
        _likedLoaded = true;
        _likedLoading = false;

        // My Routes kalpleriyle senkronize et
        for (final r in _likedRoutes) {
          final id = (r['route_id'] as num?)?.toInt() ?? 0;
          if (id > 0) {
            _likeCountMap[id] = (r['like_count'] as num?)?.toInt() ?? 0;
          }
        }

// Sadece own profile'da kalp senkronizasyonu yap
        if (widget.isOwnProfile) {
          for (final id in likedIds) {
            _likedMap[id] = true;
          }
          for (final r in widget.routes) {
            final id = _rid(r);
            if (id > 0 && !likedIds.contains(id)) {
              _likedMap[id] = false;
            }
          }
        } else {
          // Başkasının profilinde — current user'ın beğeni durumunu batch'le çek
          final allIds = likedIds.toList();
          if (allIds.isNotEmpty) {
            final statuses = await _api.batchRouteLikeStatus(allIds);
            for (final entry in statuses.entries) {
              _likedMap[entry.key] = entry.value['liked'] as bool? ?? false;
            }
          }
        }
      });
    } catch (e) {
      if (mounted) setState(() => _likedLoading = false);
    }
  }

  Future<void> _toggleLike(int routeId) async {
    if (!requireAccount(context)) return;
    if (_loadingSet.contains(routeId)) return;
    setState(() => _loadingSet.add(routeId));
    try {
      final result = await _api.toggleRouteLike(routeId);
      if (!mounted) return;
      if (result != null) {
        final nowLiked = result['liked'] as bool? ?? false;
        setState(() {
          _likedMap[routeId] = nowLiked;
          _likeCountMap[routeId] = (result['like_count'] as num?)?.toInt() ?? 0;
        });
        if (_likedLoaded) {
          if (!nowLiked) {
            setState(() =>
                _likedRoutes.removeWhere((r) => r['route_id'] == routeId));
          } else {
            _loadLikedRoutes();
          }
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingSet.remove(routeId));
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  int _rid(Map<String, dynamic> r) {
    final v = r['route_id'] ?? r['id']; // ← 'id' fallback eklendi
    if (v == null) return 0;
    return v is int ? v : int.tryParse(v.toString()) ?? 0;
  }

  void _open(int id) {
    if (id <= 0) return;
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => MapScreen(routeId: id),
        transitionsBuilder: (_, a, __, child) =>
            FadeTransition(opacity: a, child: child),
        transitionDuration: const Duration(milliseconds: 320),
      ),
    );
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _bgColor,
      child: Column(
        children: [
          _buildHeader(),
          _buildTabBar(),
          const SizedBox(height: 4),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              physics: const NeverScrollableScrollPhysics(),
              children: [_buildMyRoutes(), _buildLikedRoutes()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 3,
                    height: 44,
                    margin: const EdgeInsets.only(top: 4),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [_teal, _tealLight],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "ROTALARIM",
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 3.2,
                          color: _teal.withOpacity(0.7),
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        "Yola çık",
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                          color: _textPrimary,
                          letterSpacing: -1.0,
                          height: 1.0,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const Spacer(),
              AnimatedBuilder(
                animation: _tabController,
                builder: (_, __) {
                  final isLiked = _tabController.index == 1;
                  final count =
                      isLiked ? _likedRoutes.length : widget.routes.length;
                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isLiked ? _likePale : _tealPale,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isLiked ? _likeRed.withOpacity(0.28) : _tealMid,
                        width: 1,
                      ),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isLiked ? _likeRed : _teal,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            height: 1,
            decoration: BoxDecoration(
              gradient:
                  LinearGradient(colors: [_tealMid, _tealMid.withOpacity(0.0)]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: AnimatedBuilder(
        animation: _tabController,
        builder: (_, __) => Container(
          height: 42,
          decoration: BoxDecoration(
            color: _bgColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _border),
          ),
          child: TabBar(
            controller: _tabController,
            indicator: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: const LinearGradient(colors: [_teal, _tealLight]),
              boxShadow: [
                BoxShadow(
                  color: _teal.withOpacity(0.28),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            indicatorSize: TabBarIndicatorSize.tab,
            dividerColor: Colors.transparent,
            labelPadding: EdgeInsets.zero,
            tabs: [
              _TabItem(
                label: 'Rotalarım',
                icon: Icons.map_rounded,
                isSelected: _tabController.index == 0,
              ),
              _TabItem(
                label: 'Beğendiklerim',
                icon: Icons.favorite_rounded,
                isSelected: _tabController.index == 1,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMyRoutes() {
    if (widget.routes.isEmpty) return _emptyState(isLiked: false);
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          sliver: SliverToBoxAdapter(
            child: RoutesSummaryStrip(routes: widget.routes),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 48),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (_, i) {
                final anim = i < _cardAnims.length
                    ? _cardAnims[i]
                    : const AlwaysStoppedAnimation(1.0);
                final r = widget.routes[i];
                final id = _rid(r);
                final summary = RouteSummary.of(r);
                return AnimatedBuilder(
                  animation: anim,
                  builder: (_, child) => Transform.translate(
                    offset: Offset(0, 28 * (1 - anim.value)),
                    child: Opacity(opacity: anim.value, child: child),
                  ),
                  // Özet geldiyse fotoğraflı kart; gelmediyse (eski sunucu,
                  // yersiz rota) sade kart.
                  child: summary != null
                      ? RouteProgressCard(
                          name: '${r['route_name'] ?? 'Adsız rota'}',
                          summary: summary,
                          liked: _likedMap[id] ?? false,
                          likeCount: _likeCountMap[id] ?? 0,
                          likeLoading: _loadingSet.contains(id),
                          onTap: () => _open(id),
                          onLikeTap: () => _toggleLike(id),
                        )
                      : _RouteCard(
                          route: r,
                          index: i,
                          liked: _likedMap[id] ?? false,
                          likeCount: _likeCountMap[id] ?? 0,
                          likeLoading: _loadingSet.contains(id),
                          onTap: () => _open(id),
                          onLikeTap: () => _toggleLike(id),
                        ),
                );
              },
              childCount: widget.routes.length,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLikedRoutes() {
    if (_likedLoading) {
      return const Center(child: CircularProgressIndicator(color: _likeRed));
    }
    if (_likedLoaded && _likedRoutes.isEmpty) {
      return _emptyState(isLiked: true);
    }
    if (!_likedLoaded) return const SizedBox.shrink();

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 48),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (_, i) {
                final r = _likedRoutes[i];
                final id = (r['route_id'] as num?)?.toInt() ?? 0;
                return _RouteCard(
                  route: {
                    'route_id': id,
                    'route_name': r['route_name'] ?? 'Rota $id',
                    'stop_count': r['stop_count'],
                  },
                  index: i,
                  liked: _likedMap[id] ?? false,
                  likeCount: (r['like_count'] as num?)?.toInt() ?? 0,
                  likeLoading: _loadingSet.contains(id),
                  onTap: () => _open(id),
                  onLikeTap: () => _toggleLike(id),
                  // accentOverride yok — numara kutusu renkli kalır,
                  // sadece kalp butonu liked=true olduğu için zaten kırmızı.
                );
              },
              childCount: _likedRoutes.length,
            ),
          ),
        ),
      ],
    );
  }

  Widget _emptyState({required bool isLiked}) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: isLiked ? _likePale : _tealPale,
              shape: BoxShape.circle,
              border: Border.all(
                color: isLiked ? _likeRed.withOpacity(0.25) : _tealMid,
                width: 1.5,
              ),
            ),
            child: Icon(
              isLiked ? Icons.favorite_border_rounded : Icons.route_outlined,
              color: isLiked ? _likeRed : _teal,
              size: 30,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            isLiked ? 'Beğenilen rota yok' : 'Henüz rota yok',
            style: const TextStyle(
              color: _textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isLiked
                ? 'Rota kartındaki kalp ikonuna\ntıklayarak beğenebilirsin.'
                : 'Kaydettiğin rotalar burada görünecek',
            textAlign: TextAlign.center,
            style:
                const TextStyle(color: _textMuted, fontSize: 14, height: 1.5),
          ),
        ],
      ),
    );
  }
}

// ─── Route Card ───────────────────────────────────────────────────────────────

class _RouteCard extends StatefulWidget {
  final Map<String, dynamic> route;
  final int index;
  final bool liked;
  final int likeCount;
  final bool likeLoading;
  final VoidCallback onTap;
  final VoidCallback onLikeTap;
  final Color? accentOverride;

  const _RouteCard({
    required this.route,
    required this.index,
    required this.liked,
    required this.likeCount,
    required this.likeLoading,
    required this.onTap,
    required this.onLikeTap,
    this.accentOverride,
  });

  @override
  State<_RouteCard> createState() => _RouteCardState();
}

class _RouteCardState extends State<_RouteCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _press;
  late Animation<double> _scale;
  late Animation<double> _glow;

  Color get accent =>
      widget.accentOverride ?? _accents[widget.index % _accents.length];

  int get _seed {
    final v = widget.route['route_id'] ?? widget.route['id'];
    final id = v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    return id != 0 ? id : widget.index + 1;
  }

  @override
  void initState() {
    super.initState();
    _press = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 160));
    _scale = Tween(begin: 1.0, end: 0.968)
        .animate(CurvedAnimation(parent: _press, curve: Curves.easeOut));
    _glow = Tween(begin: 0.0, end: 1.0)
        .animate(CurvedAnimation(parent: _press, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.route['route_name'] ?? 'Adsız rota';
    final stops = widget.route['stop_count'] ?? widget.route['stops'];
    final dist = widget.route['distance'];

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      // [DEĞİŞİKLİK] AnimatedBuilder en dışa alındı — scale tüm kartı kapsar.
      // Kalp butonu Stack içinde Positioned olarak kart GestureDetector'ının
      // DIŞINA taşındı. HitTestBehavior.opaque ile pointer'ı tamamen emer,
      // kart GestureDetector'ı kalp alanına basınca artık tetiklenmez.
      child: AnimatedBuilder(
        animation: _press,
        builder: (_, child) => Transform.scale(
          scale: _scale.value,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: accent.withOpacity(0.12 * _glow.value + 0.05),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: child,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            children: [
              // ── Kart gövdesi — sağda kalp için 70px boşluk ──────────────
              GestureDetector(
                onTapDown: (_) => _press.forward(),
                onTapUp: (_) {
                  _press.reverse();
                  widget.onTap(); // sadece kart alanına basınca tetiklenir
                },
                onTapCancel: () => _press.reverse(),
                child: Container(
                  color: _cardColor,
                  // sağ padding: kalp butonunun üzerine binmemesi için 70px
                  padding: const EdgeInsets.fromLTRB(20, 18, 70, 18),
                  child: Row(
                    children: [
                      // Numara kutusu
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: accent.withOpacity(0.09),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                              color: accent.withOpacity(0.20), width: 1),
                        ),
                        // Rotanın küçük çizimi. Gerçek güzergâh değil: şekil
                        // rota numarasından üretilir (aynı rota hep aynı şekil),
                        // nokta sayısı durak sayısıdır.
                        child: CustomPaint(
                          painter: _RouteGlyphPainter(
                            seed: _seed,
                            stops: stops is num ? stops.toInt() : 4,
                            color: accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),

                      // Ad + chip'ler
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                color: _textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 7),
                            Row(
                              children: [
                                if (stops != null) ...[
                                  _Chip(
                                      icon: Icons.place_outlined,
                                      label: "$stops durak"),
                                  const SizedBox(width: 10),
                                ],
                                if (dist != null)
                                  _Chip(
                                      icon: Icons.straighten_outlined,
                                      label: "$dist km")
                                else
                                  _Chip(
                                      icon: Icons.near_me_outlined,
                                      label: "Yola çık"),
                                if (widget.likeCount > 0) ...[
                                  const SizedBox(width: 10),
                                  _Chip(
                                    icon: Icons.favorite_rounded,
                                    label: '${widget.likeCount}',
                                    color: _likeRed.withOpacity(0.65),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Sol şerit
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: Container(
                  width: 3,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        accent.withOpacity(0.0),
                        accent.withOpacity(0.55),
                        accent.withOpacity(0.0),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ),

              // Sağ üst arc dekor
              Positioned(
                right: -16,
                top: -16,
                child: _Arcs(color: accent),
              ),

              // ── Kalp butonu — Stack'in SON child'ı = hit test'te öncelikli ─
              // HitTestBehavior.opaque: pointer'ı tamamen emer,
              // alttaki kart GestureDetector bu alana basınca tetiklenmez.
              Positioned(
                right: 18,
                top: 0,
                bottom: 0,
                child: Center(
                  child: GestureDetector(
                    onTap: widget.onLikeTap,
                    behavior: HitTestBehavior.opaque,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color:
                            widget.liked ? _likePale : accent.withOpacity(0.10),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: widget.liked
                              ? _likeRed.withOpacity(0.35)
                              : accent.withOpacity(0.22),
                          width: 1,
                        ),
                      ),
                      child: widget.likeLoading
                          ? Padding(
                              padding: const EdgeInsets.all(10),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: widget.liked ? _likeRed : accent,
                              ),
                            )
                          : Icon(
                              widget.liked
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              size: 20,
                              color: widget.liked ? _likeRed : accent,
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Yardımcı widget'lar ──────────────────────────────────────────────────────

class _TabItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  const _TabItem(
      {required this.label, required this.icon, required this.isSelected});

  @override
  Widget build(BuildContext context) {
    final color = isSelected ? Colors.white : _textMuted;
    return Tab(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(label,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  const _Chip({required this.icon, required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? _textMuted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 11, color: c),
        const SizedBox(width: 4),
        Text(label,
            style:
                TextStyle(fontSize: 12, color: c, fontWeight: FontWeight.w500)),
      ],
    );
  }
}

class _Arcs extends StatelessWidget {
  final Color color;
  const _Arcs({required this.color});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(72, 72), painter: _ArcsPainter(color));
}

class _ArcsPainter extends CustomPainter {
  final Color color;
  _ArcsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color.withOpacity(0.10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    for (int i = 0; i < 3; i++) {
      final r = 24.0 + i * 16.0;
      canvas.drawArc(
        Rect.fromCircle(center: Offset(size.width, 0), radius: r),
        math.pi / 2,
        math.pi,
        false,
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_ArcsPainter o) => o.color != color;
}

// ─── Rota çizimi (numara kutusunun yerine) ────────────────────────────────────

class _RouteGlyphPainter extends CustomPainter {
  final int seed;
  final int stops;
  final Color color;
  _RouteGlyphPainter(
      {required this.seed, required this.stops, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final n = stops.clamp(3, 6);
    final rnd = math.Random(seed * 7919 + 13);
    const pad = 11.0;
    final w = size.width - pad * 2, h = size.height - pad * 2;

    // Noktalar bir eksende eşit ilerler, diğerinde sağa sola savrulur.
    final vertical = rnd.nextBool();
    final flip = rnd.nextBool();
    var side = rnd.nextBool() ? 1.0 : -1.0;
    final pts = <Offset>[];
    for (int i = 0; i < n; i++) {
      final t = i / (n - 1);
      final cross = 0.5 + side * (0.22 + rnd.nextDouble() * 0.28);
      side = -side;
      final a = flip ? 1 - t : t;
      pts.add(vertical
          ? Offset(pad + cross * w, pad + a * h)
          : Offset(pad + a * w, pad + cross * h));
    }

    // Noktalardan geçen yumuşak eğri (Catmull-Rom).
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (int i = 0; i < n - 1; i++) {
      final p0 = pts[i == 0 ? 0 : i - 1], p1 = pts[i], p2 = pts[i + 1];
      final p3 = pts[i + 2 < n ? i + 2 : n - 1];
      final c1 = p1 + (p2 - p0) / 6, c2 = p2 - (p3 - p1) / 6;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withOpacity(0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );

    final fill = Paint()..color = color;
    final white = Paint()..color = Colors.white;
    for (int i = 1; i < n - 1; i++) {
      canvas.drawCircle(pts[i], 2.4, fill);
    }
    canvas.drawCircle(pts.first, 4.2, fill);
    canvas.drawCircle(pts.first, 1.8, white);
    canvas.drawCircle(pts.last, 4.2, fill);
  }

  @override
  bool shouldRepaint(_RouteGlyphPainter o) =>
      o.seed != seed || o.stops != stops || o.color != color;
}
