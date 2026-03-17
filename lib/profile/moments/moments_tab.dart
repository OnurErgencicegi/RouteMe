// lib/profile/moments/moments_tab.dart

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/activity_card_optimized.dart';
import 'package:routeappyeni/map+directions/map/map.dart';

class MomentsTab extends StatelessWidget {
  final List<ActivityModel> moments;

  // Opsiyonel — _MomentDetailScreen zaten kendi navigate eder.
  // profile.dart gibi dışarıdan callback geçmek isteyen caller'lar için korundu.
  final void Function(ActivityModel activity)? onPlaceTap;

  const MomentsTab({
    super.key,
    required this.moments,
    this.onPlaceTap,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final int optimizedCacheWidth = (screenWidth / 3 * 2.5).toInt();

    final List<ActivityModel> photoMoments =
        moments.where((m) => m.postImage.isNotEmpty).toList();

    if (photoMoments.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.photo_library, size: 50, color: Colors.grey),
            SizedBox(height: 10),
            Text("Henüz fotoğraflı bir anı paylaşılmadı."),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(2),
      itemCount: photoMoments.length,
      cacheExtent: 500,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
        childAspectRatio: 1.0,
      ),
      itemBuilder: (context, index) {
        final activity = photoMoments[index];

        return InkWell(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _MomentDetailScreen(
                  initialIndex: index,
                  moments: photoMoments,
                  onPlaceTap: onPlaceTap,
                ),
              ),
            );
          },
          child: Container(
            color: Colors.grey[200],
            child: CachedNetworkImage(
              imageUrl: activity.postImage,
              memCacheWidth: optimizedCacheWidth,
              fit: BoxFit.cover,
              placeholder: (context, url) => Container(color: Colors.grey[300]),
              errorWidget: (context, url, error) => Container(
                color: Colors.grey[300],
                child: const Icon(Icons.broken_image, color: Colors.grey),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── Detay ekranı ──────────────────────────────────────────────────────────────

class _MomentDetailScreen extends StatefulWidget {
  final int initialIndex;
  final List<ActivityModel> moments;
  final void Function(ActivityModel activity)? onPlaceTap;

  const _MomentDetailScreen({
    required this.initialIndex,
    required this.moments,
    this.onPlaceTap,
  });

  @override
  State<_MomentDetailScreen> createState() => _MomentDetailScreenState();
}

class _MomentDetailScreenState extends State<_MomentDetailScreen> {
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    // PageController ile her kart tam sayfa → her zaman doğru konuma atlar.
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _navigateToPlace(ActivityModel activity) {
    // Dışarıdan callback geldiyse onu kullan, yoksa kendi MapScreen navigate'i.
    if (widget.onPlaceTap != null) {
      widget.onPlaceTap!(activity);
      return;
    }

    final coordId = activity.coordId ?? 0;
    if (coordId == 0 ||
        activity.latitude == null ||
        activity.longitude == null) {
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MapScreen(
          singleCoordData: {
            'id': coordId,
            'name': activity.placeName,
            'latitude': activity.latitude!,
            'longitude': activity.longitude!,
            'imageUrl': activity.placeImageUrl,
            'type_id': activity.typeId,
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Anılar"),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0.5,
      ),
      body: PageView.builder(
        controller: _pageController,
        scrollDirection: Axis.vertical,
        itemCount: widget.moments.length,
        itemBuilder: (context, index) {
          final activity = widget.moments[index];

          return SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 16),
            child: ActivityCardOptimized(
              activity: activity,
              onUserTap: () {},
              onPlaceTap: _navigateToPlace,
            ),
          );
        },
      ),
    );
  }
}
