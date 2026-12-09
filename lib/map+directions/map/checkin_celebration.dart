// 📁 lib/map+directions/map/checkin_celebration.dart
//
// Bir yerde paylaşım yapıldıktan sonra açılan ekran: gezilen yeri onaylar,
// şehirdeki ilerlemeyi ve sıradaki en yakın görülmesi gereken yeri gösterir.

import 'dart:io';
import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:routeappyeni/achievements/achievements.dart';
import 'package:routeappyeni/auth/guest.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/map+directions/map/embedded_coords.dart';
import 'package:routeappyeni/map+directions/map/fetch_coords.dart'
    show fetchVisitedIds;
import 'package:routeappyeni/map+directions/map/map.dart';
import 'package:routeappyeni/theme/app_theme.dart';

class CheckinCelebrationPage extends StatefulWidget {
  /// Var olan bir yerde paylaşım yapıldıysa o yerin kimliği; kullanıcı yeni
  /// bir yer eklediyse null.
  final int? coordId;
  final String name;
  final String imageUrl;
  final double latitude;
  final double longitude;
  final int? cityId;

  /// Paylaşım zaten fotoğraflıysa fotoğraf ekleme kartı gösterilmez.
  final bool hasPhoto;

  /// Paylaşımdan hemen önce kullanıcının gezdiği yerler. Yeni açılan
  /// başarımlar bununla bulunur; alınamadıysa null.
  final VisitData? visitsBefore;

  const CheckinCelebrationPage({
    super.key,
    required this.coordId,
    required this.name,
    required this.imageUrl,
    required this.latitude,
    required this.longitude,
    required this.cityId,
    this.hasPhoto = false,
    this.visitsBefore,
  });

  @override
  State<CheckinCelebrationPage> createState() => _CheckinCelebrationPageState();
}

class _CheckinCelebrationPageState extends State<CheckinCelebrationPage> {
  bool _loading = true;

  /// Bu ekranda eklenen fotoğraf ve yükleme durumu.
  File? _photo;
  bool _uploading = false;

  /// Şehirdeki görülmesi gereken yer sayısı ve kullanıcının gezdikleri.
  int _mustTotal = 0;
  int _mustVisited = 0;

  /// Kullanıcının bu şehirde gezdiği toplam yer (sunucudan; alınamazsa null).
  int? _cityVisited;

  bool _isMustSee = false;
  List<Achievement> _newAchievements = const [];
  Map<String, dynamic>? _next;
  double? _nextKm;

  @override
  void initState() {
    super.initState();
    HapticFeedback.heavyImpact();
    _load();
  }

  /// Fotoğrafı az önceki paylaşıma ekler. Sunucu, aynı yere bir saat içinde
  /// gelen ikinci gönderimi yeni paylaşım açmadan mevcut kayda yazar.
  Future<void> _addPhoto(ImageSource source) async {
    final coordId = widget.coordId;
    if (coordId == null || _uploading) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1920,
        maxHeight: 1920,
      );
      if (picked == null || !mounted) return;
      final file = File(picked.path);
      if (await file.length() > 5 * 1024 * 1024) {
        messenger.showSnackBar(const SnackBar(
            content: Text('Fotoğraf çok büyük. En fazla 5 MB yüklenebilir.')));
        return;
      }
      setState(() => _uploading = true);
      await ApiProvider().markVisited(coordId: coordId, postImage: file);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _photo = file;
        _uploading = false;
      });
    } catch (e) {
      debugPrint('🛑 kutlama: fotoğraf eklenemedi → $e');
      if (!mounted) return;
      setState(() => _uploading = false);
      messenger.showSnackBar(
          const SnackBar(content: Text('Fotoğraf eklenemedi, tekrar dene')));
    }
  }

  Widget _achievementCard(Achievement a) => _card(
        child: Row(
          children: [
            AchievementBadge(achievement: a, size: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'YENİ BAŞARIM',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: AppColors.teal,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    a.title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: AppColors.ink,
                    ),
                  ),
                  Text(
                    a.description,
                    style: const TextStyle(
                        fontSize: 13.5, color: Color(0xFF6E6E6E)),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _photoCard() {
    final photo = _photo;
    if (photo != null) {
      return _card(
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.file(photo,
                  width: 56, height: 56, fit: BoxFit.cover, cacheWidth: 200),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Fotoğraf paylaşımına eklendi.',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
            const Icon(Icons.check_circle_rounded, color: AppColors.teal),
          ],
        ),
      );
    }
    Widget pick(IconData icon, String label, ImageSource source) => Expanded(
          child: OutlinedButton.icon(
            onPressed: _uploading ? null : () => _addPhoto(source),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.ink,
              minimumSize: const Size(0, 46),
              side: const BorderSide(color: Color(0xFFD9DDE2)),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            icon: Icon(icon, size: 18),
            label: Text(label,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          ),
        );
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Bu anı ölümsüz kılalım mı?',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Bir fotoğraf ekle; az önceki paylaşımına eklenir.',
            style: TextStyle(fontSize: 14, color: Color(0xFF6E6E6E)),
          ),
          const SizedBox(height: 12),
          if (_uploading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: LinearProgressIndicator(
                minHeight: 4,
                color: AppColors.teal,
                backgroundColor: Color(0xFFE3F3F0),
              ),
            )
          else
            Row(
              children: [
                pick(Icons.photo_camera_rounded, 'Kamera', ImageSource.camera),
                const SizedBox(width: 10),
                pick(
                    Icons.photo_library_rounded, 'Galeri', ImageSource.gallery),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _load() async {
    final cityId = widget.cityId;
    if (cityId == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final all = await EmbeddedCoords.load(cityId);
      final must = all
          .where((c) =>
              c['must_see'] == true &&
              c['id'] is int &&
              c['latitude'] is num &&
              c['longitude'] is num)
          .toList();

      // Misafirin ziyaretleri sunucuda tutulmaz; yalnızca bu yer sayılır.
      // Paylaşımdan önceki liste elimizdeyse sunucuya yeniden sorulmaz.
      final before = widget.visitsBefore;
      Set<int>? visited = isGuest ? null : before?.byCity[cityId];
      if (!isGuest && before == null) {
        final fetched = await fetchVisitedIds(
            cityId: cityId, getToken: ApiProvider().getToken);
        if (fetched.isNotEmpty) visited = fetched;
      } else if (!isGuest) {
        visited ??= <int>{};
      }
      // Kullanıcının yeni eklediği yerin kimliği bilinmez; -1 onun yerini tutar.
      final placeId = widget.coordId ?? -1;
      final known = <int>{...?visited, placeId};
      final fresh = (isGuest || before == null)
          ? const <Achievement>[]
          : await newlyUnlockedAfter(before, cityId, placeId);

      final mustIds = must.map((c) => c['id'] as int).toSet();
      Map<String, dynamic>? next;
      double? nextKm;
      for (final c in must) {
        if (known.contains(c['id'])) continue;
        final km = _km(
          widget.latitude,
          widget.longitude,
          (c['latitude'] as num).toDouble(),
          (c['longitude'] as num).toDouble(),
        );
        if (nextKm == null || km < nextKm) {
          nextKm = km;
          next = c;
        }
      }
      if (!mounted) return;
      setState(() {
        _mustTotal = mustIds.length;
        _mustVisited = known.where(mustIds.contains).length;
        _cityVisited = visited == null ? null : known.length;
        _newAchievements = fresh;
        _isMustSee = widget.coordId != null && mustIds.contains(widget.coordId);
        _next = next;
        _nextKm = nextKm;
        _loading = false;
      });
    } catch (e) {
      debugPrint('⚠️ kutlama: ilerleme hesaplanamadı → $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  static double _km(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final dLat = (lat2 - lat1) * pi / 180;
    final dLon = (lon2 - lon1) * pi / 180;
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(lat1 * pi / 180) *
            cos(lat2 * pi / 180) *
            sin(dLon / 2) *
            sin(dLon / 2);
    return r * 2 * atan2(sqrt(a), sqrt(1 - a));
  }

  String _kmText(double km) => km < 1
      ? '${(km * 1000 / 50).round() * 50} m'
      : '${km.toStringAsFixed(1).replaceAll('.', ',')} km';

  void _openNext() {
    final c = _next;
    if (c == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MapScreen(
          singleCoordData: {
            'id': c['id'],
            'latitude': (c['latitude'] as num).toDouble(),
            'longitude': (c['longitude'] as num).toDouble(),
            'type_id': c['type_id'] ?? 1,
            'imageUrl': c['imageUrl'] ?? '',
            'name': c['name'] ?? '',
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F6F8),
        body: Stack(
          children: [
            Column(
              children: [
                _Header(
                  name: widget.name,
                  imageUrl: widget.imageUrl,
                  topPadding: top,
                  isNewPlace: widget.coordId == null,
                  isMustSee: _isMustSee,
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    children: [
                      for (final a in _newAchievements) ...[
                        _achievementCard(a),
                        const SizedBox(height: 12),
                      ],
                      if (!widget.hasPhoto &&
                          widget.coordId != null &&
                          !isGuest) ...[
                        _photoCard(),
                        const SizedBox(height: 12),
                      ],
                      _progressCard(),
                      if (_next != null) ...[
                        const SizedBox(height: 12),
                        _nextCard(),
                      ],
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  minimum: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.teal,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Tamam',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
              ],
            ),
            const Positioned.fill(child: IgnorePointer(child: _Confetti())),
          ],
        ),
      ),
    );
  }

  Widget _card({required Widget child}) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE6E9ED)),
        ),
        child: child,
      );

  Widget _progressCard() {
    const label = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.8,
      color: Color(0xFF7A7A7A),
    );
    if (_loading) {
      return _card(
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('İLERLEMEN', style: label),
            SizedBox(height: 14),
            LinearProgressIndicator(
              minHeight: 8,
              color: AppColors.teal,
              backgroundColor: Color(0xFFE3F3F0),
            ),
          ],
        ),
      );
    }
    final ratio = _mustTotal == 0 ? 0.0 : _mustVisited / _mustTotal;
    final cityVisited = _cityVisited;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('İLERLEMEN', style: label),
          const SizedBox(height: 10),
          if (_mustTotal > 0) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '$_mustVisited',
                  style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                    color: AppColors.ink,
                    height: 1,
                  ),
                ),
                Text(
                  ' / $_mustTotal',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF9B9B9B),
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'görülmesi gereken yer',
                    style: TextStyle(fontSize: 14, color: Color(0xFF6E6E6E)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: ratio),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => LinearProgressIndicator(
                  value: v,
                  minHeight: 8,
                  color: AppColors.teal,
                  backgroundColor: const Color(0xFFE3F3F0),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            isGuest
                ? 'Misafir olarak gezdiklerin kaydedilmiyor. Hesap açarsan '
                    'ilerlemen burada birikir.'
                : (cityVisited != null
                    ? 'Bu şehirde toplam $cityVisited yer gezdin.'
                    : 'Gezdiğin yerler şu an sunucudan alınamadı; sayı '
                        'yalnızca bu yeri içeriyor.'),
            style: const TextStyle(
                fontSize: 14, height: 1.4, color: Color(0xFF4A4A4A)),
          ),
        ],
      ),
    );
  }

  Widget _nextCard() {
    final c = _next!;
    final url = (c['imageUrl'] as String?) ?? '';
    return InkWell(
      onTap: _openNext,
      borderRadius: BorderRadius.circular(12),
      child: _card(
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: url.isEmpty
                  ? Container(
                      width: 56,
                      height: 56,
                      color: const Color(0xFFEAF7F5),
                      child: const Icon(Icons.place_rounded,
                          color: AppColors.teal),
                    )
                  : CachedNetworkImage(
                      imageUrl: url,
                      width: 56,
                      height: 56,
                      memCacheWidth: 200,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => Container(
                        width: 56,
                        height: 56,
                        color: const Color(0xFFEAF7F5),
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'SIRADAKİ',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: Color(0xFF7A7A7A),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    (c['name'] as String?) ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  if (_nextKm != null)
                    Text(
                      'Buradan ${_kmText(_nextKm!)} · gezmediğin en yakın '
                      'görülmesi gereken yer',
                      maxLines: 2,
                      style: const TextStyle(
                          fontSize: 13, color: Color(0xFF6E6E6E), height: 1.3),
                    ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFFBDBDBD)),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String name;
  final String imageUrl;
  final double topPadding;
  final bool isNewPlace;
  final bool isMustSee;

  const _Header({
    required this.name,
    required this.imageUrl,
    required this.topPadding,
    required this.isNewPlace,
    required this.isMustSee,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 250 + topPadding,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF2BAE9A), Color(0xFF14665C)],
              ),
            ),
          ),
          if (imageUrl.isNotEmpty)
            CachedNetworkImage(
              imageUrl: imageUrl,
              fit: BoxFit.cover,
              memCacheWidth: 1080,
              errorWidget: (_, __, ___) => const SizedBox.shrink(),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x660E4D45), Color(0xE60E4D45)],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, topPadding + 16, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.elasticOut,
                  builder: (_, v, child) =>
                      Transform.scale(scale: v, child: child),
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: const BoxDecoration(
                        color: Colors.white, shape: BoxShape.circle),
                    child: const Icon(Icons.check_rounded,
                        color: Color(0xFF14665C), size: 34),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  isNewPlace ? 'YENİ YER EKLENDİ' : 'GEZİLDİ',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                    height: 1.1,
                  ),
                ),
                if (isMustSee) ...[
                  const SizedBox(height: 8),
                  const Row(
                    children: [
                      Icon(Icons.star_rounded,
                          color: Color(0xFFFFC94A), size: 16),
                      SizedBox(width: 5),
                      Text(
                        'Görülmesi gerekenlerden biri',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Konfeti ──────────────────────────────────────────────────────────────────

/// Ekranın üstünden bir kez yağan konfeti. Dokunuşları engellemez; bitince
/// hiçbir şey çizmez.
class _Confetti extends StatefulWidget {
  const _Confetti();

  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _Piece {
  final double x, delay, speed, drift, size, spin, phase;
  final Color color;
  const _Piece(this.x, this.delay, this.speed, this.drift, this.size, this.spin,
      this.phase, this.color);
}

class _ConfettiState extends State<_Confetti>
    with SingleTickerProviderStateMixin {
  static const _colors = [
    Color(0xFF2BAE9A),
    Color(0xFFFFC94A),
    Color(0xFFFF7A59),
    Color(0xFF4A9CC8),
    Color(0xFFFFFFFF),
    Color(0xFF9B7FD4),
  ];

  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 3200))
    ..forward();
  late final List<_Piece> _pieces;

  @override
  void initState() {
    super.initState();
    final r = Random();
    _pieces = List.generate(
      90,
      (_) => _Piece(
        r.nextDouble(),
        r.nextDouble() * 0.35,
        0.9 + r.nextDouble() * 0.7,
        (r.nextDouble() - 0.5) * 0.25,
        6 + r.nextDouble() * 6,
        2 + r.nextDouble() * 6,
        r.nextDouble() * pi * 2,
        _colors[r.nextInt(_colors.length)],
      ),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) => _c.isCompleted
            ? const SizedBox.shrink()
            : CustomPaint(painter: _ConfettiPainter(_pieces, _c.value)),
      );
}

class _ConfettiPainter extends CustomPainter {
  final List<_Piece> pieces;
  final double t;
  _ConfettiPainter(this.pieces, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final p in pieces) {
      final local = ((t - p.delay) / (1 - p.delay)).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final y = -20 + local * p.speed * (size.height + 40);
      if (y > size.height + 20) continue;
      final x = (p.x + p.drift * local + sin(local * 6 + p.phase) * 0.02) *
          size.width;
      // Son çeyrekte sönerek kaybolur.
      final fade = local > 0.75 ? (1 - local) / 0.25 : 1.0;
      paint.color = p.color.withOpacity(fade.clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.phase + local * p.spin);
      // Dönerken incelip kalınlaşan dikdörtgen: kâğıt parçası hissi.
      final w = p.size * (0.4 + 0.6 * cos(local * p.spin * 2 + p.phase).abs());
      canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: w, height: p.size * 0.6),
          paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
