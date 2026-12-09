import 'package:flutter/material.dart';
import 'package:routeappyeni/map+directions/map/category/category_search_overlay.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF4F6F8);
const _border = Color(0xFFE6E9ED);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

// ─────────────────────────────────────────────────────────────────────────────

enum MapFilterMode { places, people }

class MapFilterBar extends StatefulWidget {
  final void Function(Set<int> selectedIds) onCategorySelectionChanged;
  final void Function(MapFilterMode mode)? onModeChanged;

  const MapFilterBar({
    Key? key,
    required this.onCategorySelectionChanged,
    this.onModeChanged,
  }) : super(key: key);

  @override
  State<MapFilterBar> createState() => MapFilterBarState();
}

// [DEĞİŞİKLİK] State public — GlobalKey ile dışarıdan resetToPlaces() çağrılabilir
class MapFilterBarState extends State<MapFilterBar> {
  MapFilterMode _activeMode = MapFilterMode.places;

  // ── Dışarıdan çağrılır: şehir değişince map.dart tetikler ─────────────────
  void resetToPlaces() {
    if (_activeMode == MapFilterMode.places) return;
    setState(() => _activeMode = MapFilterMode.places);
    // onModeChanged'i tetikleme — bu sadece görsel reset,
    // map.dart _onCitySelected zaten tam refetch yapıyor.
  }

  void _selectMode(MapFilterMode mode) {
    if (_activeMode == mode) return;
    setState(() => _activeMode = mode);
    widget.onModeChanged?.call(mode);
  }

  // [DEĞİŞİKLİK] Kategori değişince → otomatik Mekanlar'a geç
  void _onCategoryChanged(Set<int> selectedIds) {
    widget.onCategorySelectionChanged(selectedIds);
    // Kişiler modundayken kategori overlay'ı kullanıldıysa Mekanlar'a dön
    if (_activeMode == MapFilterMode.people) {
      setState(() => _activeMode = MapFilterMode.places);
      widget.onModeChanged?.call(MapFilterMode.places);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Flexible: dar ekranda / büyük yazıda düğme daralır, metin "…" ile kısalır
        Flexible(
          child: CategorySearchOverlay(
            onSelectionChanged: _onCategoryChanged, // [DEĞİŞİKLİK]
          ),
        ),
        const SizedBox(width: 8),
        _TogglePill(
          activeMode: _activeMode,
          onSelect: _selectMode,
        ),
      ],
    );
  }
}

// ─── Toggle Pill ──────────────────────────────────────────────────────────────

class _TogglePill extends StatelessWidget {
  final MapFilterMode activeMode;
  final void Function(MapFilterMode) onSelect;

  const _TogglePill({required this.activeMode, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border, width: 1),
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PillButton(
            label: 'Mekânlar',
            icon: Icons.place_rounded,
            isActive: activeMode == MapFilterMode.places,
            onTap: () => onSelect(MapFilterMode.places),
          ),
          const SizedBox(width: 3),
          _PillButton(
            label: 'Kişiler',
            icon: Icons.people_alt_rounded,
            isActive: activeMode == MapFilterMode.people,
            onTap: () => onSelect(MapFilterMode.people),
          ),
        ],
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  const _PillButton({
    required this.label,
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: isActive ? _tealPale : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: isActive ? _tealMid : Colors.transparent,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: isActive ? _teal : _textMuted),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                color: isActive ? _teal : _textPrimary,
                letterSpacing: -0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
