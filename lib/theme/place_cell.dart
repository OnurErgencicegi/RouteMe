// 📁 lib/theme/place_cell.dart
//
// Teal bilgi hücresi: mekân panelindeki "Topluluk Bilgisi" hücresinin ortak
// hali. Teal geçişli zemin, arkada çok soluk duran görsel, solda küçük görsel
// (yoksa ikon), ortada içerik, sağda ok. Vikipedi önizlemesi ve rota durakları
// aynı hücreyi kullanır.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

class TealInfoCell extends StatelessWidget {
  /// Solda ve arkada soluk görünen görsel; boşsa [fallbackIcon] çizilir.
  final String imageUrl;
  final IconData fallbackIcon;
  final double thumbSize;

  /// Küçük görselin sol üst köşesine binen işaret (ör. durak numarası).
  final Widget? badge;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  const TealInfoCell({
    super.key,
    required this.imageUrl,
    required this.child,
    this.fallbackIcon = Icons.place_rounded,
    this.thumbSize = 62,
    this.badge,
    this.onTap,
    this.padding = const EdgeInsets.fromLTRB(14, 12, 14, 12),
  });

  static const _teal = Color(0xFF2BAE9A);
  static const _tealDark = Color(0xFF1E8C7E);

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl.isNotEmpty;
    final fallback = Container(
      width: thumbSize,
      height: thumbSize,
      color: Colors.white.withOpacity(0.2),
      child: Icon(fallbackIcon, color: Colors.white, size: thumbSize * 0.42),
    );

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [_tealDark, _teal],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: _teal.withOpacity(0.28),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(
            children: [
              if (hasImage)
                Positioned.fill(
                  child: Opacity(
                    opacity: 0.18,
                    child: CachedNetworkImage(
                      imageUrl: imageUrl,
                      fit: BoxFit.cover,
                      memCacheWidth: 500,
                      errorWidget: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              Padding(
                padding: padding,
                child: Row(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: hasImage
                              ? CachedNetworkImage(
                                  imageUrl: imageUrl,
                                  width: thumbSize,
                                  height: thumbSize,
                                  memCacheWidth: 200,
                                  fit: BoxFit.cover,
                                  placeholder: (_, __) => fallback,
                                  errorWidget: (_, __, ___) => fallback,
                                )
                              : fallback,
                        ),
                        if (badge != null)
                          Positioned(left: -6, top: -6, child: badge!),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: child),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.arrow_forward_ios_rounded,
                          color: Colors.white, size: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hücrenin üstündeki küçük etiket ("Vikipedi", "Topluluk Bilgisi" gibi).
class TealInfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const TealInfoChip({super.key, required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.22),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
