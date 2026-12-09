import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';

/// "Buradaydım" listesinin yol günlüğü görünümü.
///
/// Uğranan yerler ülke → şehir kutuları yerine gün gün, bir rotanın durakları
/// gibi alt alta dizilir: solda kesikli çizgi ve durak noktası, sağda o günün
/// mekânları. Fotoğrafı olan mekân kart, olmayan küçük etiket olur.
/// Aynı gün aynı yere birden çok uğrayış tek mekân olarak görünür ("2 kez").

const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFF4F8F7);
const _line = Color(0xFFBFE6DF);
const _chipBg = Color(0xFFF3F4F5);
const _ink = Color(0xFF12201E);
const _muted = Color(0xFF8E9895);

const _months = [
  'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
  'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
];

/// Tarih iki biçimde gelebiliyor: ISO ya da "23/05/2026 12:48".
DateTime? _parseDate(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  final iso = DateTime.tryParse(s);
  if (iso != null) return iso.toLocal();
  final m =
      RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})(?:\s+(\d{1,2}):(\d{2}))?')
          .firstMatch(s);
  if (m == null) return null;
  final month = int.parse(m.group(2)!);
  if (month < 1 || month > 12) return null;
  return DateTime(
    int.parse(m.group(3)!),
    month,
    int.parse(m.group(1)!),
    int.tryParse(m.group(4) ?? '') ?? 0,
    int.tryParse(m.group(5) ?? '') ?? 0,
  );
}

String _trUpper(String s) =>
    s.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();

class _Place {
  final ActivityModel activity; // o günkü en son uğrayış
  int visits = 1;
  _Place(this.activity);

  bool get hasPhoto => activity.placeImageUrl.trim().isNotEmpty;
}

class _Day {
  final DateTime? date;
  final int? cityId;
  final String city;
  final List<_Place> places = [];
  _Day(this.date, this.cityId, this.city);
}

class VisitedJournal extends StatefulWidget {
  final List<ActivityModel> activities;
  final String Function(int? cityId) cityNameOf;
  final void Function(ActivityModel) onPlaceTap;

  /// Verilirse mekâna uzun basınca silme onayı açılır (kendi profilin).
  final Future<void> Function(ActivityModel)? onPlaceDelete;
  final ScrollController? controller;

  const VisitedJournal({
    super.key,
    required this.activities,
    required this.cityNameOf,
    required this.onPlaceTap,
    this.onPlaceDelete,
    this.controller,
  });

  @override
  State<VisitedJournal> createState() => _VisitedJournalState();
}

class _VisitedJournalState extends State<VisitedJournal> {
  int? _cityFilter; // null = Tümü
  List<_Day> _days = [];
  List<MapEntry<int, int>> _cityCounts = []; // cityId → mekân sayısı
  int _placeCount = 0;
  int _dayCount = 0;

  @override
  void initState() {
    super.initState();
    _rebuild();
  }

  @override
  void didUpdateWidget(covariant VisitedJournal old) {
    super.didUpdateWidget(old);
    if (old.activities != widget.activities ||
        old.activities.length != widget.activities.length) {
      _rebuild();
    }
  }

  Object _placeKey(ActivityModel a) => a.coordId ?? a.placeName;

  void _rebuild() {
    final dated = widget.activities
        .map((a) => MapEntry(a, _parseDate(a.createdAt)))
        .toList()
      ..sort((x, y) {
        final dx = x.value, dy = y.value;
        if (dx == null && dy == null) return 0;
        if (dx == null) return 1; // tarihsizler sona
        if (dy == null) return -1;
        return dy.compareTo(dx); // yeni olan üstte
      });

    final days = <String, _Day>{};
    final allPlaces = <Object>{};
    final allDates = <String>{};
    final perCity = <int, Set<Object>>{};

    for (final e in dated) {
      final a = e.key;
      final d = e.value;
      final dateKey = d == null ? 'x' : '${d.year}-${d.month}-${d.day}';
      final key = '$dateKey|${a.cityId}';
      final day = days.putIfAbsent(
        key,
        () => _Day(
          d == null ? null : DateTime(d.year, d.month, d.day),
          a.cityId,
          widget.cityNameOf(a.cityId),
        ),
      );
      final pk = _placeKey(a);
      final existing =
          day.places.where((p) => _placeKey(p.activity) == pk).toList();
      if (existing.isEmpty) {
        day.places.add(_Place(a));
      } else {
        existing.first.visits++;
      }
      allPlaces.add(pk);
      if (d != null) allDates.add(dateKey);
      if (a.cityId != null) {
        perCity.putIfAbsent(a.cityId!, () => {}).add(pk);
      }
    }

    for (final day in days.values) {
      // Fotoğraflılar öne: kartlar onlardan seçilir.
      final photo = day.places.where((p) => p.hasPhoto).toList();
      final rest = day.places.where((p) => !p.hasPhoto).toList();
      day.places
        ..clear()
        ..addAll(photo)
        ..addAll(rest);
    }

    final cities = perCity.entries
        .map((e) => MapEntry(e.key, e.value.length))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    _days = days.values.toList();
    _cityCounts = cities;
    _placeCount = allPlaces.length;
    _dayCount = allDates.length;
    if (_cityFilter != null && !perCity.containsKey(_cityFilter)) {
      _cityFilter = null;
    }
  }

  String _cityLabel(int? id) {
    final n = widget.cityNameOf(id);
    // Şehir adları veride Türkçe harfsiz duruyor; en sık görülenleri düzelt.
    return switch (n) {
      'Istanbul' => 'İstanbul',
      'Izmir' => 'İzmir',
      _ => n,
    };
  }

  @override
  Widget build(BuildContext context) {
    final days = _cityFilter == null
        ? _days
        : _days.where((d) => d.cityId == _cityFilter).toList();

    return ListView.builder(
      controller: widget.controller,
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 32),
      itemCount: days.length + 2,
      itemBuilder: (_, i) {
        if (i == 0) return _stats();
        if (i == 1) return _cityChips();
        final day = days[i - 2];
        return _DayBlock(
          key: ValueKey('${day.date}|${day.cityId}'),
          day: day,
          cityLabel: _cityLabel(day.cityId),
          isLast: i == days.length + 1,
          onTap: widget.onPlaceTap,
          onLongPress:
              widget.onPlaceDelete == null ? null : _confirmDelete,
        );
      },
    );
  }

  Future<void> _confirmDelete(ActivityModel a) async {
    final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16)),
            title: const Text('Paylaşımı sil',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            content: Text(
                '"${a.placeName}" paylaşımı, beğenileri ve yorumlarıyla birlikte kalıcı olarak silinecek.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Vazgeç'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Sil',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ) ??
        false;
    if (ok) await widget.onPlaceDelete?.call(a);
  }

  Widget _stats() {
    Widget cell(String value, String label, {bool divider = true}) => Expanded(
          child: Container(
            decoration: BoxDecoration(
              border: divider
                  ? const Border(
                      right: BorderSide(color: Color(0xFFE1EAE8), width: 1))
                  : null,
            ),
            child: Column(
              children: [
                Text(value,
                    style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: _ink,
                        letterSpacing: -0.5)),
                const SizedBox(height: 1),
                Text(label,
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _muted)),
              ],
            ),
          ),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 0, 18, 10),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: _tealPale,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          cell('$_placeCount', 'mekân'),
          cell('${_cityCounts.length}', 'şehir'),
          cell('$_dayCount', 'gün yolda', divider: false),
        ],
      ),
    );
  }

  Widget _cityChips() {
    if (_cityCounts.length < 2) return const SizedBox(height: 4);
    Widget chip(String label, bool on, VoidCallback onTap) => GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            margin: const EdgeInsets.only(right: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: on ? _ink : _chipBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(label,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: on ? Colors.white : const Color(0xFF6B7673))),
          ),
        );
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(18, 0, 12, 14),
        children: [
          chip('Tümü $_placeCount', _cityFilter == null,
              () => setState(() => _cityFilter = null)),
          for (final c in _cityCounts)
            chip('${_cityLabel(c.key)} ${c.value}', _cityFilter == c.key,
                () => setState(() => _cityFilter = c.key)),
        ],
      ),
    );
  }
}

// ─── Bir gün (durak) ──────────────────────────────────────────────────────────

class _DayBlock extends StatefulWidget {
  final _Day day;
  final String cityLabel;
  final bool isLast;
  final void Function(ActivityModel) onTap;
  final void Function(ActivityModel)? onLongPress;

  const _DayBlock({
    super.key,
    required this.day,
    required this.cityLabel,
    required this.isLast,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  State<_DayBlock> createState() => _DayBlockState();
}

class _DayBlockState extends State<_DayBlock> {
  static const _maxCards = 4;
  static const _maxChips = 8;
  bool _showAll = false;

  String get _dateLabel {
    final d = widget.day.date;
    if (d == null) return 'Tarihsiz';
    final sameYear = d.year == DateTime.now().year;
    return '${d.day} ${_months[d.month - 1]}${sameYear ? '' : ' ${d.year}'}';
  }

  @override
  Widget build(BuildContext context) {
    final places = widget.day.places;
    final cards = places.where((p) => p.hasPhoto).take(_maxCards).toList();
    final chips = places.where((p) => !cards.contains(p)).toList();
    final shownChips =
        _showAll ? chips : chips.take(_maxChips).toList();
    final hidden = chips.length - shownChips.length;

    return CustomPaint(
      painter: _RailPainter(isLast: widget.isLast),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(44, 0, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(_dateLabel,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _ink)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(_trUpper(widget.cityLabel),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.3,
                          color: _teal)),
                ),
                Text('${places.length} mekân',
                    style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFA3ABA8))),
              ],
            ),
            const SizedBox(height: 8),
            ..._cardRows(cards),
            if (shownChips.isNotEmpty || hidden > 0)
              Padding(
                padding: EdgeInsets.only(top: cards.isEmpty ? 0 : 1),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in shownChips) _chip(p),
                    if (hidden > 0)
                      GestureDetector(
                        onTap: () => setState(() => _showAll = true),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: _teal.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text('+$hidden daha',
                              style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: _teal)),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Kartlar ikişerli sıralar hâlinde; tek kalan kart tüm genişliği alır.
  List<Widget> _cardRows(List<_Place> cards) {
    final rows = <Widget>[];
    for (var i = 0; i < cards.length; i += 2) {
      final pair = cards.skip(i).take(2).toList();
      final wideFirst = (i ~/ 2).isEven;
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: SizedBox(
          height: pair.length == 1 ? 112 : 132,
          child: Row(
            children: [
              Expanded(
                  flex: pair.length == 1 ? 1 : (wideFirst ? 31 : 20),
                  child: _card(pair[0])),
              if (pair.length == 2) ...[
                const SizedBox(width: 6),
                Expanded(flex: wideFirst ? 20 : 31, child: _card(pair[1])),
              ],
            ],
          ),
        ),
      ));
    }
    return rows;
  }

  Widget _card(_Place p) {
    final a = p.activity;
    return GestureDetector(
      onTap: () => widget.onTap(a),
      onLongPress:
          widget.onLongPress == null ? null : () => widget.onLongPress!(a),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CachedNetworkImage(
              imageUrl: a.placeImageUrl.trim(),
              fit: BoxFit.cover,
              placeholder: (_, __) => Container(color: _tealPale),
              errorWidget: (_, __, ___) => Container(
                color: _tealPale,
                child: const Icon(Icons.place_rounded, color: _teal, size: 26),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.45, 1.0],
                  colors: [Colors.transparent, Color(0xA6000000)],
                ),
              ),
            ),
            Positioned(
              left: 10,
              right: 8,
              bottom: 8,
              child: Text(a.placeName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      height: 1.2)),
            ),
            if (p.visits > 1)
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.45),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text('${p.visits} kez',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chip(_Place p) {
    final a = p.activity;
    return GestureDetector(
      onTap: () => widget.onTap(a),
      onLongPress:
          widget.onLongPress == null ? null : () => widget.onLongPress!(a),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: _chipBg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.place_rounded, size: 13, color: _teal),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                p.visits > 1 ? '${a.placeName} · ${p.visits} kez' : a.placeName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF3E4A47)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Soldaki kesikli rota çizgisi ve gün başındaki durak noktası.
class _RailPainter extends CustomPainter {
  final bool isLast;
  const _RailPainter({required this.isLast});

  @override
  void paint(Canvas canvas, Size size) {
    const x = 25.0;
    const dotY = 9.0;
    final line = Paint()
      ..color = _line
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    final end = isLast ? size.height - 18 : size.height;
    for (double y = dotY; y < end; y += 9) {
      canvas.drawLine(Offset(x, y), Offset(x, (y + 4).clamp(0, end)), line);
    }
    canvas.drawCircle(const Offset(x, dotY), 9, Paint()..color = _teal);
    canvas.drawCircle(const Offset(x, dotY), 6.5, Paint()..color = Colors.white);
    canvas.drawCircle(const Offset(x, dotY), 4.5, Paint()..color = _teal);
  }

  @override
  bool shouldRepaint(covariant _RailPainter old) => old.isLast != isLast;
}
