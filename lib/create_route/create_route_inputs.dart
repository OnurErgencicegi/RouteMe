import 'package:flutter/material.dart';

class CreateRouteInputs extends StatelessWidget {
  final TextEditingController latitudeController;
  final TextEditingController longitudeController;
  final TextEditingController locationCountController;
  final int selectedInputMethod;

  const CreateRouteInputs({
    Key? key,
    required this.latitudeController,
    required this.longitudeController,
    required this.locationCountController,
    required this.selectedInputMethod,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (selectedInputMethod == 0) ...[
          TextField(
            controller: latitudeController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Latitude',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: longitudeController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Longitude',
              border: OutlineInputBorder(),
            ),
          ),
        ],
        if (selectedInputMethod == 1) ...[
          const Text(
            "Select a location on the map.",
            style: TextStyle(fontSize: 16),
          ),
        ],
        if (selectedInputMethod == 2) ...[
          const Text(
            "Current location will be used.",
            style: TextStyle(fontSize: 16),
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: locationCountController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'how many places you want to visit? (0-20)',
            border: OutlineInputBorder(),
          ),
        ),
      ],
    );
  }
}
