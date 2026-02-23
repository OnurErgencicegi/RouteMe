import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

// 🔥 SİLİNDİ: import 'package:routeappyeni/profile/moments/moments_model.dart';

// ActivityModel ve ActivityCard importları
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/activity_card_optimized.dart';

// UserSession importu (İhtiyaç duyulursa diye bırakıldı, ancak modelden veri geldiği için zorunlu değil)

class MomentsTab extends StatelessWidget {
  // TİP DEĞİŞTİ: List<MomentModel> -> List<ActivityModel>
  final List<ActivityModel> moments;

  const MomentsTab({
    super.key,
    required this.moments,
  });

  @override
  Widget build(BuildContext context) {
    // Ekran genişliği
    final screenWidth = MediaQuery.of(context).size.width;
    // Cache optimizasyonu (3 sütun, 2.5x piksel yoğunluğu)
    final int optimizedCacheWidth = (screenWidth / 3 * 2.5).toInt();

    // Sadece fotoğrafı olanları filtrele (ActivityModel üzerinden)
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
        final imageUrl = activity.postImage;

        return InkWell(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _MomentDetailScreen(
                  initialIndex: index,
                  moments: photoMoments,
                ),
              ),
            );
          },
          child: Container(
            color: Colors.grey[200],
            child: CachedNetworkImage(
              imageUrl: imageUrl,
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

class _MomentDetailScreen extends StatefulWidget {
  final int initialIndex;
  // TİP DEĞİŞTİ: List<ActivityModel>
  final List<ActivityModel> moments;

  const _MomentDetailScreen({
    required this.initialIndex,
    required this.moments,
  });

  @override
  State<_MomentDetailScreen> createState() => _MomentDetailScreenState();
}

class _MomentDetailScreenState extends State<_MomentDetailScreen> {
  late ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();

    // İlk açılışta tıklanan fotoğrafa kaydır
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.initialIndex > 0 && _scrollController.hasClients) {
        // Basit bir hesaplama ile yaklaşık konuma git
        const double estimatedItemHeight = 550.0;
        _scrollController.jumpTo(widget.initialIndex * estimatedItemHeight);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Session'dan veri çekme işlemi opsiyoneldir.
    // Veriler ActivityModel içinde zaten parse edildiği için burada tekrar
    // UserSession kullanmak zorunda değilsin, ancak özel bir durum varsa tutabilirsin.

    return Scaffold(
      appBar: AppBar(
        title: const Text("Anılar"),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0.5,
      ),
      body: ListView.separated(
        controller: _scrollController,
        padding: const EdgeInsets.only(bottom: 50),
        cacheExtent: 1500,
        itemCount: widget.moments.length,
        separatorBuilder: (_, __) =>
            const Divider(height: 30, thickness: 10, color: Colors.black12),
        itemBuilder: (context, index) {
          final activity = widget.moments[index];

          // 🔥 OPTİMİZASYON: Uzun manuel dönüşüm kodu SİLİNDİ.
          // Artık elimizdeki nesne zaten ActivityModel.
          // Direkt olarak karta veriyoruz.

          return ActivityCardOptimized(
            activity: activity,
            onUserTap: () {
              // Profil detayına gitme veya boş bırakma
            },
          );
        },
      ),
    );
  }
}
