import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:routeappyeni/map+directions/map/category/types.dart'; // categoryTypes ve categories

class CategorySearchOverlay extends StatefulWidget {
  final VoidCallback onSelectionConfirmed;

  const CategorySearchOverlay({Key? key, required this.onSelectionConfirmed})
      : super(key: key);

  @override
  _CategorySearchOverlayState createState() => _CategorySearchOverlayState();
}

class _CategorySearchOverlayState extends State<CategorySearchOverlay> {
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  Map<int, bool> _selectedCategories = {};

  late OverlayEntry _overlayEntry;
  bool _isOverlayVisible = false;
  final LayerLink _layerLink = LayerLink();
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
      selections[category.id] = value == null ? true : value == 'true';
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

  Future<void> _onCategoryTypeChanged(
      List<Category> relatedCategories, bool newValue) async {
    setState(() {
      for (var cat in relatedCategories) {
        _selectedCategories[cat.id] = newValue;
      }
    });

    for (var cat in relatedCategories) {
      await _storage.write(
          key: 'category_${cat.id}', value: newValue.toString());
    }
  }

  bool _isAllSelected(List<Category> related) =>
      related.every((cat) => _selectedCategories[cat.id] == true);

  OverlayEntry _createOverlayEntry() {
    final size = MediaQuery.of(context).size;

    return OverlayEntry(
      builder: (context) => Positioned(
        width: size.width,
        top: 0,
        height: size.height * 0.5,
        child: CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          offset: const Offset(0, 50),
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

                                  final isTypeSelected =
                                      _isAllSelected(relatedCategories);

                                  return ExpansionTile(
                                    key: Key(type.id.toString()),
                                    title: Row(
                                      children: [
                                        Checkbox(
                                          value: isTypeSelected,
                                          onChanged: (val) {
                                            if (val == null) return;
                                            setOverlayState(() {
                                              _onCategoryTypeChanged(
                                                  relatedCategories, val);
                                            });
                                          },
                                        ),
                                        Expanded(
                                          child: Text(
                                            type.name,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold),
                                          ),
                                        ),
                                      ],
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
                            child: const Center(child: Text('Kapat')),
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
      _expandedCategoryTypeIds.clear();

      // Overlay kapandığında callback tetikleniyor
      widget.onSelectionConfirmed();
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
              const SizedBox(width: 6),
              const Text('Kategori Seç',
                  style: TextStyle(
                    color: Color.fromARGB(255, 24, 21, 21),
                    fontSize: 15,
                  )),
              const SizedBox(width: 6),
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
