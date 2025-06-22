import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:routeappyeni/globals.dart';

class EndLocationSelectorWidget extends StatefulWidget {
  final Function(Map<String, dynamic>) onLocationSelected;

  const EndLocationSelectorWidget({Key? key, required this.onLocationSelected})
      : super(key: key);

  @override
  State<EndLocationSelectorWidget> createState() =>
      _EndLocationSelectorWidgetState();
}

class _EndLocationSelectorWidgetState extends State<EndLocationSelectorWidget> {
  final TextEditingController _controller = TextEditingController();
  bool _showSuggestions = false;
  List<Map<String, dynamic>> _suggestions = [];
  Map<String, dynamic>? _selectedLocation;

  Future<void> _fetchSuggestions(String query) async {
    if (globalCityId == null || query.isEmpty) {
      setState(() {
        _suggestions = [];
        _showSuggestions = false;
      });
      return;
    }

    final response = await Supabase.instance.client
        .from('coords')
        .select('id, name, imageUrl, city_id')
        .ilike('name', '%$query%')
        .eq('city_id', globalCityId ?? 1);

    setState(() {
      _suggestions = List<Map<String, dynamic>>.from(response);
      _showSuggestions = true;
    });
  }

  void _onPlaceSelected(Map<String, dynamic> place) {
    setState(() {
      _selectedLocation = place;
      _controller.text = place['name'];
      _showSuggestions = false;
    });

    widget.onLocationSelected(place);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: Text(
            "Select end location:",
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.normal),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _controller,
          decoration: const InputDecoration(
            labelText: 'Search for a place',
            border: OutlineInputBorder(),
          ),
          onChanged: (value) => _fetchSuggestions(value),
          onTap: () => _fetchSuggestions(_controller.text),
        ),
        if (_showSuggestions)
          Container(
            height: 200,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(8),
              color: Colors.white,
            ),
            child: ListView.builder(
              itemCount: _suggestions.length,
              itemBuilder: (context, index) {
                final place = _suggestions[index];
                return ListTile(
                  leading: CachedNetworkImage(
                    imageUrl: place['imageUrl'],
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                  ),
                  title: Text(place['name']),
                  onTap: () => _onPlaceSelected(place),
                );
              },
            ),
          ),
        if (_selectedLocation != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              "Selected: ${_selectedLocation!['name']}",
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
      ],
    );
  }
}
