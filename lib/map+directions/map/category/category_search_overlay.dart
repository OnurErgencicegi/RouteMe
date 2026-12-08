// 📁 lib/map+directions/map/category_search_overlay.dart
//
// DEĞİŞİKLİKLER:
//
// 1. onSelectionConfirmed → onSelectionChanged(Set<int> newSelectedIds)
//    Overlay açıldığında başlangıç seçimi snapshot alınır.
//    Kapanırken yeni seçim set olarak callback'e geçirilir.
//    Diff hesabı map.dart'ta yapılır (_onCategorySelectionChanged).
//
// 2. Değişiklik yoksa (aynı set) callback'e hâlâ set geçilir —
//    map.dart diff hesaplar ve early-return yapar. Overlay tarafında
//    "değişiklik var mı" kontrolü gerekmez.

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:routeappyeni/map+directions/map/category/types.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFF3EC9B4);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF7F5F2);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

// ─────────────────────────────────────────────────────────────────────────────

class CategorySearchOverlay extends StatefulWidget {
  /// Overlay kapandığında seçili category id'lerin tamamı geçirilir.
  /// Diff hesabı (eklenen/çıkarılan) map.dart'ta yapılır.
  final void Function(Set<int> selectedIds) onSelectionChanged;

  const CategorySearchOverlay({
    Key? key,
    required this.onSelectionChanged,
  }) : super(key: key);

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

  // ── Diff tracking: overlay açılırken snapshot alınır ──────────────────────
  Set<int> _snapshotOnOpen = {};

  @override
  void initState() {
    super.initState();
    _loadSelections();
  }

  Future<void> _loadSelections() async {
    final Map<int, bool> selections = {};
    for (final category in categories) {
      final value = await _storage.read(key: 'category_${category.id}');
      selections[category.id] = value == null ? true : value == 'true';
    }
    setState(() {
      _selectedCategories = selections;
      _isLoading = false;
    });
  }

  Future<void> _onCategoryChanged(int categoryId, bool newValue) async {
    setState(() => _selectedCategories[categoryId] = newValue);
    await _storage.write(
        key: 'category_$categoryId', value: newValue.toString());
  }

  Future<void> _onCategoryTypeChanged(
      List<Category> relatedCategories, bool newValue) async {
    setState(() {
      for (final cat in relatedCategories) {
        _selectedCategories[cat.id] = newValue;
      }
    });
    for (final cat in relatedCategories) {
      await _storage.write(
          key: 'category_${cat.id}', value: newValue.toString());
    }
  }

  bool _isAllSelected(List<Category> related) =>
      related.every((cat) => _selectedCategories[cat.id] == true);

  // ── Şu anki seçim set olarak ───────────────────────────────────────────────
  Set<int> get _currentSelectedIds => _selectedCategories.entries
      .where((e) => e.value)
      .map((e) => e.key)
      .toSet();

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
            elevation: 0,
            color: Colors.transparent,
            child: Container(
              decoration: BoxDecoration(
                color: _cardColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 24,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(color: _teal))
                    : StatefulBuilder(
                        builder: (context, setOverlayState) {
                          return Column(
                            children: [
                              // Panel header
                              Container(
                                padding:
                                    const EdgeInsets.fromLTRB(18, 14, 14, 14),
                                decoration: const BoxDecoration(
                                  color: _cardColor,
                                  border: Border(
                                      bottom:
                                          BorderSide(color: _border, width: 1)),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 3,
                                      height: 24,
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          colors: [_teal, _tealLight],
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                        ),
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    const Text(
                                      'Kategoriler',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: _textPrimary,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    const Spacer(),
                                    GestureDetector(
                                      onTap: _toggleOverlay,
                                      child: Container(
                                        width: 32,
                                        height: 32,
                                        decoration: BoxDecoration(
                                          color: _bgColor,
                                          borderRadius:
                                              BorderRadius.circular(9),
                                          border: Border.all(
                                              color: _border, width: 1),
                                        ),
                                        child: const Icon(Icons.close_rounded,
                                            size: 16, color: _textMuted),
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              // Category list
                              Expanded(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 6, horizontal: 8),
                                  child: Column(
                                    children: categoryTypes.map((type) {
                                      final isExpanded =
                                          _expandedCategoryTypeIds
                                              .contains(type.id);
                                      final relatedCategories = categories
                                          .where((c) =>
                                              c.categoryTypeId == type.id)
                                          .toList();
                                      final isTypeSelected =
                                          _isAllSelected(relatedCategories);

                                      return Container(
                                        margin:
                                            const EdgeInsets.only(bottom: 6),
                                        decoration: BoxDecoration(
                                          color: _bgColor,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(color: _border),
                                        ),
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          child: ExpansionTile(
                                            key: Key(type.id.toString()),
                                            tilePadding:
                                                const EdgeInsets.symmetric(
                                                    horizontal: 10),
                                            title: Row(
                                              children: [
                                                Transform.scale(
                                                  scale: 0.85,
                                                  child: Checkbox(
                                                    value: isTypeSelected,
                                                    activeColor: _teal,
                                                    shape:
                                                        RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              4),
                                                    ),
                                                    onChanged: (val) {
                                                      if (val == null) return;
                                                      setOverlayState(() {
                                                        _onCategoryTypeChanged(
                                                            relatedCategories,
                                                            val);
                                                      });
                                                    },
                                                  ),
                                                ),
                                                Expanded(
                                                  child: Text(
                                                    type.name,
                                                    style: const TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: _textPrimary,
                                                      letterSpacing: -0.2,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            initiallyExpanded: isExpanded,
                                            iconColor: _textMuted,
                                            collapsedIconColor: _textMuted,
                                            onExpansionChanged: (expanded) {
                                              setOverlayState(() {
                                                if (expanded) {
                                                  _expandedCategoryTypeIds
                                                      .add(type.id);
                                                } else {
                                                  _expandedCategoryTypeIds
                                                      .remove(type.id);
                                                }
                                              });
                                            },
                                            children: relatedCategories
                                                .map((category) {
                                              bool selected =
                                                  _selectedCategories[
                                                          category.id] ??
                                                      true;
                                              return CheckboxListTile(
                                                dense: true,
                                                title: Text(
                                                  category.name,
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    color: _textPrimary,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                                secondary: Container(
                                                  width: 28,
                                                  height: 28,
                                                  decoration: BoxDecoration(
                                                    color: _tealPale,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            7),
                                                  ),
                                                  child: Icon(category.icon,
                                                      size: 15, color: _teal),
                                                ),
                                                value: selected,
                                                activeColor: _teal,
                                                checkboxShape:
                                                    RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                                onChanged: (val) {
                                                  if (val == null) return;
                                                  setOverlayState(() {
                                                    _selectedCategories[
                                                        category.id] = val;
                                                  });
                                                  _onCategoryChanged(
                                                      category.id, val);
                                                },
                                                controlAffinity:
                                                    ListTileControlAffinity
                                                        .leading,
                                              );
                                            }).toList(),
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ),

                              // Uygula butonu
                              Container(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 10, 16, 12),
                                decoration: const BoxDecoration(
                                  color: _cardColor,
                                  border: Border(
                                      top:
                                          BorderSide(color: _border, width: 1)),
                                ),
                                child: GestureDetector(
                                  onTap: _toggleOverlay,
                                  child: Container(
                                    width: double.infinity,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: _teal,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Center(
                                      child: Text(
                                        'Uygula',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _toggleOverlay() {
    if (_isOverlayVisible) {
      // Overlay kapanıyor: şu anki seçimi callback'e geç
      _overlayEntry.remove();
      _isOverlayVisible = false;
      _expandedCategoryTypeIds.clear();

      // Seçim set'ini geç — diff map.dart'ta hesaplanır
      widget.onSelectionChanged(_currentSelectedIds);
    } else {
      // Overlay açılıyor: snapshot al
      _snapshotOnOpen = _currentSelectedIds;
      debugPrint(
          '🏷️ Overlay açıldı. Başlangıç: ${_snapshotOnOpen.length} seçili');

      _overlayEntry = _createOverlayEntry();
      Overlay.of(context).insert(_overlayEntry);
      _isOverlayVisible = true;
    }
    setState(() {});
  }

  @override
  void dispose() {
    if (_isOverlayVisible) _overlayEntry.remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: GestureDetector(
        onTap: _toggleOverlay,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: _isOverlayVisible ? _tealPale : _bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _isOverlayVisible ? _tealMid : _border,
              width: _isOverlayVisible ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.tune_rounded,
                color: _isOverlayVisible ? _teal : _textMuted,
                size: 16,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  'Kategori Seç',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _isOverlayVisible ? _teal : _textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Icon(
                _isOverlayVisible
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                color: _isOverlayVisible ? _teal : _textMuted,
                size: 17,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
