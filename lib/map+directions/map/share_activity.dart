// 📁 lib/map+directions/map/share_activity.dart

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/achievements/achievements.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/map/checkin_celebration.dart';
import 'package:routeappyeni/map+directions/map/coord_range_listener.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF4F6F8);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);
const _orange = Color(0xFFE07B00);
const _orangePale = Color(0xFFFFF8F0);
const _orangeBorder = Color(0xFFFFDDB5);

const _maxImageBytes = 5 * 1024 * 1024;

// ─── Konum modeli ─────────────────────────────────────────────────────────────

class NearbyCoord {
  final int id;
  final String name;
  final String imageUrl;
  final double latitude;
  final double longitude;

  const NearbyCoord({
    required this.id,
    required this.name,
    required this.imageUrl,
    required this.latitude,
    required this.longitude,
  });

  factory NearbyCoord.fromMap(Map<String, dynamic> m) => NearbyCoord(
        id: m['id'] as int,
        name: (m['name'] as String?) ?? '',
        imageUrl: (m['imageUrl'] as String?) ?? '',
        latitude: (m['latitude'] as num).toDouble(),
        longitude: (m['longitude'] as num).toDouble(),
      );
}

// ─── Kategori modeli ──────────────────────────────────────────────────────────

class _CoordCategory {
  final int typeId;
  final String label;
  final IconData icon;
  const _CoordCategory(
      {required this.typeId, required this.label, required this.icon});
}

const List<_CoordCategory> _categories = [
  _CoordCategory(
      typeId: 71, label: 'Sosyal Konum', icon: Icons.person_pin_rounded),
  _CoordCategory(
      typeId: 1, label: 'Müze / Tarihi', icon: Icons.account_balance_rounded),
  _CoordCategory(typeId: 11, label: 'Park / Doğa', icon: Icons.park_rounded),
  _CoordCategory(typeId: 24, label: 'Şelale / Su', icon: Icons.water_rounded),
  _CoordCategory(typeId: 9, label: 'İbadet Yeri', icon: Icons.mosque_rounded),
  _CoordCategory(
      typeId: 29, label: 'AVM / Alışveriş', icon: Icons.shopping_bag_rounded),
  _CoordCategory(
      typeId: 46, label: 'Kafe / Restoran', icon: Icons.coffee_rounded),
  _CoordCategory(
      typeId: 35, label: 'Sinema / Sanat', icon: Icons.movie_rounded),
  _CoordCategory(
      typeId: 39, label: 'Seyir Noktası', icon: Icons.landscape_rounded),
  _CoordCategory(
      typeId: 12, label: 'Lunapark / Eğlence', icon: Icons.attractions_rounded),
];

// ─── Ekran modları ────────────────────────────────────────────────────────────

// NOT: `selecting` modu kaldırıldı — artık form hemen gösteriliyor.
enum _ScreenMode {
  postToCoord, // belirli bir konuma paylaşım
  createNew, // yeni konum oluştur
}

// ─── Ana ekran ────────────────────────────────────────────────────────────────

class ShareActivityScreen extends StatefulWidget {
  /// • boş liste  → createNew modu
  /// • 1+ eleman  → ilk eleman default seçili, diğerleri inline alternatif olarak listelenir
  final List<NearbyCoord> inRangeCoords;

  const ShareActivityScreen({
    Key? key,
    required this.inRangeCoords,
  }) : super(key: key);

  @override
  State<ShareActivityScreen> createState() => _ShareActivityScreenState();
}

class _ShareActivityScreenState extends State<ShareActivityScreen> {
  final _captionCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  File? _imageFile;
  bool _isSubmitting = false;
  int _selectedTypeId = 71;

  late _ScreenMode _mode;
  NearbyCoord? _chosenCoord;

  Position? _currentPosition;
  bool _isFetchingLocation = false;

  @override
  void initState() {
    super.initState();
    if (widget.inRangeCoords.isEmpty) {
      _mode = _ScreenMode.createNew;
      _fetchCurrentLocation();
    } else {
      // İlk eleman (en yakın) default seçili
      _mode = _ScreenMode.postToCoord;
      _chosenCoord = widget.inRangeCoords.first;
    }
  }

  @override
  void dispose() {
    _captionCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  // ── GPS ──────────────────────────────────────────────────────────────────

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

  // ── Inline konum değiştirme ───────────────────────────────────────────────

  void _switchToCoord(NearbyCoord coord) {
    setState(() {
      _mode = _ScreenMode.postToCoord;
      _chosenCoord = coord;
    });
  }

  void _switchToCreateNew() {
    setState(() {
      _mode = _ScreenMode.createNew;
      _chosenCoord = null;
      _nameCtrl.clear();
    });
    _fetchCurrentLocation();
  }

  // ── Fotoğraf ──────────────────────────────────────────────────────────────

  Future<void> _pickImage(ImageSource source) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1920,
      maxHeight: 1920,
    );
    if (picked == null || !mounted) return;
    final file = File(picked.path);
    final bytes = await file.length();
    if (bytes > _maxImageBytes) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
            'Dosya çok büyük (${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB). '
            'Maksimum 5 MB yüklenebilir.',
          ),
        ));
      }
      return;
    }
    setState(() => _imageFile = file);
  }

  // ── Submit ────────────────────────────────────────────────────────────────

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final caption = _captionCtrl.text.trim();

      if (_mode == _ScreenMode.postToCoord && _chosenCoord != null) {
        if (caption.isEmpty && _imageFile == null) {
          _showSnack('Lütfen açıklama yazın veya fotoğraf ekleyin');
          return;
        }
        final before = await _visitedBefore();
        await ApiProvider().markVisited(
          coordId: _chosenCoord!.id,
          postCaption: caption.isNotEmpty ? caption : null,
          postImage: _imageFile,
        );
        await _celebrate(
          coordId: _chosenCoord!.id,
          name: _chosenCoord!.name,
          imageUrl: _chosenCoord!.imageUrl,
          latitude: _chosenCoord!.latitude,
          longitude: _chosenCoord!.longitude,
          visitedBefore: before,
        );
        if (mounted) Navigator.pop(context, true);
        return;
      }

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
      final before = await _visitedBefore();
      await ApiProvider().createUserCoord(
        name: name,
        latitude: _currentPosition!.latitude,
        longitude: _currentPosition!.longitude,
        cityId: globalCityId ?? 1,
        typeId: _selectedTypeId,
        postCaption: caption.isNotEmpty ? caption : null,
        postImage: _imageFile,
        useImageAsCoordCover: _selectedTypeId == 71,
      );
      await _celebrate(
        coordId: null,
        name: name,
        imageUrl: '',
        latitude: _currentPosition!.latitude,
        longitude: _currentPosition!.longitude,
        visitedBefore: before,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('🛑 submit hata: $e');
      _showSnack('Bir hata oluştu, tekrar deneyin');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  /// Paylaşımdan önce gezilen yerler: kutlama ekranı yeni açılan başarımları
  /// bununla bulur. Alınamazsa null; paylaşım bundan etkilenmez.
  Future<VisitData?> _visitedBefore() => fetchVisits();

  /// Paylaşım gönderildikten sonra kutlama ve ilerleme ekranını açar.
  Future<void> _celebrate({
    required int? coordId,
    required String name,
    required String imageUrl,
    required double latitude,
    required double longitude,
    required VisitData? visitedBefore,
  }) async {
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => CheckinCelebrationPage(
          coordId: coordId,
          name: name,
          imageUrl: imageUrl,
          latitude: latitude,
          longitude: longitude,
          cityId: globalCityId,
          hasPhoto: _imageFile != null,
          visitsBefore: visitedBefore,
        ),
      ),
    );
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String get _appBarTitle =>
      _mode == _ScreenMode.createNew ? 'Yeni Konum Oluştur' : 'Aktivite Paylaş';

  // ── Build ─────────────────────────────────────────────────────────────────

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
        title: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: Text(
            _appBarTitle,
            key: ValueKey(_appBarTitle),
            style: const TextStyle(
                color: _textPrimary, fontWeight: FontWeight.w800, fontSize: 17),
          ),
        ),
      ),
      body: _FormBody(
        mode: _mode,
        chosenCoord: _chosenCoord,
        allCoords: widget.inRangeCoords,
        captionCtrl: _captionCtrl,
        nameCtrl: _nameCtrl,
        imageFile: _imageFile,
        isSubmitting: _isSubmitting,
        isFetchingLocation: _isFetchingLocation,
        currentPosition: _currentPosition,
        selectedTypeId: _selectedTypeId,
        onPickImage: _pickImage,
        onRemoveImage: () => setState(() => _imageFile = null),
        onTypeSelected: (id) => setState(() => _selectedTypeId = id),
        onRetryLocation: _fetchCurrentLocation,
        onSwitchToCoord: _switchToCoord,
        onSwitchToNew: _switchToCreateNew,
        onSubmit: _submit,
      ),
    );
  }
}

// ─── Form gövdesi ─────────────────────────────────────────────────────────────

class _FormBody extends StatelessWidget {
  final _ScreenMode mode;
  final NearbyCoord? chosenCoord;
  final List<NearbyCoord> allCoords;
  final TextEditingController captionCtrl;
  final TextEditingController nameCtrl;
  final File? imageFile;
  final bool isSubmitting;
  final bool isFetchingLocation;
  final Position? currentPosition;
  final int selectedTypeId;
  final Future<void> Function(ImageSource) onPickImage;
  final VoidCallback onRemoveImage;
  final ValueChanged<int> onTypeSelected;
  final VoidCallback onRetryLocation;
  final ValueChanged<NearbyCoord> onSwitchToCoord;
  final VoidCallback onSwitchToNew;
  final VoidCallback onSubmit;

  const _FormBody({
    required this.mode,
    required this.chosenCoord,
    required this.allCoords,
    required this.captionCtrl,
    required this.nameCtrl,
    required this.imageFile,
    required this.isSubmitting,
    required this.isFetchingLocation,
    required this.currentPosition,
    required this.selectedTypeId,
    required this.onPickImage,
    required this.onRemoveImage,
    required this.onTypeSelected,
    required this.onRetryLocation,
    required this.onSwitchToCoord,
    required this.onSwitchToNew,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── 1. KONUM SEÇİCİ (her zaman en üstte) ──────────────────────────
          _LocationSwitcher(
            mode: mode,
            chosenCoord: chosenCoord,
            allCoords: allCoords,
            isFetchingLocation: isFetchingLocation,
            currentPosition: currentPosition,
            onRetry: onRetryLocation,
            onSwitchToCoord: onSwitchToCoord,
            onSwitchToNew: onSwitchToNew,
          ),
          const SizedBox(height: 20),

          // ── 2. YENİ KONUM ALANLARI (sadece createNew modunda) ─────────────
          if (mode == _ScreenMode.createNew) ...[
            _NameField(controller: nameCtrl),
            const SizedBox(height: 16),
            _CategorySelector(
              selectedTypeId: selectedTypeId,
              onSelected: onTypeSelected,
            ),
            const SizedBox(height: 20),
            if (selectedTypeId != 71) ...[
              _InfoNote(
                text:
                    'Sosyal Konum dışındaki kategorilerde fotoğrafınız yalnızca '
                    'aktivitenize eklenir, konumun kapak görseli olmaz.',
              ),
              const SizedBox(height: 12),
            ],
          ],

          // ── 3. FOTOĞRAF ───────────────────────────────────────────────────
          _ImagePreview(imageFile: imageFile, onRemove: onRemoveImage),
          const SizedBox(height: 16),

          Row(children: [
            Expanded(
              child: _PickButton(
                icon: Icons.camera_alt_rounded,
                label: 'Fotoğraf Çek',
                onTap: () => onPickImage(ImageSource.camera),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _PickButton(
                icon: Icons.photo_library_rounded,
                label: 'Galeriden Seç',
                onTap: () => onPickImage(ImageSource.gallery),
              ),
            ),
          ]),
          const SizedBox(height: 20),

          // ── 4. AÇIKLAMA ───────────────────────────────────────────────────
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _border),
            ),
            child: TextField(
              controller: captionCtrl,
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

          // ── 5. PAYLAŞ butonu ──────────────────────────────────────────────
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isSubmitting ? null : onSubmit,
              icon: isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2),
                    )
                  : const Icon(Icons.send_rounded),
              label: Text(isSubmitting ? 'Gönderiliyor...' : 'Paylaş'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                textStyle:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Inline Konum Seçici ──────────────────────────────────────────────────────
//
// Seçili konum → büyük kart (teal kenarlık + check)
// Diğer konumlar → altta yatay kaydırılabilir küçük chip'ler
// "Yeni Konum" seçeneği → chip listesinin sonunda her zaman görünür

class _LocationSwitcher extends StatelessWidget {
  final _ScreenMode mode;
  final NearbyCoord? chosenCoord;
  final List<NearbyCoord> allCoords;
  final bool isFetchingLocation;
  final Position? currentPosition;
  final VoidCallback onRetry;
  final ValueChanged<NearbyCoord> onSwitchToCoord;
  final VoidCallback onSwitchToNew;

  const _LocationSwitcher({
    required this.mode,
    required this.chosenCoord,
    required this.allCoords,
    required this.isFetchingLocation,
    required this.currentPosition,
    required this.onRetry,
    required this.onSwitchToCoord,
    required this.onSwitchToNew,
  });

  // Alternatif listesi: seçili olmayan koordinatlar
  List<NearbyCoord> get _alternatives => mode == _ScreenMode.createNew
      ? allCoords
      : allCoords.where((c) => c.id != chosenCoord?.id).toList();

  // Alternatif chip'leri göster? (başka konum VEYA "Yeni Konum" seçeneği var)
  bool get _hasAlternatives => allCoords.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Seçili konum kartı ──────────────────────────────────────────────
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.05),
                end: Offset.zero,
              ).animate(anim),
              child: child,
            ),
          ),
          child: mode == _ScreenMode.createNew
              ? _SelectedNewCard(
                  key: const ValueKey('new'),
                  isFetching: isFetchingLocation,
                  position: currentPosition,
                  onRetry: onRetry,
                )
              : _SelectedCoordCard(
                  key: ValueKey(chosenCoord?.id),
                  coord: chosenCoord!,
                ),
        ),

        // ── Alternatifler ───────────────────────────────────────────────────
        if (_hasAlternatives) ...[
          const SizedBox(height: 12),
          const Text(
            'Diğer seçenekler',
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: _textMuted),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 72,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                // Diğer koordinat chip'leri
                ..._alternatives.map((c) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _AlternativeCoordChip(
                        coord: c,
                        onTap: () => onSwitchToCoord(c),
                      ),
                    )),
                // "Yeni Konum" chip — her zaman sonda
                _NewLocationChip(
                  isSelected: mode == _ScreenMode.createNew,
                  onTap: onSwitchToNew,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// ── Seçili koordinat kartı (büyük) ────────────────────────────────────────────

class _SelectedCoordCard extends StatelessWidget {
  final NearbyCoord coord;
  const _SelectedCoordCard({super.key, required this.coord});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _teal, width: 2),
        boxShadow: [
          BoxShadow(
              color: _teal.withOpacity(0.12),
              blurRadius: 12,
              offset: const Offset(0, 4)),
        ],
      ),
      child: Row(children: [
        // Görsel
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: coord.imageUrl.isNotEmpty
              ? CachedNetworkImage(
                  imageUrl: coord.imageUrl,
                  width: 60,
                  height: 60,
                  fit: BoxFit.cover,
                  placeholder: (_, __) =>
                      Container(width: 60, height: 60, color: _tealMid),
                  errorWidget: (_, __, ___) => _PlaceholderThumb(size: 60),
                )
              : _PlaceholderThumb(size: 60),
        ),
        const SizedBox(width: 14),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: _tealPale,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'Seçili konum',
                  style: TextStyle(
                      fontSize: 10, color: _teal, fontWeight: FontWeight.w700),
                ),
              ),
            ]),
            const SizedBox(height: 5),
            Text(
              coord.name,
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ]),
        ),
        const SizedBox(width: 8),
        const Icon(Icons.check_circle_rounded, color: _teal, size: 26),
      ]),
    );
  }
}

// ── Seçili "Yeni Konum" kartı (büyük) ────────────────────────────────────────

class _SelectedNewCard extends StatelessWidget {
  final bool isFetching;
  final Position? position;
  final VoidCallback onRetry;
  const _SelectedNewCard(
      {super.key,
      required this.isFetching,
      required this.position,
      required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final bool hasPos = position != null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _teal, width: 2),
        boxShadow: [
          BoxShadow(
              color: _teal.withOpacity(0.12),
              blurRadius: 12,
              offset: const Offset(0, 4)),
        ],
      ),
      child: Row(children: [
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
              color: _tealPale, borderRadius: BorderRadius.circular(10)),
          child: Icon(
            hasPos
                ? Icons.add_location_alt_rounded
                : Icons.location_off_rounded,
            color: _teal,
            size: 26,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                  color: _tealPale, borderRadius: BorderRadius.circular(6)),
              child: const Text('Yeni konum',
                  style: TextStyle(
                      fontSize: 10, color: _teal, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 5),
            Text(
              isFetching
                  ? 'Konum alınıyor...'
                  : hasPos
                      ? 'Bulunduğun noktaya konum ekle'
                      : 'Konum alınamadı',
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _textPrimary),
            ),
          ]),
        ),
        if (isFetching)
          const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: _teal))
        else if (!hasPos)
          GestureDetector(
            onTap: onRetry,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _tealPale,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _tealMid),
              ),
              child: const Text('Tekrar Dene',
                  style: TextStyle(
                      fontSize: 11, color: _teal, fontWeight: FontWeight.w700)),
            ),
          )
        else
          const Icon(Icons.check_circle_rounded, color: _teal, size: 26),
      ]),
    );
  }
}

// ── Alternatif koordinat chip ─────────────────────────────────────────────────

class _AlternativeCoordChip extends StatelessWidget {
  final NearbyCoord coord;
  final VoidCallback onTap;
  const _AlternativeCoordChip({required this.coord, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 180,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: coord.imageUrl.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: coord.imageUrl,
                    width: 38,
                    height: 38,
                    fit: BoxFit.cover,
                    placeholder: (_, __) =>
                        Container(width: 38, height: 38, color: _tealMid),
                    errorWidget: (_, __, ___) => _PlaceholderThumb(size: 38),
                  )
                : _PlaceholderThumb(size: 38),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              coord.name,
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _textPrimary),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ]),
      ),
    );
  }
}

// ── "Yeni Konum" chip ─────────────────────────────────────────────────────────

class _NewLocationChip extends StatelessWidget {
  final bool isSelected;
  final VoidCallback onTap;
  const _NewLocationChip({required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 130,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? _teal : _tealPale,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isSelected ? _teal : _tealMid, width: 1.5),
        ),
        child: Row(children: [
          Icon(Icons.add_location_alt_rounded,
              size: 20, color: isSelected ? Colors.white : _teal),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Yeni Konum',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : _teal),
            ),
          ),
        ]),
      ),
    );
  }
}

// ─── Ortak küçük widget'lar ───────────────────────────────────────────────────

class _PlaceholderThumb extends StatelessWidget {
  final double size;
  const _PlaceholderThumb({this.size = 54});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        color: _tealPale,
        child: Icon(Icons.place_rounded, color: _teal, size: size * 0.44),
      );
}

class _CategorySelector extends StatelessWidget {
  final int selectedTypeId;
  final ValueChanged<int> onSelected;
  const _CategorySelector(
      {required this.selectedTypeId, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Konum Türü',
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _textPrimary)),
        const SizedBox(height: 10),
        SizedBox(
          height: 42,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final cat = _categories[i];
              final selected = cat.typeId == selectedTypeId;
              return GestureDetector(
                onTap: () => onSelected(cat.typeId),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: selected ? _teal : Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                        color: selected ? _teal : _border, width: 1.5),
                    boxShadow: selected
                        ? [
                            BoxShadow(
                                color: _teal.withOpacity(0.28),
                                blurRadius: 8,
                                offset: const Offset(0, 3))
                          ]
                        : [],
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(cat.icon,
                        size: 15, color: selected ? Colors.white : _teal),
                    const SizedBox(width: 6),
                    Text(cat.label,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: selected ? Colors.white : _textPrimary)),
                  ]),
                ),
              );
            },
          ),
        ),
        if (selectedTypeId == 71) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: _tealPale,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _tealMid),
            ),
            child: Row(children: const [
              Icon(Icons.info_outline_rounded, size: 14, color: _teal),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Sosyal Konum: Yüklediğin fotoğraf konumun kapak görseli olur. '
                  'Hesabın gizliyse konum yalnızca arkadaşlarına görünür.',
                  style: TextStyle(fontSize: 11, color: _teal, height: 1.4),
                ),
              ),
            ]),
          ),
        ],
      ],
    );
  }
}

class _InfoNote extends StatelessWidget {
  final String text;
  const _InfoNote({required this.text});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: _orangePale,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _orangeBorder),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.info_outline_rounded, size: 14, color: _orange),
          const SizedBox(width: 8),
          Expanded(
              child: Text(text,
                  style: const TextStyle(
                      fontSize: 11, color: _orange, height: 1.4))),
        ]),
      );
}

class _NameField extends StatelessWidget {
  final TextEditingController controller;
  const _NameField({required this.controller});
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Konuma bir isim ver',
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: _textPrimary)),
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
      ]);
}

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
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.add_photo_alternate_rounded, size: 40, color: _textMuted),
          SizedBox(height: 8),
          Text('Fotoğraf seçilmedi',
              style: TextStyle(color: _textMuted, fontSize: 13)),
        ])),
      );
    }
    return Stack(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.file(imageFile!,
            height: 200, width: double.infinity, fit: BoxFit.cover),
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
                color: Colors.black.withOpacity(0.55), shape: BoxShape.circle),
            child:
                const Icon(Icons.close_rounded, color: Colors.white, size: 18),
          ),
        ),
      ),
    ]);
  }
}

class _PickButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _PickButton(
      {required this.icon, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 18, color: _teal),
            const SizedBox(width: 7),
            Text(label,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _textPrimary)),
          ]),
        ),
      );
}
