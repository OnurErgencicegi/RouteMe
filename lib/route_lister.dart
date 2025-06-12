import 'package:flutter/material.dart';

// Bu dart dosyası, orderedCoords listesini alır ve bunu kaydırılabilir bir görünümde gösterir.
// Bu işlem play_route fonksiyonunda çalışır, profile.dart içinde rotaya tıklandığında çalışır.

class RouteLister extends StatelessWidget {
  final List<Map<String, dynamic>> orderedCoords;

  const RouteLister({
    super.key,
    required this.orderedCoords,
  });

  @override
  Widget build(BuildContext context) {
    // coord_id == -1 olan öğeleri filtreleyerek yeni bir liste oluşturuyoruz.
    final filteredCoords = orderedCoords.where((location) {
      return location['coord_id'] != -1; // coord_id -1 olanlar hariç tutuluyor.
    }).toList();

    return Align(
      alignment: Alignment.center,
      child: Container(
        width: MediaQuery.of(context).size.width * 0.65, // Genişlik ayarı
        height: MediaQuery.of(context).size.height * 0.6 -
            MediaQuery.of(context).size.height * 0.2, // Yükseklik ayarı
        decoration: BoxDecoration(
          color: Colors.white,
          border: const Border(
            top: BorderSide(color: Colors.purple, width: 3),
            left: BorderSide(color: Colors.purple, width: 3),
            right: BorderSide(color: Colors.purple, width: 3),
          ),
          borderRadius: BorderRadius.circular(15),
        ),
        child: SingleChildScrollView(
          child: Column(
            // Filtrelenmiş listeyi gösteriyoruz.
            children: filteredCoords.map((location) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: ListTile(
                  title: Text(
                    location['name'] ??
                        "Konum Yok", // Eğer 'name' yoksa, "Konum Yok" yazılır.
                    textAlign: TextAlign.center,
                  ),
                  subtitle: Text(
                    "ID: ${location['coord_id']}, "
                    "Order: ${location['order']}, "
                    "Lat: ${location['latitude']}, "
                    "Lon: ${location['longitude']}",
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}
