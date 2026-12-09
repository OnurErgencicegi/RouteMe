// 📁 lib/achievements/achievements.dart
//
// Başarımlar iki katmanlıdır:
//   • Genel (10): uygulamanın tamamında gezilen yer ve şehir sayısına göre.
//   • Şehre özel (şehir başına 20): o şehirde gezilenlere göre; 81 ilin her
//     birinin kendi seti vardır ("Antalya Sefiri", "İzmir Sefiri" …).
//
// Hiçbiri sunucuda saklanmaz: kullanıcının gezdiği yerlerin listesinden
// (sunucu) ve uygulamaya gömülü yer verisinden (tür, "görülmesi gereken"
// işareti, puan) her seferinde yeniden hesaplanır. Kazanılmamış başarımlar
// kullanıcıya gösterilmez.

import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:routeappyeni/auth/guest.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';
import 'package:routeappyeni/map+directions/map/fetch_coords.dart'
    show loadCityCoords;
import 'package:routeappyeni/theme/app_theme.dart';

// ─── Model ────────────────────────────────────────────────────────────────────

enum AchievementKind { steps, cities, mustSee, legend, type }

class Achievement {
  final String id;

  /// Listede altında görüneceği başlık: "Genel" ya da şehir adı.
  final String group;
  final String title;
  final String description;
  final AchievementKind kind;
  final IconData? icon; // null → bot çizilir

  /// assets/achievements/ altındaki görselin adı (uzantısız).
  final String art;
  final int target;
  final int progress;

  const Achievement({
    required this.id,
    required this.group,
    required this.title,
    required this.description,
    required this.kind,
    required this.icon,
    required this.art,
    required this.target,
    required this.progress,
  });

  bool get unlocked => progress >= target;
}

/// Kullanıcının gezdiği yerler, şehir şehir.
class VisitData {
  final Map<int, Set<int>> byCity;

  /// true: tüm şehirler elde (genel başarımlar hesaplanabilir).
  /// false: yalnızca tek şehrin listesi alınabildi.
  final bool complete;

  const VisitData(this.byCity, {required this.complete});

  /// [coordId] yeri [cityId] şehrine eklenmiş kopya.
  VisitData withVisit(int cityId, int coordId) => VisitData(
        {
          for (final e in byCity.entries) e.key: {...e.value},
          cityId: {...?byCity[cityId], coordId},
        },
        complete: complete,
      );
}

/// Plaka kodundan şehir adı ("antalya" → "Antalya", "istanbul" → "İstanbul").
String cityDisplayName(int? cityId) {
  if (cityId == null) return 'Şehir';
  for (final e in cityNameToId.entries) {
    if (e.value == cityId && e.key.isNotEmpty) {
      final first = e.key[0];
      final upper = first == 'i'
          ? 'İ'
          : first == 'ı'
              ? 'I'
              : first.toUpperCase();
      return upper + e.key.substring(1);
    }
  }
  return 'Şehir';
}

// Uygulamaya gömülü verideki tür kodları.
const _typeMuseum = {1};
const _typeAncient = {7, 8};
const _typeWorship = {9};
const _typePark = {11};
const _typeBeach = {18};
const _typeMonument = {27, 28};

const _typeArt = {
  'museum': 'muze',
  'ancient': 'antik',
  'beach': 'plaj',
  'park': 'park',
  'worship': 'kubbe',
  'monument': 'anit',
};

/// En üst basamak: şehrin simgeleri (kapak fotoğrafıyla aynı eşik).
const _legendRating = 4.0;

// ─── Hesap ────────────────────────────────────────────────────────────────────

/// Genel başarımlar (10): toplam gezilen yer ve şehir sayısı.
List<Achievement> generalAchievements(VisitData v) {
  final total = v.byCity.values.fold<int>(0, (n, s) => n + s.length);
  final cities = v.byCity.values.where((s) => s.isNotEmpty).length;
  final out = <Achievement>[];

  void steps(int n, String title) => out.add(Achievement(
        id: 'g_steps_$n',
        group: 'Genel',
        title: title,
        description: n == 1 ? 'İlk yerini gez' : 'Toplam $n yer gez',
        kind: AchievementKind.steps,
        icon: null,
        art: n >= 50 ? 'adim_usta' : 'adim',
        target: n,
        progress: total,
      ));
  steps(1, 'İlk Adım');
  steps(3, 'Isınma Turu');
  steps(5, 'Meraklı');
  steps(10, 'Gezgin');
  steps(25, 'Yol Arkadaşı');
  steps(50, 'Usta Gezgin');
  steps(100, 'Efsane Gezgin');

  void city(int n, String title) => out.add(Achievement(
        id: 'g_cities_$n',
        group: 'Genel',
        title: title,
        description: '$n farklı şehirde yer gez',
        kind: AchievementKind.cities,
        icon: Icons.map_rounded,
        art: 'sehir',
        target: n,
        progress: cities,
      ));
  city(2, 'İkinci Şehir');
  city(5, 'Şehir Avcısı');
  city(10, 'Anadolu Yolcusu');

  assert(out.length == 10);
  return out;
}

/// Bir şehrin başarımları (20). [places] o şehrin gömülü verisi.
List<Achievement> cityAchievements({
  required int cityId,
  required List<Map<String, dynamic>> places,
  required Set<int> visited,
}) {
  final name = cityDisplayName(cityId);
  final byId = <int, Map<String, dynamic>>{
    for (final p in places)
      if (p['id'] is int) p['id'] as int: p,
  };
  final seen = visited.where(byId.containsKey).map((id) => byId[id]!).toList();

  bool isMust(Map<String, dynamic> p) => p['must_see'] == true;
  bool isLegend(Map<String, dynamic> p) =>
      isMust(p) &&
      ((p['coord_rating'] as num?)?.toDouble() ?? 0) >= _legendRating;
  int typeCount(Set<int> types) =>
      seen.where((p) => types.contains((p['type_id'] as num?)?.toInt())).length;

  // Haritada olmayan, kullanıcının kendi eklediği yerler de adım sayılır.
  final total = visited.length;
  final must = seen.where(isMust).length;
  final mustTotal = places.where(isMust).length;
  final legends = seen.where(isLegend).length;
  final legendTotal = max(1, places.where(isLegend).length);
  // Sefirlik: şehrin görülmesi gerekenlerinin tamamı, en çok 50, en az 5.
  final envoyTarget = min(50, max(5, mustTotal));

  final out = <Achievement>[];
  void add(String id, String title, String description, AchievementKind kind,
          IconData? icon, String art, int target, int progress) =>
      out.add(Achievement(
        id: 'c${cityId}_$id',
        group: name,
        title: title,
        description: description,
        kind: kind,
        icon: icon,
        art: art,
        target: target,
        progress: progress,
      ));

  add('steps_1', '$name: İlk Adım', '$name içinde ilk yerini gez',
      AchievementKind.steps, null, 'adim', 1, total);
  add('steps_5', '$name Meraklısı', '$name içinde 5 yer gez',
      AchievementKind.steps, null, 'adim', 5, total);
  add('steps_15', '$name Kâşifi', '$name içinde 15 yer gez',
      AchievementKind.steps, null, 'adim', 15, total);
  add('steps_30', '$name Tanığı', '$name içinde 30 yer gez',
      AchievementKind.steps, null, 'adim_usta', 30, total);

  for (final (n, title) in const [
    (1, 'İlk Simge'),
    (5, 'Koleksiyoncu'),
    (10, 'Listenin Peşinde'),
    (25, 'Rehber Gibi'),
  ]) {
    add(
        'must_$n',
        title,
        n == 1
            ? '$name içinde görülmesi gereken bir yeri gez'
            : '$name içinde görülmesi gereken $n yeri gez',
        AchievementKind.mustSee,
        Icons.star_rounded,
        n >= 10 ? 'rehber' : 'yildiz',
        n,
        must);
  }
  add(
      'envoy',
      '$name Sefiri',
      '$name içinde görülmesi gereken $envoyTarget yeri gez',
      AchievementKind.mustSee,
      Icons.military_tech_rounded,
      'sefir',
      envoyTarget,
      must);

  add(
      'legend_1',
      'Efsaneyle Tanışma',
      '$name simgelerinden birini gez',
      AchievementKind.legend,
      Icons.workspace_premium_rounded,
      'efsane',
      1,
      legends);
  add(
      'legend_3',
      'Efsane Avcısı',
      '$name simgelerinden ${min(3, legendTotal)} tanesini gez',
      AchievementKind.legend,
      Icons.workspace_premium_rounded,
      'efsane',
      min(3, legendTotal),
      legends);
  add(
      'legend_all',
      'Efsanelerin Tamamı',
      '$name simgelerinin $legendTotal tanesini de gez',
      AchievementKind.legend,
      Icons.workspace_premium_rounded,
      'efsane_tam',
      legendTotal,
      legends);

  void type(String id, String title, String description, IconData icon,
          Set<int> types, int n) =>
      add(id, title, description, AchievementKind.type, icon,
          _typeArt[id.split('_').first]!, n, typeCount(types));
  type('museum_1', 'Müze Kartı', '$name içinde bir müze gez',
      Icons.museum_rounded, _typeMuseum, 1);
  type('museum_5', 'Müze Kurdu', '$name içinde 5 müze gez',
      Icons.museum_rounded, _typeMuseum, 5);
  type(
      'ancient_1',
      'Zamanda Yolculuk',
      '$name içinde bir antik kent ya da tarihi alan gez',
      Icons.account_balance_rounded,
      _typeAncient,
      1);
  type(
      'ancient_5',
      'Arkeolog',
      '$name içinde 5 antik kent ya da tarihi alan gez',
      Icons.account_balance_rounded,
      _typeAncient,
      5);
  type('beach_1', 'Tuzlu Su', '$name içinde bir plaj gez',
      Icons.beach_access_rounded, _typeBeach, 1);
  type('park_1', 'Yeşil Mola', '$name içinde bir park gez', Icons.park_rounded,
      _typePark, 1);
  type('worship_3', 'Kubbeler ve Kuleler', '$name içinde 3 ibadethane gez',
      Icons.mosque_rounded, _typeWorship, 3);
  type('monument_3', 'Anıt Avcısı', '$name içinde 3 anıt gez',
      Icons.location_city_rounded, _typeMonument, 3);

  assert(out.length == 20);
  return out;
}

/// Genel başarımlar ve gezilen her şehrin kendi başarımları.
Future<List<Achievement>> computeAll(VisitData v) async {
  final out = <Achievement>[if (v.complete) ...generalAchievements(v)];
  final cityIds = v.byCity.keys.where((id) => v.byCity[id]!.isNotEmpty).toList()
    ..sort();
  for (final cityId in cityIds) {
    out.addAll(cityAchievements(
      cityId: cityId,
      places: await loadCityCoords(cityId),
      visited: v.byCity[cityId]!,
    ));
  }
  return out;
}

/// [before] durumuna [cityId] şehrinde [coordId] eklenince yeni açılanlar.
Future<List<Achievement>> newlyUnlockedAfter(
    VisitData before, int cityId, int coordId) async {
  final was = {
    for (final a in await computeAll(before))
      if (a.unlocked) a.id
  };
  return (await computeAll(before.withVisit(cityId, coordId)))
      .where((a) => a.unlocked && !was.contains(a.id))
      .toList();
}

// ─── Veri ─────────────────────────────────────────────────────────────────────

/// Kullanıcının gezdiği yerler. Önce tüm şehirleri veren uç denenir; o yoksa
/// yalnızca bulunulan şehrin listesi alınır (genel başarımlar hesaplanmaz).
/// Hiçbiri alınamazsa null. Misafirin ziyareti tutulmaz: boş veri.
Future<VisitData?> fetchVisits() async {
  if (isGuest) return const VisitData({}, complete: true);
  final api = ApiProvider();
  try {
    final token = await api.getToken();
    final headers = {'Authorization': 'Bearer $token'};

    final all = await http
        .get(Uri.parse('${api.baseUrl}/visits_by_city'), headers: headers)
        .timeout(const Duration(seconds: 12));
    if (all.statusCode == 200) {
      final raw = (jsonDecode(all.body)['by_city'] as Map?) ?? const {};
      return VisitData({
        for (final e in raw.entries)
          if (int.tryParse('${e.key}') != null)
            int.parse('${e.key}'): List<int>.from(e.value as List).toSet(),
      }, complete: true);
    }

    final cityId = globalCityId;
    if (cityId == null) return null;
    final one = await http
        .get(Uri.parse('${api.baseUrl}/fetch_coords/statuses?city_id=$cityId'),
            headers: headers)
        .timeout(const Duration(seconds: 12));
    if (one.statusCode != 200) return null;
    return VisitData({
      cityId:
          List<int>.from(jsonDecode(one.body)['visited'] ?? const []).toSet(),
    }, complete: false);
  } catch (e) {
    debugPrint('⚠️ başarımlar: gezilenler alınamadı → $e');
    return null;
  }
}

// ─── Rozet ────────────────────────────────────────────────────────────────────

class AchievementBadge extends StatelessWidget {
  final Achievement achievement;
  final double size;

  const AchievementBadge(
      {super.key, required this.achievement, this.size = 52});

  static const _colors = {
    AchievementKind.steps: Color(0xFF2BAE9A),
    AchievementKind.cities: Color(0xFFD9684A),
    AchievementKind.mustSee: Color(0xFFE0A21B),
    AchievementKind.legend: Color(0xFF7B5FD0),
    AchievementKind.type: Color(0xFF3F8FC4),
  };

  @override
  Widget build(BuildContext context) {
    final color = _colors[achievement.kind]!;
    final ring = max(1.5, size * 0.055);
    // Görsel, türün renginde bir halkanın içinde; dosya yoksa çizime düşer.
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(ring),
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: ClipOval(
        child: Image.asset(
          'assets/achievements/${achievement.art}.jpg',
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, __, ___) => achievement.icon == null
              ? CustomPaint(
                  painter: _BootPainter(fill: Colors.white, cut: color))
              : Icon(achievement.icon, size: size * 0.5, color: Colors.white),
        ),
      ),
    );
  }
}

/// Yandan görünen, adım atarken topuğu kalkmış bot. 100×100'lük bir tuvale
/// çizilir, rozetin ortasına küçültülüp öne doğru eğilir.
class _BootPainter extends CustomPainter {
  final Color fill;
  final Color cut;
  _BootPainter({required this.fill, required this.cut});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 100 * 0.62);
    canvas.rotate(16 * pi / 180);
    canvas.translate(-50, -50);

    final paint = Paint()..color = fill;
    // Konç ve burun
    canvas.drawPath(
      Path()
        ..moveTo(30, 6)
        ..lineTo(54, 6)
        ..quadraticBezierTo(57, 6, 57, 9)
        ..lineTo(57, 38)
        ..quadraticBezierTo(57, 44, 63, 46)
        ..lineTo(80, 52)
        ..quadraticBezierTo(92, 56, 92, 66)
        ..lineTo(92, 70)
        ..lineTo(22, 70)
        ..lineTo(22, 52)
        ..quadraticBezierTo(22, 46, 25, 40)
        ..quadraticBezierTo(28, 34, 28, 26)
        ..lineTo(28, 9)
        ..quadraticBezierTo(28, 6, 30, 6)
        ..close(),
      paint,
    );
    // Taban ve topuk
    canvas.drawPath(
      Path()
        ..moveTo(20, 74)
        ..lineTo(94, 74)
        ..quadraticBezierTo(94, 84, 86, 84)
        ..lineTo(50, 84)
        ..quadraticBezierTo(46, 84, 44, 80)
        ..lineTo(42, 80)
        ..lineTo(42, 90)
        ..lineTo(20, 90)
        ..close(),
      paint,
    );
    // Konç bandı ve bağcıklar
    final line = Paint()
      ..color = cut
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(28, 16), const Offset(57, 16), line);
    canvas.drawLine(const Offset(46, 28), const Offset(57, 28), line);
    canvas.drawLine(const Offset(48, 38), const Offset(58, 38), line);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BootPainter old) => old.fill != fill || old.cut != cut;
}

// ─── Sayfa: kazanılan başarımlar ──────────────────────────────────────────────

class AchievementsPage extends StatefulWidget {
  const AchievementsPage({super.key});

  @override
  State<AchievementsPage> createState() => _AchievementsPageState();
}

class _AchievementsPageState extends State<AchievementsPage> {
  List<Achievement>? _earned;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    final visits = await fetchVisits();
    if (!mounted) return;
    if (visits == null) {
      setState(() => _failed = true);
      return;
    }
    final all = await computeAll(visits);
    if (!mounted) return;
    setState(() => _earned = all.where((a) => a.unlocked).toList());
  }

  @override
  Widget build(BuildContext context) {
    final items = _earned;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF4F6F8),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: const Text('Başarımlar',
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.ink)),
      ),
      body: _failed
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Başarımlar yüklenemedi',
                      style: TextStyle(fontSize: 15, color: Color(0xFF6E6E6E))),
                  TextButton(
                      onPressed: _load, child: const Text('Tekrar dene')),
                ],
              ),
            )
          : items == null
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.teal))
              : _list(items),
    );
  }

  /// Yalnızca kazanılanlar listelenir; kalanlar kazanılana kadar gizlidir.
  Widget _list(List<Achievement> items) {
    final groups = <String>[];
    for (final a in items) {
      if (!groups.contains(a.group)) groups.add(a.group);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE6E9ED)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text('${items.length}',
                      style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1,
                          height: 1,
                          color: AppColors.ink)),
                  const SizedBox(width: 10),
                  const Text('başarım kazandın',
                      style: TextStyle(fontSize: 14, color: Color(0xFF6E6E6E))),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                isGuest
                    ? 'Misafir olarak gezdiklerin kaydedilmiyor. Hesap '
                        'açarsan başarımların burada birikir.'
                    : 'Diğerleri gizli; gezdikçe ortaya çıkar.',
                style: const TextStyle(
                    fontSize: 14, height: 1.4, color: Color(0xFF4A4A4A)),
              ),
            ],
          ),
        ),
        for (final group in groups) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
            child: Text(group,
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: AppColors.ink)),
          ),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE6E9ED)),
            ),
            child: Column(
              children: [
                for (final a in items.where((a) => a.group == group))
                  AchievementRow(achievement: a),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class AchievementRow extends StatelessWidget {
  final Achievement achievement;

  const AchievementRow({super.key, required this.achievement});

  @override
  Widget build(BuildContext context) {
    final a = achievement;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          AchievementBadge(achievement: a, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink)),
                const SizedBox(height: 2),
                Text(a.description,
                    maxLines: 2,
                    style: const TextStyle(
                        fontSize: 13, height: 1.3, color: Color(0xFF7A7A7A))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
