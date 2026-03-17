import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

// Bu dart dosyası, orderedCoords listesini alır ve bunu kaydırılabilir bir görünümde gösterir.
// Bu işlem play_route fonksiyonunda çalışır, profile.dart içinde rotaya tıklandığında çalışır.
// Tıklanınca onCoordTapped callback'i tetiklenir → parent (MapScreen) davranışı belirler:
//   - is_current_location == true  → slider açılmaz, kamera o konuma taşınır
//   - diğer coord'lar              → SliderWidget açılır

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFF3EC9B4);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF7F5F2);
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

  /// Parent (MapScreen) bu callback ile coord verilerini alır ve davranışı belirler.
  /// is_current_location == true olan entry için kamera taşınır, slider açılmaz.
  final void Function(Map<String, dynamic> coord) onCoordTapped;

  const RouteLister({
    super.key,
    required this.orderedCoords,
    required this.onCoordTapped,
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
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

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

  @override
  Widget build(BuildContext context) {
    final screenH = MediaQuery.of(context).size.height;

    // is_current_location entry'si dahil tüm geçerli coord'lar gösterilir.
    // Eski -1 magic number filtresi kaldırıldı; artık is_current_location flag'i yönetiyor.
    final filteredCoords = widget.orderedCoords
        .where((loc) => loc['latitude'] != null && loc['longitude'] != null)
        .toList();

    // Sayaçta mevcut konum gösterilmez
    final nonCurrentCount = filteredCoords
        .where((loc) => loc['is_current_location'] != true)
        .length;

    return Align(
      alignment: Alignment.bottomCenter,
      child: AnimatedBuilder(
        animation: _heightFactor,
        builder: (_, child) => SizedBox(
          height: screenH * _heightFactor.value,
          child: child,
        ),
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
              // ── Drag handle ────────────────────────────────────────────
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

              // ── Header ─────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                child: Row(
                  children: [
                    Container(
                      width: 3,
                      height: 26,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [_teal, _tealLight],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'Rota Durakları',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _textPrimary,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _tealPale,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _tealMid, width: 1),
                      ),
                      child: Text(
                        '$nonCurrentCount',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _teal,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              Container(height: 1, color: _border),

              // ── List ───────────────────────────────────────────────────
              Expanded(
                child: filteredCoords.isEmpty
                    ? _buildEmpty()
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: filteredCoords.length,
                        separatorBuilder: (_, __) => const Divider(
                            height: 1, indent: 62, color: _border),
                        itemBuilder: (context, index) {
                          final location = filteredCoords[index];
                          final isCurrentLocation =
                              location['is_current_location'] == true;

                          // Mevcut konum → özel widget
                          if (isCurrentLocation) {
                            return _CurrentLocationRow(
                              onTap: () {
                                _snapTo(_snapCollapsed);
                                widget.onCoordTapped(location);
                              },
                            );
                          }

                          // Normal coord — mevcut konum satırını indekse saymadan renk al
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
              // Nabız animasyonlu ikon yerine sabit — animasyon gerekirse
              // AnimatedBuilder + CurvedAnimation eklenebilir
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
