import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/profile/moments/moments_model.dart';
// YENİ ActivityModel'i import edin
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/activity_card_module.dart';
// Profil bilgilerini almak için (Kendi profilimiz olduğu için)
import 'package:routeappyeni/auth/user_session.dart';

class MomentsTab extends StatelessWidget {
  final List<MomentModel> moments;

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

    // Sadece fotoğrafı olanları filtrele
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
    // Kendi profil bilgilerimizi alıyoruz
    final session = UserSession();
    final myNickName = session.nickName ?? "Ben";
    final myPfpUrl = session.pfpUrl ?? "";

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
          final moment = widget.moments[index];

          // --- DÖNÜŞÜM: MomentModel -> ActivityModel ---
          // MomentModel'deki verileri ActivityModel formatına uyduruyoruz.
          final activityModel = ActivityModel(
            id: moment.id,

            // Profil Bilgileri
            nickName: myNickName,
            pfpImageUrl: myPfpUrl,

            createdAt: moment.date, // MomentModel'de 'date' olarak geçiyor

            // Lokasyon Bilgileri
            placeName: moment.locationName, // MomentModel'de 'locationName'
            placeImageUrl:
                moment.locationImage, // MomentModel'de 'locationImage'
            coordId: null, // MomentModel'de coordId yoksa null verebilirsiniz

            // Post Bilgileri
            postImage: moment.postImage ?? "",
            postCaption:
                moment.caption ?? "", // MomentModel'de 'caption' olarak geçiyor

            // Sosyal Veriler
            likesCount: moment.likeCount,
            isLikedByMe: moment.likedByMe,
            comments: moment.comments,
          );

          return ActivityCard(
            activity: activityModel,
            onUserTap: () {},
          );
        },
      ),
    );
  }
}
