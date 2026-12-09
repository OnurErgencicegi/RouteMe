// 📁 lib/route_lister.dart
//
// DEĞİŞİKLİKLER:
//   • creatorPfpUrl, creatorNickname, onCreatorTap parametreleri eklendi.
//   • Header: sol = pfp + nickname (tıklanabilir), orta = rota adı, sağ = kalp butonu.

import 'package:routeappyeni/auth/guest.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFF3EC9B4);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF4F6F8);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

const _accents = [
  Color(0xFF2BAE9A),
  Color(0xFF4A9CC8),
  Color(0xFF5BA85A),
  Color(0xFFD4845A),
  Color(0xFF9B7FD4),
  Color(0xFFD4A843),
];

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
  });

  @override
  State<RouteLister> createState() => _RouteListerState();
}

class _RouteListerState extends State<RouteLister>
    with SingleTickerProviderStateMixin {
  static const double _snapExpanded = 0.55;
  static const double _snapCollapsed = 0.12;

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

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final screenH = MediaQuery.of(context).size.height;

    final filteredCoords = widget.orderedCoords
        .where((loc) => loc['latitude'] != null && loc['longitude'] != null)
        .toList();

    final nonCurrentCount = filteredCoords
        .where((loc) => loc['is_current_location'] != true)
        .length;

    return Align(
      alignment: Alignment.bottomCenter,
      child: AnimatedBuilder(
        animation: _heightFactor,
        builder: (_, child) {
          // Kapalı hal ekranın %12'si: küçük ekranda / büyük yazıda başlık
          // sığmıyordu. En az başlık + sistem gezinme çubuğu kadar yükseklik.
          final double minH = MediaQuery.textScalerOf(context).scale(84) +
              MediaQuery.paddingOf(context).bottom;
          final double h = screenH * _heightFactor.value;
          return SizedBox(height: h < minH ? minH : h, child: child);
        },
        child: Container(
          decoration: const BoxDecoration(
            color: _cardColor,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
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
              // ── Drag handle ──────────────────────────────────────────────
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragUpdate: _onDragUpdate,
                onVerticalDragEnd: _onDragEnd,
                onTap: () => _snapTo(
                  _currentFactor >= (_snapExpanded + _snapCollapsed) / 2
                      ? _snapCollapsed
                      : _snapExpanded,
                ),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: _border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),

              // ── Header: pfp+nick | rota adı | kalp ───────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // ── Sol: creator pfp + nickname ──────────────────────
                    GestureDetector(
                      onTap: () {
                        final nick = widget.creatorNickname;
                        if (nick != null &&
                            nick.isNotEmpty &&
                            widget.onCreatorTap != null) {
                          widget.onCreatorTap!(nick);
                        }
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _CreatorAvatar(url: widget.creatorPfpUrl),
                          if (widget.creatorNickname != null &&
                              widget.creatorNickname!.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 88),
                              child: Text(
                                widget.creatorNickname!,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _textPrimary,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(width: 8),

                    // ── Orta: rota adı + durak sayısı ────────────────────
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.routeName,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: _textPrimary,
                              letterSpacing: -0.4,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 3),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: _tealPale,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: _tealMid, width: 1),
                            ),
                            child: Text(
                              '$nonCurrentCount durak',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: _teal,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(width: 8),

                    // ── Sağ: kalp butonu ─────────────────────────────────
                    _LikeButton(
                      isLiked: _isLiked,
                      likeCount: _likeCount,
                      loading: _likeLoading,
                      onTap: _toggleLike,
                    ),
                  ],
                ),
              ),

              Container(height: 1, color: _border),

              // ── List ────────────────────────────────────────────────────
              Expanded(
                child: filteredCoords.isEmpty
                    ? _buildEmpty()
                    : ListView.separated(
                        padding: EdgeInsets.only(
                            top: 8,
                            bottom: 8 + MediaQuery.paddingOf(context).bottom),
                        itemCount: filteredCoords.length,
                        separatorBuilder: (_, __) => const Divider(
                            height: 1, indent: 62, color: _border),
                        itemBuilder: (context, index) {
                          final location = filteredCoords[index];
                          final isCurrentLocation =
                              location['is_current_location'] == true;

                          if (isCurrentLocation) {
                            return _CurrentLocationRow(
                              onTap: () {
                                _snapTo(_snapCollapsed);
                                widget.onCoordTapped(location);
                              },
                            );
                          }

                          final coordIndex = filteredCoords
                              .take(index)
                              .where((l) => l['is_current_location'] != true)
                              .length;
                          final accent = _accents[coordIndex % _accents.length];
                          final name =
                              location['name'] as String? ?? 'Konum Yok';
                          final imageUrl =
                              location['imageUrl'] as String? ?? '';

                          return _PlaceRow(
                            index: coordIndex,
                            name: name,
                            imageUrl: imageUrl,
                            accent: accent,
                            onTap: () {
                              _snapTo(_snapCollapsed);
                              widget.onCoordTapped(location);
                            },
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

// ─── Current Location Row ─────────────────────────────────────────────────────

class _CurrentLocationRow extends StatefulWidget {
  final VoidCallback onTap;
  const _CurrentLocationRow({required this.onTap});

  @override
  State<_CurrentLocationRow> createState() => _CurrentLocationRowState();
}

class _CurrentLocationRowState extends State<_CurrentLocationRow>
    with SingleTickerProviderStateMixin {
  late AnimationController _press;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _press = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 120));
    _scale = Tween(begin: 1.0, end: 0.97)
        .animate(CurvedAnimation(parent: _press, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _press.forward(),
      onTapUp: (_) {
        _press.reverse();
        widget.onTap();
      },
      onTapCancel: () => _press.reverse(),
      child: AnimatedBuilder(
        animation: _press,
        builder: (_, child) =>
            Transform.scale(scale: _scale.value, child: child),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: _tealPale,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _tealMid, width: 1.2),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: _teal.withOpacity(0.15),
                  shape: BoxShape.circle,
                  border:
                      Border.all(color: _teal.withOpacity(0.35), width: 1.5),
                ),
                child: const Icon(Icons.my_location_rounded,
                    color: _teal, size: 22),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mevcut Konum',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _teal,
                        letterSpacing: -0.2,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Başlangıç noktanız',
                      style: TextStyle(
                          fontSize: 11,
                          color: _textMuted,
                          fontWeight: FontWeight.w400),
                    ),
                  ],
                ),
              ),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: _teal.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: _teal.withOpacity(0.22), width: 1),
                ),
                child: const Icon(Icons.navigation_rounded,
                    color: _teal, size: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Place Row ────────────────────────────────────────────────────────────────

class _PlaceRow extends StatefulWidget {
  final int index;
  final String name;
  final String imageUrl;
  final Color accent;
  final VoidCallback onTap;

  const _PlaceRow({
    required this.index,
    required this.name,
    required this.imageUrl,
    required this.accent,
    required this.onTap,
  });

  @override
  State<_PlaceRow> createState() => _PlaceRowState();
}

class _PlaceRowState extends State<_PlaceRow>
    with SingleTickerProviderStateMixin {
  late AnimationController _press;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _press = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 120));
    _scale = Tween(begin: 1.0, end: 0.97)
        .animate(CurvedAnimation(parent: _press, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _press.forward(),
      onTapUp: (_) {
        _press.reverse();
        widget.onTap();
      },
      onTapCancel: () => _press.reverse(),
      child: AnimatedBuilder(
        animation: _press,
        builder: (_, child) =>
            Transform.scale(scale: _scale.value, child: child),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: widget.imageUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: widget.imageUrl,
                        width: 46,
                        height: 46,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => _iconBox(widget.accent),
                        errorWidget: (_, __, ___) => _iconBox(widget.accent),
                      )
                    : _iconBox(widget.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: widget.accent.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                      color: widget.accent.withOpacity(0.22), width: 1),
                ),
                child: Icon(Icons.map_outlined, color: widget.accent, size: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _iconBox(Color accent) => Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: accent.withOpacity(0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accent.withOpacity(0.22), width: 1),
        ),
        child: Icon(Icons.place_rounded, color: accent, size: 20),
      );
}
