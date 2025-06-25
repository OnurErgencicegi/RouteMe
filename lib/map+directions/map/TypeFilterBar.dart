import 'package:flutter/material.dart';

class TypeFilterBar extends StatelessWidget {
  final Map<String, bool> selectedTypes;
  final Function(String, bool) onChanged;

  const TypeFilterBar({
    super.key,
    required this.selectedTypes,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: selectedTypes.keys.map((typeName) {
          return CheckboxListTile(
            title: Text(typeName),
            value: selectedTypes[typeName],
            onChanged: (value) {
              onChanged(typeName, value ?? false);
            },
            controlAffinity: ListTileControlAffinity.leading,
          );
        }).toList(),
      ),
    );
  }
}
