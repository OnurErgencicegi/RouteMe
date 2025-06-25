// ignore: file_names
import 'package:flutter/material.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';

class CitySearchBar extends StatefulWidget {
  final Function(int selectedCityId) onCitySelected;

  const CitySearchBar({super.key, required this.onCitySelected});

  @override
  State<CitySearchBar> createState() => _CitySearchBarState();
}

class _CitySearchBarState extends State<CitySearchBar> {
  String? _searchError;

  @override
  Widget build(BuildContext context) {
    return StatefulBuilder(
      builder: (context, setInnerState) {
        return Autocomplete<String>(
          optionsBuilder: (TextEditingValue textEditingValue) {
            if (textEditingValue.text.isEmpty) {
              return const Iterable<String>.empty();
            }
            return cityNameToId.keys.where((String option) {
              return option
                  .toLowerCase()
                  .contains(textEditingValue.text.toLowerCase());
            });
          },
          onSelected: (String selection) {
            final selected = selection.toLowerCase();
            if (cityNameToId.containsKey(selected)) {
              setState(() {
                _searchError = null;
                final selectedId = cityNameToId[selected]!;
                globalCityId = selectedId;
              });
              widget.onCitySelected(cityNameToId[selected]!);
            } else {
              setState(() {
                _searchError = 'Öyle bir şehir yok';
              });
            }
          },
          fieldViewBuilder:
              (context, controller, focusNode, onEditingComplete) {
            return TextField(
              controller: controller,
              focusNode: focusNode,
              onEditingComplete: onEditingComplete,
              decoration: InputDecoration(
                hintText: 'which city you want to explore?',
                fillColor: Colors.white,
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                errorText: _searchError,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                suffixIcon: const Icon(Icons.search),
              ),
            );
          },
        );
      },
    );
  }
}
