// 📁 lib/create_route/location_selector.dart

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);
const _rose = Color(0xFFE91E8C);
const _rosePale = Color(0xFFFCE4F3);
const _roseMid = Color(0xFFF48FB1);

// ─────────────────────────────────────────────────────────────────────────────

class LocationSelectorWidget extends StatefulWidget {
  final String label;
  final bool multiSelect;
  final Function(List<Map<String, dynamic>>) onSelectionChanged;

  /// Tab değişince seçimlerin kaybolmaması için dışarıdan geçilen liste.
  final List<Map<String, dynamic>> initialSelected;

  const LocationSelectorWidget({
    Key? key,
    required this.label,
    this.multiSelect = false,
    required this.onSelectionChanged,
    this.initialSelected = const [],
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
  void initState() {
    super.initState();
    // Dışarıdan gelen seçimleri başlangıçta yükle
    _selectedLocations = List.from(widget.initialSelected);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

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
          .eq('city_id', cityId)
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
              hintText: 'Yer adı ara...',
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
              setState(() {});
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
                fromWishlist: place['_fromWishlist'] == true,
                onRemove: () => _onPlaceRemoved(place),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}

// ─── Wishlist Picker Widget ───────────────────────────────────────────────────
//
// Kullanıcının wishlist'indeki, aktif şehre ait coord'ları listeler.
// Seçimler _mustIncludePlaces ile aynı format: {id, name, latitude, longitude, imageUrl}

class WishlistPickerWidget extends StatefulWidget {
  final Function(List<Map<String, dynamic>>) onSelectionChanged;

  /// Dışarıdan gelen seçili liste (Ara sekmesinden geçişte korunur)
  final List<Map<String, dynamic>> initialSelected;

  const WishlistPickerWidget({
    Key? key,
    required this.onSelectionChanged,
    this.initialSelected = const [],
  }) : super(key: key);

  @override
  State<WishlistPickerWidget> createState() => _WishlistPickerWidgetState();
}

class _WishlistPickerWidgetState extends State<WishlistPickerWidget> {
  List<Map<String, dynamic>> _wishlistItems = [];
  List<Map<String, dynamic>> _selectedItems = [];
  bool _isLoading = true;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _selectedItems = List.from(widget.initialSelected);
    _loadWishlist();
  }

  Future<void> _loadWishlist() async {
    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });

    try {
      final raw = await ApiProvider().fetchMyWishlist(limit: 100);

      // Aktif şehre filtrele
      final cityId = globalCityId ?? 1;
      final filtered = raw
          .where((item) => item['city_id'] == cityId)
          .map((item) => {
                'id': item['coord_id'],
                'name': item['name'] ?? '',
                'latitude': item['latitude'],
                'longitude': item['longitude'],
                'imageUrl': item['imageUrl'] ?? '',
              })
          .toList();

      if (!mounted) return;
      setState(() {
        _wishlistItems = filtered;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMsg = 'Wishlist yüklenemedi.';
      });
    }
  }

  void _toggleItem(Map<String, dynamic> item) {
    setState(() {
      final alreadyIn = _selectedItems.any((s) => s['id'] == item['id']);
      if (alreadyIn) {
        _selectedItems.removeWhere((s) => s['id'] == item['id']);
      } else {
        // Wishlist kaynağını işaretle — chip rengi buna göre değişir
        final tagged = Map<String, dynamic>.from(item);
        tagged['_fromWishlist'] = true;
        _selectedItems.add(tagged);
      }
    });
    widget.onSelectionChanged(_selectedItems);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: _teal),
          ),
        ),
      );
    }

    if (_errorMsg != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(_errorMsg!,
            style: const TextStyle(color: _textMuted, fontSize: 13)),
      );
    }

    if (_wishlistItems.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        decoration: BoxDecoration(
          color: _tealPale,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _tealMid),
        ),
        child: Row(
          children: const [
            Icon(Icons.bookmark_border_rounded, color: _teal, size: 18),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Bu şehirde kayıtlı yeriniz yok.',
                style: TextStyle(fontSize: 13, color: _teal),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Liste
        Container(
          constraints: const BoxConstraints(maxHeight: 240),
          decoration: BoxDecoration(
            color: _cardColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 6),
              shrinkWrap: true,
              itemCount: _wishlistItems.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, indent: 56, color: _border),
              itemBuilder: (_, i) {
                final item = _wishlistItems[i];
                final selected =
                    _selectedItems.any((s) => s['id'] == item['id']);
                final imageUrl = item['imageUrl'] as String?;

                return InkWell(
                  onTap: () => _toggleItem(item),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        // Görsel
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: imageUrl != null && imageUrl.isNotEmpty
                              ? Image.network(
                                  imageUrl,
                                  width: 36,
                                  height: 36,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      _PlaceholderIcon(),
                                )
                              : _PlaceholderIcon(),
                        ),
                        const SizedBox(width: 12),
                        // İsim
                        Expanded(
                          child: Text(
                            item['name'] ?? '',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: selected ? _teal : _textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        // Checkbox
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: selected ? _teal : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: selected ? _teal : _border,
                              width: 1.5,
                            ),
                          ),
                          child: selected
                              ? const Icon(Icons.check_rounded,
                                  size: 13, color: Colors.white)
                              : null,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),

        // Seçili chiplar
        if (_selectedItems.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _selectedItems.map((item) {
              return _SelectedChip(
                name: item['name'] ?? '',
                imageUrl: item['imageUrl'] as String?,
                fromWishlist: item['_fromWishlist'] == true,
                onRemove: () => _toggleItem(item),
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
  final bool fromWishlist;

  const _SelectedChip({
    required this.name,
    required this.imageUrl,
    required this.onRemove,
    this.fromWishlist = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color chipColor = fromWishlist ? _rose : _teal;
    final Color chipPale = fromWishlist ? _rosePale : _tealPale;
    final Color chipMid = fromWishlist ? _roseMid : _tealMid;

    return Container(
      padding: const EdgeInsets.only(left: 6, right: 8, top: 6, bottom: 6),
      decoration: BoxDecoration(
        color: chipPale,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: chipMid),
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
                errorBuilder: (_, __, ___) => SizedBox(
                  width: 22,
                  height: 22,
                  child: CircleAvatar(
                    backgroundColor: chipMid,
                    child:
                        Icon(Icons.place_rounded, size: 12, color: chipColor),
                  ),
                ),
              ),
            )
          else
            SizedBox(
              width: 22,
              height: 22,
              child: CircleAvatar(
                backgroundColor: chipMid,
                child: Icon(Icons.place_rounded, size: 12, color: chipColor),
              ),
            ),
          const SizedBox(width: 7),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Text(
              name,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: chipColor,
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
              decoration: BoxDecoration(
                color: chipMid,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.close_rounded, size: 11, color: chipColor),
            ),
          ),
        ],
      ),
    );
  }
}
