import 'package:flutter/material.dart';
import 'package:routeappyeni/social/funciton/activity_card_module.dart';

class MomentsTab extends StatelessWidget {
  final List<Map<String, dynamic>> moments;
  final Function(int) onLikeToggle;

  const MomentsTab({
    super.key,
    required this.moments,
    required this.onLikeToggle,
  });

  @override
  Widget build(BuildContext context) {
    if (moments.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.photo_library, size: 50, color: Colors.grey),
            Text("Henüz anı paylaşılmadı.")
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(2),
      itemCount: moments.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
      ),
      itemBuilder: (context, index) {
        final moment = moments[index];
        final imageUrl = moment['postImage'] ?? moment['imageUrl'];

        return InkWell(
          onTap: () {
            // Detay sayfasına git
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => _MomentDetailScreen(
                  initialIndex: index,
                  moments: moments,
                  onLikeToggle: onLikeToggle,
                ),
              ),
            );
          },
          child: Container(
            color: Colors.grey[200],
            child: (imageUrl != null && imageUrl.toString().isNotEmpty)
                ? Image.network(imageUrl, fit: BoxFit.cover)
                : const Icon(Icons.image, color: Colors.grey),
          ),
        );
      },
    );
  }
}

// Detay ekranını bu dosyanın içinde private (_) olarak tutuyoruz.
// Böylece ana dosya kalabalıklaşmıyor.
class _MomentDetailScreen extends StatelessWidget {
  final int initialIndex;
  final List<Map<String, dynamic>> moments;
  final Function(int) onLikeToggle;

  const _MomentDetailScreen({
    required this.initialIndex,
    required this.moments,
    required this.onLikeToggle,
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
        itemCount: moments.length,
        separatorBuilder: (ctx, i) =>
            const Divider(height: 30, thickness: 10, color: Colors.black12),
        itemBuilder: (context, index) {
          return ActivityCard(
            activity: moments[index],
            onLikePressed: () => onLikeToggle(index),
            onUserTap: () {},
            onRefreshRequest: () {},
          );
        },
      ),
    );
  }
}
