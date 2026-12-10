// lib/map+directions/custom_app_bar.dart

import 'package:flutter/material.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFF3EC9B4);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);

// ─────────────────────────────────────────────────────────────────────────────

class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  /// Seçilen şehrin city ID'sini döner.
  /// Normal ekranlar bunu globalCityId'ye yazar;
  /// create_route ekranı sadece local state'ine yazar — global kirlenmez.
  final void Function(int cityId) onCityChanged;

  /// GPS'ten otomatik çözümlenen ya da dropdown'dan seçilen şehir ID'si.
  /// Bu değer değiştiğinde dropdown kendi kendini günceller.
  final int? selectedCityId;

  const CustomAppBar({
    super.key,
    required this.onCityChanged,
    this.selectedCityId,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 8);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _cardColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              // Logo mark
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_teal, _tealLight],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.route_rounded,
                    color: Colors.white, size: 20),
              ),

              const SizedBox(width: 12),

              // City dropdown
              Expanded(
                child: _CityDropdown(
                  onCityChanged: onCityChanged,
                  selectedCityId: selectedCityId,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── City Pill ────────────────────────────────────────────────────────────────

/// Haritanın üstünde duran küçük şehir seçici (rota oluştur sayfası).
class CityPill extends StatelessWidget {
  final void Function(int cityId) onCityChanged;
  final int? selectedCityId;

  const CityPill({
    super.key,
    required this.onCityChanged,
    this.selectedCityId,
  });

  @override
  Widget build(BuildContext context) => _CityDropdown(
        onCityChanged: onCityChanged,
        selectedCityId: selectedCityId,
        pill: true,
      );
}

// ─── City Dropdown ────────────────────────────────────────────────────────────

class _CityDropdown extends StatefulWidget {
  final void Function(int cityId) onCityChanged;

  /// Dışarıdan gelir; değişince dropdown güncellenir (GPS auto-detect için).
  final int? selectedCityId;

  /// Beyaz, gölgeli, içeriği kadar geniş görünüm.
  final bool pill;

  const _CityDropdown({
    required this.onCityChanged,
    this.selectedCityId,
    this.pill = false,
  });

  @override
  State<_CityDropdown> createState() => _CityDropdownState();
}

class _CityDropdownState extends State<_CityDropdown> {
  String? _selected;

  // cityId → cityName reverse map (bir kez oluşturulur)
  static final Map<int, String> _idToName = {
    for (final e in cityNameToId.entries) e.value: e.key,
  };

  @override
  void initState() {
    super.initState();
    _syncFromId(widget.selectedCityId);
  }

  @override
  void didUpdateWidget(_CityDropdown old) {
    super.didUpdateWidget(old);
    // Dışarıdan gelen cityId değişince (GPS çözünce) dropdown güncelle
    if (old.selectedCityId != widget.selectedCityId) {
      _syncFromId(widget.selectedCityId);
    }
  }

  void _syncFromId(int? cityId) {
    if (cityId == null) return;
    final name = _idToName[cityId];
    if (name != null && name != _selected) {
      setState(() => _selected = name);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.pill) {
      final name = _selected;
      return GestureDetector(
        onTap: () => _openSheet(context),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: _cardColor,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.16),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.location_city_rounded, color: _teal, size: 17),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  name != null
                      ? name[0].toUpperCase() + name.substring(1)
                      : 'Şehir seçin',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.keyboard_arrow_down_rounded,
                  color: _textMuted, size: 19),
            ],
          ),
        ),
      );
    }
    return GestureDetector(
      onTap: () => _openSheet(context),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: _tealPale,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _tealMid, width: 1),
        ),
        child: Row(
          children: [
            const Icon(Icons.location_city_rounded, color: _teal, size: 16),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _selected != null
                    ? _selected![0].toUpperCase() + _selected!.substring(1)
                    : 'Şehir seçin',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight:
                      _selected != null ? FontWeight.w600 : FontWeight.w400,
                  color: _selected != null ? _teal : _textMuted,
                  letterSpacing: -0.2,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Icon(Icons.keyboard_arrow_down_rounded,
                color: _teal, size: 18),
          ],
        ),
      ),
    );
  }

  void _openSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _CityPickerSheet(
        selected: _selected,
        onSelect: (city) {
          setState(() => _selected = city);
          // ─── DEĞİŞİKLİK ───────────────────────────────────────────────────
          // globalCityId'ye BURADA dokunmuyoruz.
          // City ID'yi callback ile caller'a iletiyoruz;
          // ne yapacağına caller karar verir:
          //   • normal ekranlar → globalCityId = cityId yazar
          //   • create_route   → sadece _currentCityId'yi günceller
          // ─────────────────────────────────────────────────────────────────
          widget.onCityChanged(cityNameToId[city]!);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content:
                  Text('${city[0].toUpperCase()}${city.substring(1)} seçildi'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: _textPrimary,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          );
        },
      ),
    );
  }
}

// ─── City Picker Bottom Sheet ─────────────────────────────────────────────────

class _CityPickerSheet extends StatefulWidget {
  final String? selected;
  final void Function(String) onSelect;

  const _CityPickerSheet({required this.selected, required this.onSelect});

  @override
  State<_CityPickerSheet> createState() => _CityPickerSheetState();
}

class _CityPickerSheetState extends State<_CityPickerSheet> {
  final TextEditingController _search = TextEditingController();
  List<String> _filtered = [];

  @override
  void initState() {
    super.initState();
    _filtered = cityNameToId.keys.toList();
    _search.addListener(() {
      final q = _search.text.toLowerCase();
      setState(() {
        _filtered = cityNameToId.keys
            .where((c) => c.toLowerCase().contains(q))
            .toList();
      });
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.70,
      decoration: const BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          // Handle
          const SizedBox(height: 12),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: _border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  width: 3,
                  height: 36,
                  margin: const EdgeInsets.only(top: 4),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_teal, _tealLight],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'EXPLORE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 3.0,
                        color: _teal.withOpacity(0.7),
                      ),
                    ),
                    const Text(
                      'Select City',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: _textPrimary,
                        letterSpacing: -0.8,
                        height: 1.0,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Search bar
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFFF4F6F8),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: TextField(
                controller: _search,
                style: const TextStyle(fontSize: 14, color: _textPrimary),
                decoration: InputDecoration(
                  hintText: 'Search city...',
                  hintStyle: const TextStyle(color: _textMuted, fontSize: 14),
                  prefixIcon: const Icon(Icons.search_rounded,
                      color: _textMuted, size: 18),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),

          // Divider
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Divider(height: 1, color: _border),
          ),

          // City list
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: _filtered.length,
              itemBuilder: (_, i) {
                final city = _filtered[i];
                final label = city[0].toUpperCase() + city.substring(1);
                final isSelected = city == widget.selected;

                return GestureDetector(
                  onTap: () {
                    widget.onSelect(city);
                    Navigator.pop(context);
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 13),
                    decoration: BoxDecoration(
                      color: isSelected ? _tealPale : _cardColor,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected ? _tealMid : _border,
                        width: 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isSelected
                              ? Icons.location_on_rounded
                              : Icons.location_city_outlined,
                          color: isSelected ? _teal : _textMuted,
                          size: 18,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isSelected ? _teal : _textPrimary,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        if (isSelected)
                          const Icon(Icons.check_rounded,
                              color: _teal, size: 18),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
