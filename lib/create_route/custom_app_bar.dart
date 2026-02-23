import 'package:flutter/material.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';

class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  final VoidCallback onCityChanged;

  const CustomAppBar({super.key, required this.onCityChanged});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: SizedBox(
        height: 40,
        child: DropdownButtonFormField<String>(
          decoration: InputDecoration(
            hintText: 'Select a city to explore',
            fillColor: Colors.white,
            filled: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          ),
          items: cityNameToId.keys.map((city) {
            return DropdownMenuItem(
              value: city,
              child: Text(city[0].toUpperCase() + city.substring(1)),
            );
          }).toList(),
          onChanged: (selectedCity) {
            if (selectedCity != null) {
              globalCityId = cityNameToId[selectedCity]!;
              
              onCityChanged(); // 📢 Sayfa dışarıdan yenilensin
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Selected: $selectedCity (ID: $globalCityId)'),
                ),
              );
            }
          },
        ),
      ),
    );
  }
}
