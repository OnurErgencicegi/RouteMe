// lib/profile/routes/route_progress_card.dart
//
// Profil → Rotalar: kapak fotoğraflı rota kartı ve üstteki özet şeridi.
// Veri profil yanıtındaki rota özetinden gelir (stop_count, visited_count,
// stops_visited, stop_photos, next_stop). İlerleme, sayfaya bakan kullanıcının
// uğradığı duraklara göredir.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFF3EC9B4);
const _tealPale = Color(0xFFEAF7F5);
const _textPrimary = Color(0xFF12201E);
const _textMuted = Color(0xFF7C8884);
const _likeRed = Color(0xFFFF4757);

/// Rota özetini taşıyan sözlükten okunan değerler.
class RouteSummary {
  final int stopCount;
  final int visitedCount;

  /// Durak sırasıyla: uğrandı mı.
  final List<bool> stopsVisited;

  /// Durak sırasıyla fotoğraf adresi; fotoğrafı olmayan durak boş metindir.
  final List<String> stopPhotos;

  /// Henüz uğranmamış ilk durağın adı; bilinmiyorsa boş.
  final String nextStop;

  const RouteSummary({
    required this.stopCount,
    required this.visitedCount,
    required this.stopsVisited,
    required this.stopPhotos,
    required this.nextStop,
  });

  bool get isDone => stopCount > 0 && visitedCount >= stopCount;
  bool get isStarted => visitedCount > 0;

  bool visitedAt(int i) =>
      i < stopsVisited.length ? stopsVisited[i] : i < visitedCount;
  String photoAt(int i) => i < stopPhotos.length ? stopPhotos[i] : '';

  /// Kapak: sıradaki durağın fotoğrafı, yoksa fotoğrafı olan ilk durak.
  String get cover {
    for (int i = 0; i < stopCount; i++) {
      if (!visitedAt(i) && photoAt(i).isNotEmpty) return photoAt(i);
    }
    for (final p in stopPhotos) {
      if (p.isNotEmpty) return p;
    }
    return '';
  }

  /// Özet yoksa (sunucu eski sürümse ya da rotada yer yoksa) null döner.
  static RouteSummary? of(Map<String, dynamic> route) {
    final sc = route['stop_count'];
    if (sc is! num || sc <= 0) return null;
    final vc = route['visited_count'];
    return RouteSummary(
      stopCount: sc.toInt(),
      visitedCount: vc is num ? vc.toInt().clamp(0, sc.toInt()) : 0,
      stopsVisited: (route['stops_visited'] as List? ?? const [])
          .map((e) => e == true)
          .toList(),
      stopPhotos: (route['stop_photos'] as List? ?? const [])
          .map((e) => '${e ?? ''}'.trim())
          .toList(),
      nextStop: '${route['next_stop'] ?? ''}'.trim(),
    );
  }
}

// ─── Özet şeridi ──────────────────────────────────────────────────────────────

class RoutesSummaryStrip extends StatelessWidget {
  final List<Map<String, dynamic>> routes;
  const RoutesSummaryStrip({super.key, required this.routes});

  @override
  Widget build(BuildContext context) {
    int done = 0, going = 0, known = 0;
    for (final r in routes) {
      final s = RouteSummary.of(r);
      if (s == null) continue;
      known++;
      if (s.isDone) {
        done++;
      } else if (s.isStarted) {
        going++;
      }
    }
    if (known == 0) return const SizedBox.shrink();

    Widget cell(int n, String label, {bool last = false}) => Expanded(
          child: Container(
            decoration: BoxDecoration(
              border: last
                  ? null
                  : const Border(
                      right: BorderSide(color: Color(0xFFEEF1F0), width: 1)),
            ),
            child: Column(
              children: [
                Text('$n',
                    style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        color: _textPrimary,
                        letterSpacing: -0.5)),
                const SizedBox(height: 1),
                Text(label,
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _textMuted)),
              ],
            ),
          ),
        );

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2)),
        ],
      ),
      child: Row(
        children: [
          cell(routes.length, 'rota'),
          cell(done, 'tamamlandı'),
          cell(going, 'devam ediyor', last: true),
        ],
      ),
    );
  }
}

// ─── Kart ─────────────────────────────────────────────────────────────────────

class RouteProgressCard extends StatelessWidget {
  final String name;
  final RouteSummary summary;
  final bool liked;
  final int likeCount;
  final bool likeLoading;
  final VoidCallback onTap;
  final VoidCallback onLikeTap;

  const RouteProgressCard({
    super.key,
    required this.name,
    required this.summary,
    required this.liked,
    required this.likeCount,
    required this.likeLoading,
    required this.onTap,
    required this.onLikeTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = summary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.07),
                blurRadius: 12,
                offset: const Offset(0, 3)),
          ],
        ),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Cover(
                  name: name,
                  cover: s.cover,
                  done: s.isDone,
                  liked: liked,
                  likeLoading: likeLoading,
                  onLikeTap: onLikeTap,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _StopTiles(summary: s),
                      const SizedBox(height: 11),
                      _Footer(summary: s, likeCount: likeCount),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  final String name;
  final String cover;
  final bool done;
  final bool liked;
  final bool likeLoading;
  final VoidCallback onLikeTap;

  const _Cover({
    required this.name,
    required this.cover,
    required this.done,
    required this.liked,
    required this.likeLoading,
    required this.onLikeTap,
  });

  @override
  Widget build(BuildContext context) {
    const fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [_teal, _tealLight],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
    );

    return SizedBox(
      height: 112,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (cover.isEmpty)
            fallback
          else
            CachedNetworkImage(
              imageUrl: cover,
              fit: BoxFit.cover,
              memCacheWidth: 900,
              fadeInDuration: const Duration(milliseconds: 150),
              placeholder: (_, __) => Container(color: _tealPale),
              errorWidget: (_, __, ___) => fallback,
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.3, 1.0],
                colors: [Color(0x0D000000), Color(0xB8000000)],
              ),
            ),
          ),
          if (done)
            Positioned(
              left: 10,
              top: 10,
              child: Container(
                padding: const EdgeInsets.fromLTRB(7, 4, 10, 4),
                decoration: BoxDecoration(
                  color: _teal,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_rounded, size: 13, color: Colors.white),
                    SizedBox(width: 3),
                    Text('Tamamlandı',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Colors.white)),
                  ],
                ),
              ),
            ),
          Positioned(
            right: 8,
            top: 8,
            child: GestureDetector(
              onTap: onLikeTap,
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: liked ? Colors.white : Colors.black.withOpacity(0.32),
                  shape: BoxShape.circle,
                ),
                child: likeLoading
                    ? Padding(
                        padding: const EdgeInsets.all(9),
                        child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: liked ? _likeRed : Colors.white),
                      )
                    : Icon(
                        liked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 18,
                        color: liked ? _likeRed : Colors.white,
                      ),
              ),
            ),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 12,
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                letterSpacing: -0.3,
                shadows: [Shadow(color: Color(0x66000000), blurRadius: 6)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Duraklar sırayla, küçük dikdörtgen fotoğraflar: uğranan renkli ve tikli,
/// kalan soluk ve numaralı. Altıdan fazla durakta ilk beşi ve "+N" gösterilir.
class _StopTiles extends StatelessWidget {
  final RouteSummary summary;
  const _StopTiles({required this.summary});

  // Soluk (gri) görünüm için doygunluğu sıfırlayan matris
  static const _grey = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final shown = s.stopCount <= 6 ? s.stopCount : 5;
    final rest = s.stopCount - shown;

    Widget tile(int i) {
      final on = s.visitedAt(i);
      final url = s.photoAt(i);
      Widget img = url.isEmpty
          ? Container(
              color: on ? _tealPale : const Color(0xFFEEF1F0),
              child: Icon(Icons.place_rounded,
                  size: 18, color: on ? _teal : const Color(0xFFB9C2BF)),
            )
          : CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              memCacheWidth: 200,
              fadeInDuration: const Duration(milliseconds: 120),
              placeholder: (_, __) => Container(color: const Color(0xFFEEF1F0)),
              errorWidget: (_, __, ___) =>
                  Container(color: const Color(0xFFEEF1F0)),
            );
      if (!on && url.isNotEmpty) {
        img = Opacity(
          opacity: 0.38,
          child: ColorFiltered(colorFilter: _grey, child: img),
        );
      }
      return ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Container(
          height: 46,
          color: const Color(0xFFEEF1F0),
          child: Stack(
            fit: StackFit.expand,
            children: [
              img,
              Positioned(
                left: 4,
                top: 4,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 17),
                  height: 17,
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: on ? _teal : Colors.white.withOpacity(0.92),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: on
                      ? const Icon(Icons.check_rounded,
                          size: 12, color: Colors.white)
                      : Text('${i + 1}',
                          style: const TextStyle(
                              fontSize: 10,
                              height: 1.0,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF5C6A66))),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        for (int i = 0; i < shown; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(child: tile(i)),
        ],
        if (rest > 0) ...[
          const SizedBox(width: 6),
          Expanded(
            child: Container(
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFEEF1F0),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Text('+$rest',
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _textMuted)),
            ),
          ),
        ],
      ],
    );
  }
}

class _Footer extends StatelessWidget {
  final RouteSummary summary;
  final int likeCount;
  const _Footer({required this.summary, required this.likeCount});

  @override
  Widget build(BuildContext context) {
    final s = summary;
    const muted = TextStyle(
        fontSize: 11.5, fontWeight: FontWeight.w700, color: _textMuted);
    const strong = TextStyle(
        fontSize: 13.5, fontWeight: FontWeight.w800, color: _textPrimary);

    final count = '${s.visitedCount}/${s.stopCount}';
    // Üst satır küçük ve soluk, alt satır asıl bilgi.
    final String top;
    final String bottom;
    if (s.isDone) {
      top = 'Tüm durakları gezdin';
      bottom = '$count durak';
    } else if (s.nextStop.isNotEmpty) {
      top = '${s.isStarted ? 'Sıradaki' : 'İlk durak'} · $count';
      bottom = s.nextStop;
    } else {
      top = s.isStarted ? 'Devam ediyor · $count' : 'Henüz başlamadın';
      bottom = s.isStarted
          ? '${s.stopCount - s.visitedCount} durak kaldı'
          : '${s.stopCount} durak';
    }

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(top,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: muted),
                  ),
                  if (likeCount > 0) ...[
                    const SizedBox(width: 8),
                    Icon(Icons.favorite_rounded,
                        size: 11, color: _likeRed.withOpacity(0.65)),
                    const SizedBox(width: 3),
                    Text('$likeCount', style: muted),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(bottom,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: strong),
            ],
          ),
        ),
        const SizedBox(width: 10),
        // Kartın tamamı dokunulabilir; bu tuş yalnızca bunu görünür kılar,
        // dokunuşu karta bırakır.
        Container(
          padding: const EdgeInsets.fromLTRB(14, 9, 8, 9),
          decoration: BoxDecoration(
            color: _teal,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: _teal.withOpacity(0.35),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Rotayı aç',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Colors.white)),
              Icon(Icons.chevron_right_rounded, size: 18, color: Colors.white),
            ],
          ),
        ),
      ],
    );
  }
}
