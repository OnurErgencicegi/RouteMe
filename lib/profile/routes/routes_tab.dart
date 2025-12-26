import 'package:flutter/material.dart';
import '../../map+directions/map/map.dart';

Widget buildRoutesTab(
  BuildContext context,
  List<Map<String, dynamic>> routes,
) {
  // Logic ve Veri Hazırlığı
  // (Mantık kısmını değiştirmedik, sadece UI süsledik)

  return Scaffold(
    // Arka planı hafif gri/beyaz yaparak kartların öne çıkmasını sağlıyoruz
    backgroundColor: const Color(0xFFF5F7FA),
    body: SingleChildScrollView(
      physics: const BouncingScrollPhysics(), // Daha doğal kaydırma hissi
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- BAŞLIK ALANI ---
            Padding(
              padding: const EdgeInsets.only(left: 8.0, bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Discover",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: Colors.grey.shade600,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const Text(
                    "Your Routes",
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
            ),

            // --- ROTA LİSTESİ ---
            // Eski "Kutu" yapısı yerine modern kart listesi
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: routes.length,
              itemBuilder: (context, index) {
                final route = routes[index];

                // --- MANTIK KISMI (AYNEN KORUNDU) ---
                final rawId = route['route_id'];
                final routeName = route['route_name'] ?? 'Unnamed Route';

                void handleNavigation() {
                  debugPrint("🔘 Rota Tıklandı! Ham ID: $rawId");

                  if (rawId == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text("Hata: Rota ID'si bulunamadı!")),
                    );
                    return;
                  }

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
                          routeId: safeRouteId!,
                        ),
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text("Hata: Geçersiz Rota ID formatı!")),
                    );
                  }
                }

                // --- YENİ MODERN KART TASARIMI ---
                return Container(
                  margin:
                      const EdgeInsets.only(bottom: 16), // Kartlar arası boşluk
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius:
                        BorderRadius.circular(20), // Daha yuvarlak köşeler
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.05),
                        blurRadius: 15,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: handleNavigation,
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Row(
                          children: [
                            // 1. SOL İKON (Gradient Arka Planlı)
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.deepPurple.shade400,
                                    Colors.purpleAccent.shade200,
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.deepPurple.withOpacity(0.3),
                                    blurRadius: 8,
                                    offset: const Offset(0, 4),
                                  )
                                ],
                              ),
                              child: const Icon(
                                Icons.map_outlined,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),

                            const SizedBox(width: 16),

                            // 2. ORTA METİN
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    routeName,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    "Tap to start navigation",
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade500,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // 3. SAĞ BUTON (Play - Modern)
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: Colors.green.shade50,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: IconButton(
                                icon: const Icon(
                                  Icons.play_arrow_rounded,
                                  color: Colors.green,
                                ),
                                onPressed: () {
                                  debugPrint("▶️ Play butonuna basıldı");
                                  handleNavigation();
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    ),
  );
}
