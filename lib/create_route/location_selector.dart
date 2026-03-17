// 📁 lib/create_route/location_selector.dart
//
// Supabase'den sadece globalCityId'ye ait coord'ları önerir.
// City değişirse bir sonraki aramada otomatik güncel değeri kullanır.

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:routeappyeni/globals.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

// ─────────────────────────────────────────────────────────────────────────────

class LocationSelectorWidget extends StatefulWidget {
  final String label;
  final bool multiSelect;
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
  final FocusNode _focusNode = FocusNode();

  List<Map<String, dynamic>> _suggestions = [];
  List<Map<String, dynamic>> _selectedLocations = [];
  bool _showSuggestions = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  // ── Sadece aktif şehrin coord'larını getir ────────────────────────────────
  Future<void> _fetchSuggestions(String query) async {
    final int cityId = globalCityId ?? 1;

    if (query.trim().isEmpty) {
      setState(() {
        _suggestions = [];
        _showSuggestions = false;
      });
      return;
    }

    setState(() => _isLoading = true);

    try {
      final response = await Supabase.instance.client
          .from('coords')
          .select('id, name, imageUrl, city_id, latitude, longitude')
          .ilike('name', '%${query.trim()}%')
          .eq('city_id', cityId) // ← seçili şehir filtresi
          .limit(20);

      if (!mounted) return;
      setState(() {
        _suggestions = List<Map<String, dynamic>>.from(response);
        _showSuggestions = _suggestions.isNotEmpty;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _suggestions = [];
        _showSuggestions = false;
        _isLoading = false;
      });
    }
  }

  void _onPlaceSelected(Map<String, dynamic> place) {
    if (widget.multiSelect) {
      if (!_selectedLocations.any((p) => p['id'] == place['id'])) {
        setState(() {
          _selectedLocations.add(place);
          _controller.clear();
          _suggestions = [];
          _showSuggestions = false;
        });
        widget.onSelectionChanged(_selectedLocations);
      }
    } else {
      setState(() {
        _selectedLocations = [place];
        _controller.text = place['name'];
        _suggestions = [];
        _showSuggestions = false;
      });
      _focusNode.unfocus();
      widget.onSelectionChanged(_selectedLocations);
    }
  }

  void _onPlaceRemoved(Map<String, dynamic> place) {
    setState(
        () => _selectedLocations.removeWhere((p) => p['id'] == place['id']));
    widget.onSelectionChanged(_selectedLocations);
  }

  void _clearSelection() {
    setState(() {
      _selectedLocations = [];
      _controller.clear();
      _suggestions = [];
      _showSuggestions = false;
    });
    widget.onSelectionChanged([]);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Arama kutusu ───────────────────────────────────────────────────
        Container(
          decoration: BoxDecoration(
            color: _cardColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _focusNode.hasFocus ? _tealMid : _border,
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: TextField(
            controller: _controller,
            focusNode: _focusNode,
            style: const TextStyle(
              fontSize: 14,
              color: _textPrimary,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              hintText:
                  widget.multiSelect ? 'Yer adı ara...' : 'Yer adı ara...',
              hintStyle: const TextStyle(color: _textMuted, fontSize: 14),
              prefixIcon:
                  const Icon(Icons.search_rounded, color: _teal, size: 20),
              suffixIcon: _isLoading
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _teal,
                        ),
                      ),
                    )
                  : _controller.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded,
                              color: _textMuted, size: 18),
                          onPressed: _clearSelection,
                        )
                      : null,
              border: InputBorder.none,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
            onChanged: _fetchSuggestions,
            onTap: () {
              setState(() {}); // border rengini güncelle
              if (_controller.text.isNotEmpty) {
                _fetchSuggestions(_controller.text);
              }
            },
          ),
        ),

        // ── Öneri listesi ──────────────────────────────────────────────────
        if (_showSuggestions) ...[
          const SizedBox(height: 4),
          Container(
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              color: _cardColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _tealMid),
              boxShadow: [
                BoxShadow(
                  color: _teal.withOpacity(0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 6),
                shrinkWrap: true,
                itemCount: _suggestions.length,
                separatorBuilder: (_, __) => const Divider(
                  height: 1,
                  indent: 56,
                  color: _border,
                ),
                itemBuilder: (context, index) {
                  final place = _suggestions[index];
                  final bool alreadySelected =
                      _selectedLocations.any((p) => p['id'] == place['id']);

                  return InkWell(
                    onTap:
                        alreadySelected ? null : () => _onPlaceSelected(place),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      child: Row(
                        children: [
                          // Küçük yer görseli veya fallback ikon
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: place['imageUrl'] != null &&
                                    (place['imageUrl'] as String).isNotEmpty
                                ? Image.network(
                                    place['imageUrl'],
                                    width: 36,
                                    height: 36,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) =>
                                        _PlaceholderIcon(),
                                  )
                                : _PlaceholderIcon(),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              place['name'] ?? '',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color:
                                    alreadySelected ? _textMuted : _textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (alreadySelected)
                            const Icon(Icons.check_circle_rounded,
                                color: _teal, size: 18),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],

        // ── Seçili yer(ler) ────────────────────────────────────────────────
        if (widget.multiSelect && _selectedLocations.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _selectedLocations.map((place) {
              return _SelectedChip(
                name: place['name'] ?? '',
                imageUrl: place['imageUrl'] as String?,
                onRemove: () => _onPlaceRemoved(place),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}

// ─── Placeholder ikon ─────────────────────────────────────────────────────────

class _PlaceholderIcon extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: const BoxDecoration(
        color: _tealPale,
        borderRadius: BorderRadius.all(Radius.circular(8)),
      ),
      child: const Icon(Icons.place_rounded, color: _teal, size: 18),
    );
  }
}

// ─── Seçili yer chip'i ────────────────────────────────────────────────────────

class _SelectedChip extends StatelessWidget {
  final String name;
  final String? imageUrl;
  final VoidCallback onRemove;

  const _SelectedChip({
    required this.name,
    required this.imageUrl,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 6, right: 8, top: 6, bottom: 6),
      decoration: BoxDecoration(
        color: _tealPale,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _tealMid),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (imageUrl != null && imageUrl!.isNotEmpty)
            ClipOval(
              child: Image.network(
                imageUrl!,
                width: 22,
                height: 22,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircleAvatar(
                    backgroundColor: _tealMid,
                    child: Icon(Icons.place_rounded, size: 12, color: _teal),
                  ),
                ),
              ),
            )
          else
            const SizedBox(
              width: 22,
              height: 22,
              child: CircleAvatar(
                backgroundColor: _tealMid,
                child: Icon(Icons.place_rounded, size: 12, color: _teal),
              ),
            ),
          const SizedBox(width: 7),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Text(
              name,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _teal,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: onRemove,
            child: Container(
              width: 18,
              height: 18,
              decoration: const BoxDecoration(
                color: _tealMid,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close_rounded, size: 11, color: _teal),
            ),
          ),
        ],
      ),
    );
  }
}
