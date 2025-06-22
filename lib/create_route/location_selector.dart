import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:routeappyeni/globals.dart';

class LocationSelectorWidget extends StatefulWidget {
  final String label;
  final bool multiSelect; // çoklu seçim modu
  final Function(List<Map<String, dynamic>>) onSelectionChanged;

  const LocationSelectorWidget({
    Key? key,
    required this.label,
    this.multiSelect = false,
    required this.onSelectionChanged,
  }) : super(key: key);

  @override
  State<LocationSelectorWidget> createState() => _LocationSelectorWidgetState();
}

class _LocationSelectorWidgetState extends State<LocationSelectorWidget> {
  final TextEditingController _controller = TextEditingController();
  List<Map<String, dynamic>> _suggestions = [];
  List<Map<String, dynamic>> _selectedLocations = [];
  bool _showSuggestions = false;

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
        .select('id, name, imageUrl, city_id, latitude, longitude')
        .ilike('name', '%$query%')
        .eq('city_id', globalCityId ?? 1);
    setState(() {
      _suggestions = List<Map<String, dynamic>>.from(response);
      _showSuggestions = true;
    });
  }

  void _onPlaceSelected(Map<String, dynamic> place) {
    if (widget.multiSelect) {
      if (!_selectedLocations.any((p) => p['id'] == place['id'])) {
        setState(() {
          _selectedLocations.add(place);
          _controller.clear();
          _showSuggestions = false;
        });
        widget.onSelectionChanged(_selectedLocations);
      }
    } else {
      setState(() {
        _selectedLocations = [place];
        _controller.text = place['name'];
        _showSuggestions = false;
      });
      widget.onSelectionChanged(_selectedLocations);
    }
  }

  void _onPlaceRemoved(Map<String, dynamic> place) {
    setState(() {
      _selectedLocations.removeWhere((p) => p['id'] == place['id']);
    });
    widget.onSelectionChanged(_selectedLocations);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        TextField(
          controller: _controller,
          decoration: InputDecoration(
            labelText: widget.multiSelect ? 'Choose places' : 'Choose a place',
            border: const OutlineInputBorder(),
          ),
          onChanged: _fetchSuggestions,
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
                  leading: place['imageUrl'] != null
                      ? Image.network(place['imageUrl'],
                          width: 40, height: 40, fit: BoxFit.cover)
                      : null,
                  title: Text(place['name']),
                  onTap: () => _onPlaceSelected(place),
                );
              },
            ),
          ),
        if (widget.multiSelect)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _selectedLocations.map((place) {
              return Chip(
                label: Text(place['name']),
                avatar: place['imageUrl'] != null
                    ? CircleAvatar(
                        backgroundImage: NetworkImage(place['imageUrl']))
                    : null,
                onDeleted: () => _onPlaceRemoved(place),
              );
            }).toList(),
          )
        else if (_selectedLocations.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text("Selected: ${_selectedLocations.first['name']}"),
          ),
      ],
    );
  }
}
