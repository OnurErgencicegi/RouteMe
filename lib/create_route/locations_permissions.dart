import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

// ─── Design Tokens (appla aynı) ───────────────────────────────────────────────
const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFEAF7F5);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

// ─────────────────────────────────────────────────────────────────────────────

Future<Position?> determinePosition(BuildContext context) async {
  // 1. Servis açık mı?
  final serviceEnabled = await Geolocator.isLocationServiceEnabled();
  if (!serviceEnabled) {
    if (context.mounted) {
      await _showInfoDialog(
        context,
        title: 'Konum Servisi Kapalı',
        icon: Icons.location_off_rounded,
        message: 'Cihazının konum servisi kapalı. Ayarlardan açarsan şehrini '
            'otomatik tespit edebiliriz. İstersen haritadan da başlangıç '
            'noktası seçebilirsin.',
        actionLabel: 'Konum Ayarları',
        onAction: () => Geolocator.openLocationSettings(),
      );
    }
    return null;
  }

  // 2. İzin durumu
  LocationPermission permission = await Geolocator.checkPermission();

  if (permission == LocationPermission.denied) {
    // İlk kez reddedilmiş ya da hiç sorulmamış → gerekçe diyalogu göster
    if (context.mounted) {
      final shouldRequest = await _showPermissionRationaleDialog(context);
      if (!shouldRequest) return null;
    }
    permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied) {
      if (context.mounted) {
        _showSnackBar(
          context,
          'Konum izni reddedildi. Varsayılan şehir kullanılacak.',
        );
      }
      return null;
    }
  }

  if (permission == LocationPermission.deniedForever) {
    // Kalıcı ret → ayarları aç diyalogu
    if (context.mounted) {
      await _showInfoDialog(
        context,
        title: 'Konum İzni Gerekli',
        icon: Icons.lock_outline_rounded,
        message: 'Konum izni kalıcı olarak kapatılmış. Uygulama ayarlarından '
            'izin verersen şehrini otomatik tespit edebiliriz. '
            'İzin vermezsen varsayılan şehir (İstanbul) kullanılır.',
        actionLabel: 'Uygulama Ayarları',
        onAction: () => Geolocator.openAppSettings(),
      );
    }
    return null;
  }

  // 3. Konum al
  try {
    return await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
  } catch (e) {
    if (context.mounted) {
      _showSnackBar(context, 'Konum alınamadı. Varsayılan şehir kullanılacak.');
    }
    return null;
  }
}

// ─── İzin gerekçe diyalogu ────────────────────────────────────────────────────

Future<bool> _showPermissionRationaleDialog(BuildContext context) async {
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _tealPale,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.my_location_rounded,
                    color: _teal, size: 22),
              ),
              const SizedBox(width: 12),
              const Text(
                'Konumuna İzin Ver',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
            ],
          ),
          content: const Text(
            'Şehrini otomatik tespit edip haritayı oraya odaklamak ve '
            'başlangıç noktanı kolayca belirlemek için konumuna '
            'ihtiyacımız var. İzin vermezsen haritadan manuel seçebilirsin.',
            style: TextStyle(
              fontSize: 14,
              color: _textPrimary,
              height: 1.55,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text(
                'Şimdi Değil',
                style:
                    TextStyle(color: _textMuted, fontWeight: FontWeight.w600),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              ),
              child: const Text(
                'İzin Ver',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ) ??
      false;
}

// ─── Genel bilgi / ayar diyalogu ─────────────────────────────────────────────

Future<void> _showInfoDialog(
  BuildContext context, {
  required String title,
  required IconData icon,
  required String message,
  required String actionLabel,
  required VoidCallback onAction,
}) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: _tealPale,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: _teal, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: _textPrimary,
              ),
            ),
          ),
        ],
      ),
      content: Text(
        message,
        style: const TextStyle(
          fontSize: 14,
          color: _textPrimary,
          height: 1.55,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text(
            'Vazgeç',
            style: TextStyle(color: _textMuted, fontWeight: FontWeight.w600),
          ),
        ),
        ElevatedButton(
          onPressed: () {
            Navigator.pop(ctx);
            onAction();
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: _teal,
            foregroundColor: Colors.white,
            elevation: 0,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          ),
          child: Text(
            actionLabel,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────

void _showSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      backgroundColor: _textPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
