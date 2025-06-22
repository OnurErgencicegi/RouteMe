import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/globals.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // Supabase import

// Eğer globalCityId başka bir dosyadaysa oradan import etmeyi unutma!

class MustIncludePlacesWidget extends StatefulWidget {
  final Function(List<Map<String, dynamic>>) onListChanged;

  const MustIncludePlacesWidget({Key? key, required this.onListChanged})
      : super(key: key);

  @override
  _MustIncludePlacesWidgetState createState() =>
      _MustIncludePlacesWidgetState();
}

class _MustIncludePlacesWidgetState extends State<MustIncludePlacesWidget> {
  final TextEditingController _controller = TextEditingController();
  bool _showSuggestions = false;

  List<Map<String, dynamic>> _mustIncludePlaces = [];
  List<Map<String, dynamic>> _suggestions = [];
///////////////////////////////////////////////// flaska al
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
        .eq('city_id', globalCityId?? 1);

    setState(() {
      _suggestions = List<Map<String, dynamic>>.from(response);
      _showSuggestions = true;
    });
  }
///////////////////////////////////////////////////////////
  void _onPlaceSelected(Map<String, dynamic> place) {
    if (!_mustIncludePlaces.any((p) => p['id'] == place['id'])) {
      setState(() {
        _mustIncludePlaces = List.from(_mustIncludePlaces)..add(place);
        _mustIncludePlaces.sort((a, b) => a['name'].compareTo(b['name']));
        _controller.clear();
        _showSuggestions = false;
      });

      widget.onListChanged(_mustIncludePlaces);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("${place['name']} added successfully!"),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _onPlaceRemoved(Map<String, dynamic> place) {
    setState(() {
      _mustIncludePlaces.removeWhere((p) => p['id'] == place['id']);
    });

    widget.onListChanged(_mustIncludePlaces);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: Text(
            "My route must include this place:",
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.normal),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _controller,
          decoration: const InputDecoration(
            labelText: 'choose a place',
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
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: 0,
            maxHeight: 300,
          ),
          child: SingleChildScrollView(
            child: Wrap(
              alignment: WrapAlignment.center, // 🟢 Ortalama buradan sağlanıyor
              spacing: 8,
              runSpacing: 8,
              children: _mustIncludePlaces.map((place) {
                return Container(
                  width: 250,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey),
                    borderRadius: BorderRadius.circular(10),
                    color: Colors.white,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: CachedNetworkImage(
                          imageUrl: place['imageUrl'],
                          width: 40,
                          height: 40,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(place['name'])),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => _onPlaceRemoved(place),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }
}
