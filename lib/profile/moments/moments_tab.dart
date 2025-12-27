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
    // 🔥 EKRAN GENİŞLİĞİNE GÖRE OPTİMİZASYON HESABI
    // Ekran genişliğini alıyoruz.
    final screenWidth = MediaQuery.of(context).size.width;

    // Grid'de 3 sütun var. Bir kutunun genişliği ekranın 3'te 1'i kadardır.
    // Telefonların piksel yoğunluğu (2x, 3x) olduğu için bunu 2.5 ile çarpıyoruz ki net görünsün.
    // Örn: 100px yer için 250px'lik resim çekiyoruz.
    final int optimizedCacheWidth = (screenWidth / 3 * 2.5).toInt();

    // Filtreleme: Sadece postImage'ı olanları al
    final List<MomentModel> photoMoments = moments
        .where((m) => m.postImage != null && m.postImage!.isNotEmpty)
        .toList();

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
        // Kare görünüm için 1.0. (Dikdörtgen istersen 0.8 yapabilirsin)
        childAspectRatio: 1.0,
      ),
      itemBuilder: (context, index) {
        final moment = photoMoments[index];
        final imageUrl = moment.postImage!;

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

              // 🔥 DÜZELTME: Sünmeyi (uzamayı) engelleyen altın kural:
              // Sadece genişliği sınırlıyoruz (Enine sığdırma).
              // Yüksekliği NULL bırakıyoruz ki resim kendi oranını korusun.
              memCacheWidth: optimizedCacheWidth,
              // memCacheHeight: KULLANMIYORUZ! (Resim oranını bozmasın diye)

              // Kutunun içine boşluksuz oturtur (Instagram tarzı kırpma)
              fit: BoxFit.cover,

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
  final List<MomentModel> moments;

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

    // Detay sayfası açılınca ilgili karta gitmeye çalışır
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.initialIndex > 0 && _scrollController.hasClients) {
        // İstersen buraya scrollable_positioned_list paketiyle tam nokta atışı yapabilirsin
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
    return Scaffold(
      appBar: AppBar(
        title: const Text("Moments"),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      body: ListView.separated(
        controller: _scrollController,
        padding: const EdgeInsets.only(bottom: 50),
        cacheExtent: 1500,
        itemCount: widget.moments.length,
        separatorBuilder: (_, __) =>
            const Divider(height: 30, thickness: 10, color: Colors.black12),
        itemBuilder: (context, index) {
          final activityData = widget.moments[index].toJson();

          return ActivityCard(
            activity: activityData,
            onUserTap: () {},
            onRefreshRequest: () {},
          );
        },
      ),
    );
  }
}
