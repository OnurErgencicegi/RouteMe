import 'package:flutter/material.dart';
import '../../map+directions/map/map.dart';

Widget buildRoutesTab(
  BuildContext context,
  List<Map<String, dynamic>> routes,
) {
  final screenWidth = MediaQuery.of(context).size.width;

  return Scaffold(
    backgroundColor: Colors.white,
    body: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Başlık
            const Text(
              "Routes:",
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Colors.deepPurple,
              ),
            ),
            const SizedBox(height: 20),
            // Liste
            Container(
              width: screenWidth * 0.85,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.85),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.deepPurple, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.deepPurple.withOpacity(0.2),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  )
                ],
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                separatorBuilder: (_, __) => const Divider(),
                itemCount: routes.length,
                itemBuilder: (context, index) {
                  final route = routes[index];

                  // GÜVENLİ ID ALMA İŞLEMİ
                  // ID'nin null olup olmadığını ve türünü kontrol ediyoruz
                  final rawId = route['route_id'];

                  return InkWell(
                    // GestureDetector yerine InkWell kullanmak daha iyi tepki verir
                    onTap: () {
                      debugPrint("🔘 Rota Tıklandı! İndex: $index");
                      debugPrint(
                          "🆔 Gelen Route ID: $rawId (Türü: ${rawId.runtimeType})");

                      if (rawId == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text("Hata: Rota ID'si bulunamadı!")),
                        );
                        return;
                      }

                      // ID'yi güvenli bir şekilde int'e çeviriyoruz
                      int? safeRouteId;
                      try {
                        safeRouteId = int.parse(rawId.toString());
                      } catch (e) {
                        debugPrint("❌ ID Dönüştürme Hatası: $e");
                      }

                      if (safeRouteId != null) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => MapScreen(
                              routeId:
                                  safeRouteId!, // Dönüştürülmüş ID'yi gönderiyoruz
                            ),
                          ),
                        );
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text("Hata: Geçersiz Rota ID formatı!")),
                        );
                      }
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: Colors.deepPurple.withOpacity(0.1),
                      ),
                      child: ListTile(
                        leading:
                            const Icon(Icons.route, color: Colors.deepPurple),
                        title: Text(
                          route['route_name'] ?? 'Unnamed Route',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        // ListTile'ın kendi onTap'i bazen dışarıyı engelleyebilir,
                        // o yüzden buradaki onTap'i null bırakıyoruz veya InkWell'e güveniyoruz.
                        trailing: IconButton(
                          icon:
                              const Icon(Icons.play_arrow, color: Colors.green),
                          onPressed: () {
                            // İkon butonuna basınca da aynı işlemi yapsın
                            // (Yukarıdaki kodun aynısını buraya fonksiyon olarak da verebilirsin)
                            debugPrint("▶️ Play butonuna basıldı");
                            // ... (Aynı yönlendirme mantığı buraya da eklenebilir)
                          },
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    ),
  );
}

// ... buildActivitiesTab fonksiyonun aynı kalabilir ...
