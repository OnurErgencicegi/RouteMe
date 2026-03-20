// 📁 lib/map+directions/map/share_activity.dart

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/globals.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF7F5F2);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);
const _orange = Color(0xFFE07B00);
const _orangePale = Color(0xFFFFF8F0);
const _orangeBorder = Color(0xFFFFDDB5);

// ─────────────────────────────────────────────────────────────────────────────

class ShareActivityScreen extends StatefulWidget {
  final int? coordId;
  final String? coordName;
  final String? coordImageUrl;
  final bool isInRange;

  /// Slider'dan açıldı ama o konumun kapsam alanı dışında —
  /// "X konumuna yakın değilsin" banner'ı için kullanılır.
  final String? outOfRangeCoordName;

  const ShareActivityScreen({
    Key? key,
    this.coordId,
    this.coordName,
    this.coordImageUrl,
    required this.isInRange,
    this.outOfRangeCoordName,
  }) : super(key: key);

  @override
  State<ShareActivityScreen> createState() => _ShareActivityScreenState();
}

class _ShareActivityScreenState extends State<ShareActivityScreen> {
  final TextEditingController _captionCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();

  File? _imageFile;
  bool _isSubmitting = false;
  bool _isFetchingLocation = false;
  Position? _currentPosition;

  @override
  void initState() {
    super.initState();
    // In-range modda konum gerekmez — markVisited coordId'yi kullanır.
    // Kapsam dışı modda (yeni konum oluştur) GPS gerekli.
    if (!widget.isInRange) {
      _fetchCurrentLocation();
    }
  }

  @override
  void dispose() {
    _captionCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchCurrentLocation() async {
    setState(() => _isFetchingLocation = true);
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(const Duration(seconds: 10));
      if (mounted) setState(() => _currentPosition = pos);
    } catch (e) {
      debugPrint('❌ Konum alınamadı: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Konum alınamadı. Lütfen izin verin.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isFetchingLocation = false);
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    final picked = await ImagePicker().pickImage(source: source);
    if (picked != null && mounted) {
      setState(() => _imageFile = File(picked.path));
    }
  }

  Future<void> _submit() async {
    final caption = _captionCtrl.text.trim();

    // ── In-range: mevcut coord'a aktivite ekle ────────────────────────────
    if (widget.isInRange && widget.coordId != null) {
      if (caption.isEmpty && _imageFile == null) {
        _showSnack('Lütfen açıklama yazın veya fotoğraf ekleyin');
        return;
      }
      setState(() => _isSubmitting = true);
      try {
        await ApiProvider().markVisited(
          coordId: widget.coordId!,
          postCaption: caption.isNotEmpty ? caption : null,
          postImage: _imageFile,
        );
        _showSnack('Paylaşım başarıyla gönderildi');
        if (mounted) Navigator.pop(context, true);
      } catch (e) {
        debugPrint('🛑 markVisited hata: $e');
        _showSnack('Bir hata oluştu, tekrar deneyin');
      } finally {
        if (mounted) setState(() => _isSubmitting = false);
      }
      return;
    }

    // ── Kapsam dışı: yeni user_coord yarat ───────────────────────────────
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      _showSnack('Lütfen konuma bir isim verin');
      return;
    }
    if (caption.isEmpty && _imageFile == null) {
      _showSnack('Lütfen açıklama yazın veya fotoğraf ekleyin');
      return;
    }
    if (_currentPosition == null) {
      _showSnack('Konum henüz alınamadı, lütfen bekleyin');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await ApiProvider().createUserCoord(
        name: name,
        latitude: _currentPosition!.latitude,
        longitude: _currentPosition!.longitude,
        cityId: globalCityId ?? 1,
        postCaption: caption.isNotEmpty ? caption : null,
        postImage: _imageFile,
      );
      _showSnack('Konum ve paylaşım oluşturuldu!');
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('🛑 createUserCoord hata: $e');
      _showSnack('Bir hata oluştu, tekrar deneyin');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ── Başlık: in-range mi yoksa create mı? ─────────────────────────────────
  String get _screenTitle {
    if (widget.isInRange) return 'Aktivite Paylaş';
    return 'Yeni Konum Oluştur';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: _textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _screenTitle,
          style: const TextStyle(
            color: _textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 17,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── [YENİ] Kapsam dışı banner ──────────────────────────────────
            if (!widget.isInRange && widget.outOfRangeCoordName != null) ...[
              _OutOfRangeBanner(coordName: widget.outOfRangeCoordName!),
              const SizedBox(height: 16),
            ],

            // ── Coord bilgisi (in-range) veya isim alanı (kapsam dışı) ────
            if (widget.isInRange && widget.coordId != null)
              _CoordInfoBanner(
                name: widget.coordName ?? '',
                imageUrl: widget.coordImageUrl ?? '',
              )
            else
              _NameField(controller: _nameCtrl),

            const SizedBox(height: 20),

            // ── Konum durumu (kapsam dışı) ──────────────────────────────────
            if (!widget.isInRange) ...[
              _LocationStatusTile(
                isFetching: _isFetchingLocation,
                position: _currentPosition,
                onRetry: _fetchCurrentLocation,
              ),
              const SizedBox(height: 20),
            ],

            // ── Fotoğraf önizleme ───────────────────────────────────────────
            _ImagePreview(
              imageFile: _imageFile,
              onRemove: () => setState(() => _imageFile = null),
            ),

            const SizedBox(height: 16),

            // ── Fotoğraf seç butonları ──────────────────────────────────────
            Row(
              children: [
                Expanded(
                  child: _PickButton(
                    icon: Icons.camera_alt_rounded,
                    label: 'Fotoğraf Çek',
                    onTap: () => _pickImage(ImageSource.camera),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _PickButton(
                    icon: Icons.photo_library_rounded,
                    label: 'Galeriden Seç',
                    onTap: () => _pickImage(ImageSource.gallery),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),

            // ── Açıklama alanı ──────────────────────────────────────────────
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _border),
              ),
              child: TextField(
                controller: _captionCtrl,
                maxLines: 4,
                style: const TextStyle(fontSize: 15, color: _textPrimary),
                decoration: const InputDecoration(
                  hintText: 'Bu yer hakkında ne hissediyorsunuz?',
                  hintStyle: TextStyle(color: _textMuted, fontSize: 14),
                  contentPadding: EdgeInsets.all(16),
                  border: InputBorder.none,
                ),
              ),
            ),

            const SizedBox(height: 28),

            // ── Gönder butonu ───────────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _submit,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.send_rounded),
                label: Text(_isSubmitting ? 'Gönderiliyor...' : 'Paylaş'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _teal,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  textStyle: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── [YENİ] Kapsam dışı banner ───────────────────────────────────────────────

class _OutOfRangeBanner extends StatelessWidget {
  final String coordName;
  const _OutOfRangeBanner({required this.coordName});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _orangePale,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _orangeBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.location_off_rounded, color: _orange, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Bu konumun kapsam alanı dışındasın',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _orange,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '"$coordName" konumuna yaklaşarak o konuma paylaşım yapabilirsin. '
                  'Şu an bulunduğun yere yeni bir konum ekleyebilirsin.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: _orange,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Coord Info Banner (in-range) ─────────────────────────────────────────────

class _CoordInfoBanner extends StatelessWidget {
  final String name;
  final String imageUrl;
  const _CoordInfoBanner({required this.name, required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _tealMid),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: imageUrl.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: imageUrl,
                    width: 54,
                    height: 54,
                    fit: BoxFit.cover,
                    placeholder: (_, __) =>
                        Container(width: 54, height: 54, color: _tealMid),
                    errorWidget: (_, __, ___) => Container(
                      width: 54,
                      height: 54,
                      color: _tealPale,
                      child: const Icon(Icons.place_rounded,
                          color: _teal, size: 24),
                    ),
                  )
                : Container(
                    width: 54,
                    height: 54,
                    color: _tealPale,
                    child:
                        const Icon(Icons.place_rounded, color: _teal, size: 24),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Şu an burada',
                  style: TextStyle(
                      fontSize: 11, color: _teal, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 15,
                    color: _textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const Icon(Icons.check_circle_rounded, color: _teal, size: 22),
        ],
      ),
    );
  }
}

// ─── Name Field (kapsam dışı) ─────────────────────────────────────────────────

class _NameField extends StatelessWidget {
  final TextEditingController controller;
  const _NameField({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Konuma bir isim ver',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: _textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _border),
          ),
          child: TextField(
            controller: controller,
            style: const TextStyle(fontSize: 15, color: _textPrimary),
            decoration: const InputDecoration(
              hintText: 'ör. Köşedeki küçük kafe',
              hintStyle: TextStyle(color: _textMuted),
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              border: InputBorder.none,
              prefixIcon: Icon(Icons.edit_location_alt_rounded, color: _teal),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Location Status Tile ─────────────────────────────────────────────────────

class _LocationStatusTile extends StatelessWidget {
  final bool isFetching;
  final Position? position;
  final VoidCallback onRetry;

  const _LocationStatusTile({
    required this.isFetching,
    required this.position,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: position != null ? _tealPale : _orangePale,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: position != null ? _tealMid : _orangeBorder,
        ),
      ),
      child: Row(
        children: [
          if (isFetching)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: _teal),
            )
          else
            Icon(
              position != null
                  ? Icons.my_location_rounded
                  : Icons.location_off_rounded,
              color: position != null ? _teal : _orange,
              size: 18,
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isFetching
                  ? 'Konum alınıyor...'
                  : position != null
                      ? 'Konum alındı — bu noktada yeni yer oluşturulacak'
                      : 'Konum alınamadı',
              style: TextStyle(
                fontSize: 12,
                color: position != null ? _teal : _orange,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (!isFetching && position == null)
            GestureDetector(
              onTap: onRetry,
              child: const Text(
                'Tekrar Dene',
                style: TextStyle(
                  fontSize: 12,
                  color: _teal,
                  fontWeight: FontWeight.w700,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Image Preview ────────────────────────────────────────────────────────────

class _ImagePreview extends StatelessWidget {
  final File? imageFile;
  final VoidCallback onRemove;

  const _ImagePreview({required this.imageFile, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    if (imageFile == null) {
      return Container(
        height: 160,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
        ),
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_photo_alternate_rounded,
                  size: 40, color: _textMuted),
              SizedBox(height: 8),
              Text('Fotoğraf seçilmedi',
                  style: TextStyle(color: _textMuted, fontSize: 13)),
            ],
          ),
        ),
      );
    }

    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.file(
            imageFile!,
            height: 200,
            width: double.infinity,
            fit: BoxFit.cover,
          ),
        ),
        Positioned(
          top: 8,
          right: 8,
          child: GestureDetector(
            onTap: onRemove,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.55),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close_rounded,
                  color: Colors.white, size: 18),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Pick Button ──────────────────────────────────────────────────────────────

class _PickButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _PickButton(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: _teal),
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
