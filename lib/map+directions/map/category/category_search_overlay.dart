import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:routeappyeni/map+directions/map/category/types.dart'; // categoryTypes ve categories

class CategorySearchOverlay extends StatefulWidget {
  const CategorySearchOverlay({Key? key}) : super(key: key);

  @override
  _CategorySearchOverlayState createState() => _CategorySearchOverlayState();
}

class _CategorySearchOverlayState extends State<CategorySearchOverlay> {
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  // category id -> seçili mi
  Map<int, bool> _selectedCategories = {};

  late OverlayEntry _overlayEntry;
  bool _isOverlayVisible = false;
  final LayerLink _layerLink = LayerLink();

  // Açılan üst kategori tiplerinin id'leri (birden fazla açılabilir)
  final Set<int> _expandedCategoryTypeIds = {};

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSelections();
  }

  Future<void> _loadSelections() async {
    Map<int, bool> selections = {};
    for (var category in categories) {
      String? value = await _storage.read(key: 'category_${category.id}');
      if (value == null) {
        // Storage'da yoksa storage'a yazma, sadece UI'da seçili göster
        selections[category.id] = true;
      } else {
        selections[category.id] = value == 'true';
      }
    }
    setState(() {
      _selectedCategories = selections;
      _isLoading = false;
    });
  }

  Future<void> _onCategoryChanged(int categoryId, bool newValue) async {
    setState(() {
      _selectedCategories[categoryId] = newValue;
    });
    await _storage.write(
        key: 'category_$categoryId', value: newValue.toString());
  }

  OverlayEntry _createOverlayEntry() {
    final size = MediaQuery.of(context).size;

    return OverlayEntry(
      builder: (context) => Positioned(
        width: size.width,
        top: 0,
        height: size.height * 0.5, // yarım ekran
        child: CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          offset: const Offset(0, 50), // container yüksekliği kadar boşluk
          child: Material(
            elevation: 8,
            color: Colors.white,
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : StatefulBuilder(
                    builder: (context, setOverlayState) {
                      return Column(
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(8.0),
                              child: Column(
                                children: categoryTypes.map((type) {
                                  final isExpanded = _expandedCategoryTypeIds
                                      .contains(type.id);
                                  final relatedCategories = categories
                                      .where((c) => c.categoryTypeId == type.id)
                                      .toList();

                                  return ExpansionTile(
                                    key: Key(type.id.toString()),
                                    title: Text(
                                      type.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold),
                                    ),
                                    initiallyExpanded: isExpanded,
                                    onExpansionChanged: (expanded) {
                                      setOverlayState(() {
                                        if (expanded) {
                                          _expandedCategoryTypeIds.add(type.id);
                                        } else {
                                          _expandedCategoryTypeIds
                                              .remove(type.id);
                                        }
                                      });
                                    },
                                    children: relatedCategories.map((category) {
                                      bool selected =
                                          _selectedCategories[category.id] ??
                                              true;
                                      return CheckboxListTile(
                                        title: Text(category.name),
                                        secondary:
                                            Icon(category.icon, size: 20),
                                        value: selected,
                                        onChanged: (val) {
                                          if (val == null) return;
                                          // overlay içindeki setState ve storage güncelle
                                          setOverlayState(() {
                                            _selectedCategories[category.id] =
                                                val;
                                          });
                                          _onCategoryChanged(category.id, val);
                                        },
                                        controlAffinity:
                                            ListTileControlAffinity.leading,
                                      );
                                    }).toList(),
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _toggleOverlay,
                            child: const Text('Kapat'),
                          )
                        ],
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }

  void _toggleOverlay() {
    if (_isOverlayVisible) {
      _overlayEntry.remove();
      _isOverlayVisible = false;
      _expandedCategoryTypeIds
          .clear(); // opsiyonel: kapandığında açılanlar sıfırlansın
    } else {
      _overlayEntry = _createOverlayEntry();
      Overlay.of(context).insert(_overlayEntry);
      _isOverlayVisible = true;
    }
    setState(() {});
  }

  @override
  void dispose() {
    if (_isOverlayVisible) {
      _overlayEntry.remove();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: InkWell(
        onTap: _toggleOverlay,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.blueGrey),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.category, color: Colors.blueGrey),
              const SizedBox(width: 8),
              const Text('Kategori Seç',
                  style: TextStyle(color: Colors.blueGrey)),
              const SizedBox(width: 8),
              Icon(
                _isOverlayVisible ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                color: Colors.blueGrey,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
