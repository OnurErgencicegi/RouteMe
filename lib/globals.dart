// 📁 lib/globals.dart

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';

// ─── Global state ─────────────────────────────────────────────────────────────
// null  → henüz tespit edilmedi veya izin yok
// > 0   → geçerli şehir (plaka kodu)
// Herhangi bir hardcode fallback (ör: 1) ASLA yazılmaz.
//
// ValueNotifier kullanılıyor: globalCityId set edildiği anda
// cityIdNotifier.addListener() ile dinleyen widgetlar otomatik tetiklenir.
// Getter/setter API'si aynı kaldı — mevcut kod değişmeden çalışır.

final cityIdNotifier = ValueNotifier<int?>(null);

int? get globalCityId => cityIdNotifier.value;

set globalCityId(int? v) {
  if (cityIdNotifier.value == v) return; // aynı değerde gereksiz notify engeli
  cityIdNotifier.value = v;
  debugPrint('🌍 globalCityId → $v');
}

Set<int> cachedCityIds = {};
// ─────────────────────────────────────────────────────────────────────────────
// Account Status — Ban / Delete kontrolü
// ─────────────────────────────────────────────────────────────────────────────

// globals.dart — değişen kısımlar

enum AccountStatus {
  ok,
  banned,
  deleted,
  deactivated,
  deletionPending
} // ← YENİ

class AccountStatusNotifier extends ValueNotifier<AccountStatus> {
  AccountStatusNotifier() : super(AccountStatus.ok);

  String? bannedUntil;
  DateTime? deletionDate; // ← YENİ

  void setBanned({String? until}) {
    bannedUntil = until;
    value = AccountStatus.banned;
  }

  void setDeleted() => value = AccountStatus.deleted;
  void setDeactivated() => value = AccountStatus.deactivated;

  // ← YENİ
  void setDeletionPending({String? deletionDate}) {
    if (deletionDate != null) {
      this.deletionDate = DateTime.tryParse(deletionDate)?.toLocal();
    }
    value = AccountStatus.deletionPending;
  }

  void reset() {
    bannedUntil = null;
    deletionDate = null; // ← YENİ
    value = AccountStatus.ok;
  }
}

final accountStatusNotifier = AccountStatusNotifier();
// ─────────────────────────────────────────────────────────────────────────────
// detectCityIdFromLocation
// ─────────────────────────────────────────────────────────────────────────────
Future<int?> detectCityIdFromLocation() async {
  try {
    // ── 1. İzin kontrol (dialog göstermez) ──────────────────────────────────
    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      debugPrint('📍 detectCityIdFromLocation: izin yok, atlanıyor.');
      return null;
    }

    // ── 2. Konum al — üç kademeli strateji ──────────────────────────────────
    // Önce lastKnown (anında, timeout yok), sonra getCurrentPosition.
    // Position timeout'u AYRI yakalanır ki koordinat fallback çalışsın.
    Position? position = await _getPosition();

    if (position == null) {
      debugPrint('❌ Konum alınamadı, şehir tespit edilemiyor.');
      return null;
    }

    debugPrint('📍 Konum: ${position.latitude}, ${position.longitude}');

    // ── 3. Reverse geocode (hata olursa koordinat fallback'e geç) ────────────
    List<Placemark> placemarks = [];
    try {
      placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      ).timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint(
          '⚠️ geocoding başarısız: $e → koordinat eşleştirmeye geçiliyor');
    }

    // ── 4a. Placemark → şehir eşleştir ──────────────────────────────────────
    // geocoding.Placemark alanları:
    //   administrativeArea     → il adı — Android'de en güvenilir ("İzmir")
    //   subAdministrativeArea  → alt idari bölge
    //   locality               → ilçe/şehir merkezi
    //   subLocality            → alt mahalle
    if (placemarks.isNotEmpty) {
      final p = placemarks.first;
      debugPrint(
        '📍 Placemark → '
        'adminArea="${p.administrativeArea}" '
        'subAdminArea="${p.subAdministrativeArea}" '
        'locality="${p.locality}" '
        'subLocality="${p.subLocality}"',
      );

      // Android'de il adı çoğunlukla administrativeArea'da gelir
      final candidates = [
        p.administrativeArea,
        p.subAdministrativeArea,
        p.locality,
        p.subLocality,
      ].whereType<String>().where((s) => s.isNotEmpty).toList();

      for (final raw in candidates) {
        final id = _matchCityId(raw);
        if (id != null) {
          debugPrint('✅ Şehir eşleşti: "$raw" → id: $id');
          globalCityId = id;
          return id;
        }
        debugPrint('  ↳ "$raw" eşleşmedi');
      }
      debugPrint('⚠️ Hiçbir placemark adayı eşleşmedi: $candidates');
    }

    // ── 4b. Koordinat tabanlı en yakın il (son güvence) ──────────────────────
    // Geocoding başarısız olsa bile bu her zaman çalışır.
    final coordId = _cityIdFromCoords(position.latitude, position.longitude);
    if (coordId != null) {
      debugPrint('✅ Koordinat eşleşmesi: id=$coordId');
      globalCityId = coordId;
      return coordId;
    }

    debugPrint('❌ Şehir tespit edilemedi, globalCityId null kalıyor.');
    return null;
  } catch (e) {
    debugPrint('❌ detectCityIdFromLocation exception: $e');
    return null;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Konum alma — üç kademe
// 1. getLastKnownPosition  → anında döner, emülatörde bile çalışır
// 2. getCurrentPosition (low accuracy, 15sn)
// 3. null → koordinat fallback olmayacak
// ─────────────────────────────────────────────────────────────────────────────
Future<Position?> _getPosition() async {
  // Konum servisi açık mı? (izin ≠ servis açık — bu eksikti)
  final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
  if (!serviceEnabled) {
    debugPrint('⚠️ Konum servisi kapalı (GPS/Ağ ayarlarından açılmalı)');
    return null;
  }

  // Kademe 1: son bilinen konum
  try {
    final last = await Geolocator.getLastKnownPosition();
    if (last != null) {
      debugPrint(
          '📍 getLastKnownPosition: ${last.latitude}, ${last.longitude}');
      return last;
    }
  } catch (e) {
    debugPrint('⚠️ getLastKnownPosition hata: $e');
  }

  // Kademe 2: forceLocationManager ile low accuracy
  try {
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.low,
        forceLocationManager:
            true, // ← Fused API yerine doğrudan Android Location Manager
        timeLimit: const Duration(seconds: 10),
      ),
    );
    debugPrint(
        '📍 getCurrentPosition (low): ${pos.latitude}, ${pos.longitude}');
    return pos;
  } catch (e) {
    debugPrint('⚠️ low accuracy başarısız: $e');
  }

  // Kademe 3: medium accuracy son çare
  try {
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.medium,
        forceLocationManager: true,
        timeLimit: const Duration(seconds: 20),
      ),
    );
    debugPrint(
        '📍 getCurrentPosition (medium): ${pos.latitude}, ${pos.longitude}');
    return pos;
  } catch (e) {
    debugPrint('❌ getCurrentPosition başarısız: $e');
  }

  return null;
}

// ─────────────────────────────────────────────────────────────────────────────
// İsim eşleştirme
// ─────────────────────────────────────────────────────────────────────────────
int? _matchCityId(String raw) {
  final normalized = normalizeCityName(raw);
  if (normalized.isEmpty) return null;

  // 1. Tam eşleşme
  for (final entry in cityNameToId.entries) {
    if (normalizeCityName(entry.key) == normalized) return entry.value;
  }
  // 2. İçerme ("İzmir Province" → "izmir")
  for (final entry in cityNameToId.entries) {
    final nKey = normalizeCityName(entry.key);
    if (normalized.contains(nKey) || nKey.contains(normalized)) {
      return entry.value;
    }
  }
  return null;
}

// ─────────────────────────────────────────────────────────────────────────────
// Koordinattan en yakın il merkezi
// ─────────────────────────────────────────────────────────────────────────────
int? _cityIdFromCoords(double lat, double lng) {
  double bestDist = double.infinity;
  int? bestId;

  for (final entry in cityNameToCoords.entries) {
    final d = _distSq(lat, lng, entry.value.latitude, entry.value.longitude);
    if (d < bestDist) {
      bestDist = d;
      bestId = cityNameToId[entry.key];
    }
  }
  // ~250 km threshold (4.0 derece kare ≈ 250 km)
  return bestDist <= 4.0 ? bestId : null;
}

double _distSq(double lat1, double lng1, double lat2, double lng2) {
  final dlat = lat1 - lat2;
  final dlng = lng1 - lng2;
  return dlat * dlat + dlng * dlng;
}

// ─────────────────────────────────────────────────────────────────────────────
// Türkçe normalize
// ─────────────────────────────────────────────────────────────────────────────
String normalizeCityName(String s) {
  return s
      .toLowerCase()
      .replaceAll('İ', 'i')
      .replaceAll('I', 'i')
      .replaceAll('ı', 'i')
      .replaceAll('ş', 's')
      .replaceAll('ğ', 'g')
      .replaceAll('ü', 'u')
      .replaceAll('ö', 'o')
      .replaceAll('ç', 'c')
      .trim();
}
