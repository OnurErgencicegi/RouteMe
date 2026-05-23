// 📁 lib/map+directions/map/embedded_coords.dart

import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

class EmbeddedCoords {
  EmbeddedCoords._();

  static final Map<int, List<Map<String, dynamic>>> _cache = {};

  /// Şehir coord'larını oku. ~50-80ms (14K satır dahil).
  /// Dosya yoksa boş döner → fallback network devreye girer.
  /// İkinci çağrı anında döner (memory cache).
  static Future<List<Map<String, dynamic>>> load(int cityId) async {
    if (_cache.containsKey(cityId)) return _cache[cityId]!;

    try {
      final ByteData data =
          await rootBundle.load('assets/coords/city_$cityId.json.gz');
      final Uint8List compressed = data.buffer.asUint8List();
      final coords = await compute(_decodeGzipJson, compressed);

      // ✅ Hive ile tutarlı: type_id=71 asla asset'ten gelmemeli,
      //    bunlar her zaman network'ten çekilir (RLS + display_names ile)
      final filtered =
          coords.where((c) => (c['type_id'] as num?)?.toInt() != 71).toList();

      _cache[cityId] = filtered;
      debugPrint(
          '📦 Embedded: city=$cityId → ${filtered.length} coord (71 hariç)');
      return filtered;
    } catch (e) {
      debugPrint('⚠️ Embedded yok: city=$cityId ($e)');
      return const [];
    }
  }

  static void evict(int cityId) => _cache.remove(cityId);
  static void evictAll() => _cache.clear();
}

List<Map<String, dynamic>> _decodeGzipJson(Uint8List compressed) {
  final decompressed = GZipDecoder().decodeBytes(compressed);
  final jsonStr = utf8.decode(decompressed);
  final list = jsonDecode(jsonStr) as List;
  return list.cast<Map<String, dynamic>>();
}
