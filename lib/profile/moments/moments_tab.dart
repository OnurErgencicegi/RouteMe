import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/profile/moments/moments_model.dart';
import 'package:routeappyeni/social/funciton/activity_card_module.dart';

class MomentsTab extends StatelessWidget {
  final List<MomentModel> moments;

  const MomentsTab({
    super.key,
    required this.moments,
  });

  @override
  Widget build(BuildContext context) {
    if (moments.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.photo_library, size: 50, color: Colors.grey),
            Text("Henüz anı paylaşılmadı."),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(2),
      itemCount: moments.length,
      // 🔥 OPTIMIZED: Use cacheExtent to limit off-screen rendering
      cacheExtent: 500,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
      ),
      itemBuilder: (context, index) {
        final moment = moments[index];
        final imageUrl = moment.displayImage;

        return InkWell(
          onTap: () {
            // Detay ekranı açılıyor, ActivityCard kendi içinde like/yorum işini hallediyor
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _MomentDetailScreen(
                  initialIndex: index,
                  moments: moments,
                ),
              ),
            );
          },
          child: Container(
            color: Colors.grey[200],
            child: (imageUrl != null && imageUrl.isNotEmpty)
                ? CachedNetworkImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.cover,
                    // 🔥 MEMORY OPTIMIZATION: Limit image resolution for grid thumbnails
                    memCacheHeight: 300, // Grid items don't need full resolution
                    memCacheWidth: 300,
                    placeholder: (context, url) => Container(
                      color: Colors.grey[300],
                      child: const Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                    errorWidget: (context, url, error) => Container(
                      color: Colors.grey[300],
                      child: const Icon(Icons.image, color: Colors.grey),
                    ),
                  )
                : const Icon(Icons.image, color: Colors.grey),
          ),
        );
      },
    );
  }
}

class _MomentDetailScreen extends StatelessWidget {
  final int initialIndex;
  final List<MomentModel> moments;

  const _MomentDetailScreen({
    required this.initialIndex,
    required this.moments,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Moments"),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      body: ListView.separated(
        padding: const EdgeInsets.only(bottom: 50),
        // 🔥 OPTIMIZED: Limit cache extent to reduce memory usage
        cacheExtent: 1000,
        itemCount: moments.length,
        separatorBuilder: (_, __) =>
            const Divider(height: 30, thickness: 10, color: Colors.black12),
        itemBuilder: (context, index) {
          // 🔥 OPTIMIZED: Only render visible items (ListView.builder already does this)
          return ActivityCard(
            activity: moments[index].toJson(), // ActivityCard map bekliyor
            onUserTap: () {},
            onRefreshRequest: () {},
          );
        },
      ),
    );
  }
}
