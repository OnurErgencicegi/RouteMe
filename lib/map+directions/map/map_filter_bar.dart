import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:routeappyeni/map+directions/map/category/types.dart';

// Haritanın üstünde yüzen tuşlar: şehir kutusu, Mekânlar/Kişiler geçişi ve
// kategori çipleri. Hepsi aynı dil: beyaz yüzey, ince çerçeve, 12 köşe,
// 40 yükseklik; seçiliyken açık teal zemin ve teal yazı.

const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _border = Color(0xFFE6E9ED);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF8A9199);
const List<BoxShadow> _shadow = [
  BoxShadow(color: Color(0x1F000000), blurRadius: 8, offset: Offset(0, 2)),
];

enum MapFilterMode { places, people }

// ─── Şehir kutusu ─────────────────────────────────────────────────────────────

/// Bakılan şehrin adını gösterir; dokununca şehir araması açılır.
class MapCityPill extends StatelessWidget {
  final String name;
  final VoidCallback onTap;
  const MapCityPill({super.key, required this.name, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '$name, şehir değiştir',
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 40,
            padding: const EdgeInsets.only(left: 12, right: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
              boxShadow: _shadow,
            ),
            child: Row(children: [
              const Icon(Icons.search_rounded, size: 19, color: _textMuted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: _textPrimary,
                  ),
                ),
              ),
              const Icon(Icons.keyboard_arrow_down_rounded,
                  size: 20, color: _textMuted),
            ]),
          ),
        ),
      );
}

// ─── Mekânlar / Kişiler ───────────────────────────────────────────────────────

class MapModeToggle extends StatelessWidget {
  final MapFilterMode mode;
  final void Function(MapFilterMode) onSelect;
  const MapModeToggle({super.key, required this.mode, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
        boxShadow: _shadow,
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PillButton(
            label: 'Mekânlar',
            icon: Icons.place_rounded,
            isActive: mode == MapFilterMode.places,
            onTap: () => onSelect(MapFilterMode.places),
          ),
          const SizedBox(width: 3),
          _PillButton(
            label: 'Kişiler',
            icon: Icons.people_alt_rounded,
            isActive: mode == MapFilterMode.people,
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
      behavior: HitTestBehavior.opaque,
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

// ─── Kategori çipleri ─────────────────────────────────────────────────────────

class _Group {
  final int typeId;
  final String label;
  final IconData icon;
  const _Group(this.typeId, this.label, this.icon);
}

/// Altı genel başlık; her biri kendi alt türlerinin tamamını kapsar.
const List<_Group> _groups = [
  _Group(1, 'Tarih', Icons.account_balance_rounded),
  _Group(2, 'Doğa', Icons.park_rounded),
  _Group(6, 'Yemek', Icons.restaurant_rounded),
  _Group(3, 'Çarşı', Icons.storefront_rounded),
  _Group(4, 'Sanat', Icons.palette_rounded),
  _Group(5, 'Eğlence', Icons.attractions_rounded),
];

/// Kategori tuşu ve açılan paneli. Panelde altı genel başlık vardır; her biri
/// tek dokunuşla seçilir ve kendi alt türlerinin tamamını kapsar. Hiçbiri
/// seçili değilse hepsi görünür; harita dokunur dokunmaz değişir ("Uygula"
/// yok). Seçim eski kategori listesiyle aynı yerde saklanır (`category_<id>`),
/// çünkü haritanın ilk yüklemesi oradan okur. Rota oluşturmayı etkilemez.
class MapCategoryBar extends StatefulWidget {
  /// Kategori tuşunun yanında duran tuş (Görülmeye değer).
  final Widget? trailing;
  final bool open;
  final ValueChanged<bool> onOpenChanged;
  final void Function(Set<int> selectedCategoryIds) onSelectionChanged;

  const MapCategoryBar({
    super.key,
    this.trailing,
    required this.open,
    required this.onOpenChanged,
    required this.onSelectionChanged,
  });

  @override
  State<MapCategoryBar> createState() => _MapCategoryBarState();
}

class _MapCategoryBarState extends State<MapCategoryBar> {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  /// Seçili başlıklar (boş = hepsi). Satır gizlenip yeniden açıldığında
  /// (Kişiler modu, şehir araması) diskten okumayı beklemeden doğru başlar.
  static Set<int>? _cache;

  Set<int> _active = _cache ?? {};

  @override
  void initState() {
    super.initState();
    if (_cache == null) _load();
  }

  Set<int> _idsFor(Set<int> groups) => {
        for (final c in categories)
          if (groups.isEmpty || groups.contains(c.categoryTypeId)) c.id
      };

  Future<void> _load() async {
    final values = await Future.wait(
        [for (final c in categories) _storage.read(key: 'category_${c.id}')]);
    final stored = <int, bool?>{
      for (var i = 0; i < categories.length; i++)
        categories[i].id: values[i] == null ? null : values[i] == 'true'
    };
    var groups = <int>{};
    if (stored.values.any((v) => v != null)) {
      groups = {
        for (final c in categories)
          if (stored[c.id] ?? true) c.categoryTypeId
      };
      if (groups.length == _groups.length) groups = {};
    }
    // Eski listeden kalan, başlıklara uymayan seçim (ör. yalnızca müzeler)
    // başlık düzeyine yuvarlanır.
    final want = _idsFor(groups);
    final aligned = groups.isEmpty
        ? stored.values.every((v) => v == null)
        : categories.every((c) => stored[c.id] == want.contains(c.id));
    _cache = groups;
    if (!mounted) return;
    setState(() => _active = groups);
    if (!aligned) {
      _persist(groups);
      widget.onSelectionChanged(want);
    }
  }

  Future<void> _persist(Set<int> groups) async {
    if (groups.isEmpty) {
      await Future.wait([
        for (final c in categories) _storage.delete(key: 'category_${c.id}')
      ]);
      return;
    }
    await Future.wait([
      for (final c in categories)
        _storage.write(
            key: 'category_${c.id}',
            value: groups.contains(c.categoryTypeId).toString())
    ]);
  }

  void _apply(Set<int> next) {
    if (next.length == _groups.length) next = {};
    _cache = next;
    setState(() => _active = next);
    widget.onSelectionChanged(_idsFor(next));
    _persist(next);
  }

  void _toggle(int typeId) {
    HapticFeedback.selectionClick();
    final next = {..._active};
    if (!next.remove(typeId)) next.add(typeId);
    _apply(next);
  }

  String get _buttonLabel {
    if (_active.isEmpty) return 'Kategori';
    if (_active.length == 1) {
      return _groups.firstWhere((g) => g.typeId == _active.first).label;
    }
    return 'Kategori · ${_active.length}';
  }

  @override
  Widget build(BuildContext context) {
    final lit = widget.open || _active.isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            Semantics(
              button: true,
              expanded: widget.open,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onOpenChanged(!widget.open);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 40,
                  padding: const EdgeInsets.only(left: 12, right: 8),
                  decoration: BoxDecoration(
                    color: lit ? _tealPale : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: lit ? _tealMid : _border),
                    boxShadow: _shadow,
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.tune_rounded,
                        size: 17, color: lit ? _teal : _textPrimary),
                    const SizedBox(width: 7),
                    Text(_buttonLabel,
                        style: TextStyle(
                            fontSize: 13,
                            letterSpacing: -0.2,
                            fontWeight: lit ? FontWeight.w700 : FontWeight.w600,
                            color: lit ? _teal : _textPrimary)),
                    const SizedBox(width: 2),
                    AnimatedRotation(
                      turns: widget.open ? 0.5 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: Icon(Icons.keyboard_arrow_down_rounded,
                          size: 20, color: lit ? _teal : _textMuted),
                    ),
                  ]),
                ),
              ),
            ),
            if (widget.trailing != null) ...[
              const SizedBox(width: 8),
              widget.trailing!,
            ],
          ]),
        ),
        if (widget.open)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _border),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x29000000),
                    blurRadius: 18,
                    offset: Offset(0, 6)),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 28,
                  child: Row(children: [
                    Expanded(
                      child: Text(
                        _active.isEmpty
                            ? 'Hepsi görünüyor'
                            : 'Yalnızca seçtiklerin görünüyor',
                        style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _textMuted),
                      ),
                    ),
                    if (_active.isNotEmpty)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _apply({});
                        },
                        child: const Padding(
                          padding:
                              EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                          child: Text('Temizle',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: _teal)),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 6),
                for (var r = 0; r < _groups.length; r += 3) ...[
                  if (r > 0) const SizedBox(height: 8),
                  Row(children: [
                    for (var i = r; i < r + 3; i++) ...[
                      if (i > r) const SizedBox(width: 8),
                      Expanded(
                        child: MapChip(
                          label: _groups[i].label,
                          icon: _groups[i].icon,
                          active: _active.contains(_groups[i].typeId),
                          flat: true,
                          onTap: () => _toggle(_groups[i].typeId),
                        ),
                      ),
                    ],
                  ]),
                ],
              ],
            ),
          ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class MapChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;

  /// Panel içindeki hali: gölgesiz ve ortalanmış.
  final bool flat;
  final VoidCallback onTap;
  const MapChip({
    super.key,
    required this.label,
    required this.icon,
    required this.active,
    this.flat = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: active,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: active ? _tealPale : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: active ? _tealMid : _border),
              boxShadow: flat ? null : _shadow,
            ),
            child: Row(
                mainAxisSize: flat ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 17, color: active ? _teal : _textPrimary),
                  const SizedBox(width: 6),
                  Text(label,
                      style: TextStyle(
                          fontSize: 13,
                          letterSpacing: -0.2,
                          fontWeight:
                              active ? FontWeight.w700 : FontWeight.w600,
                          color: active ? _teal : _textPrimary)),
                ]),
          ),
        ),
      );
}
