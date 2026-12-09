// 📁 lib/map+directions/slider_menu.dart

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/map+directions/coord_detail_page.dart';
import 'package:routeappyeni/globals.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────
const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF4F6F8);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);
const _red = Color(0xFFE53935);
const _indigo = Color(0xFF5C6BC0);
const _amber = Color(0xFFFF8F00);
const _blue = Color(0xFF0288D1);

// ─── CoordStatus Model ────────────────────────────────────────────────────────
class CoordStatus {
  final bool isBusinessClaimed;
  final bool hasApprovedInfo;
  final bool hasPendingInfo;

  const CoordStatus({
    this.isBusinessClaimed = false,
    this.hasApprovedInfo = false,
    this.hasPendingInfo = false,
  });

  factory CoordStatus.fromJson(Map<String, dynamic> j) => CoordStatus(
        isBusinessClaimed: j['is_business_claimed'] == true,
        hasApprovedInfo: j['has_approved_info'] == true,
        hasPendingInfo: j['has_pending_info'] == true,
      );

  bool get hasDetailPage => isBusinessClaimed || hasApprovedInfo;
}

// ─────────────────────────────────────────────────────────────────────────────
// SliderMenuButton  —  3-nokta ikonu, header'da kullanılır
// ─────────────────────────────────────────────────────────────────────────────
class SliderMenuButton extends StatefulWidget {
  final int coordId;
  final String coordName;
  final bool isOwner;
  final int cityId;

  const SliderMenuButton({
    Key? key,
    required this.coordId,
    required this.coordName,
    this.isOwner = false,
    this.cityId = 34,
  }) : super(key: key);

  @override
  State<SliderMenuButton> createState() => _SliderMenuButtonState();
}

class _SliderMenuButtonState extends State<SliderMenuButton> {
  bool _loading = false;

  Future<void> _onTap() async {
    if (_loading) return;
    setState(() => _loading = true);

    try {
      final data = await ApiProvider().getCoordStatus(widget.coordId);
      if (!mounted) return;

      final status =
          data != null ? CoordStatus.fromJson(data) : const CoordStatus();

      showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        useRootNavigator: true, // ← ekle

        builder: (_) => SliderMenuSheet(
          coordId: widget.coordId,
          coordName: widget.coordName,
          status: status,
          isOwner: widget.isOwner,
          cityId: widget.cityId,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Menü yüklenemedi, tekrar dene')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.35),
          borderRadius: BorderRadius.circular(10),
        ),
        child: _loading
            ? const Center(
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2),
                ),
              )
            : const Icon(Icons.more_vert_rounded,
                color: Colors.white, size: 18),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SliderMenuSheet  —  PUBLIC (slider.dart'tan da çağrılabilir)
// ─────────────────────────────────────────────────────────────────────────────
class SliderMenuSheet extends StatelessWidget {
  final int coordId;
  final String coordName;
  final CoordStatus status;
  final bool isOwner;
  final int cityId;

  const SliderMenuSheet({
    Key? key,
    required this.coordId,
    required this.coordName,
    required this.status,
    this.isOwner = false,
    this.cityId = 34,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
          20, 12, 20, 28 + MediaQuery.of(context).padding.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _handle(),
          const SizedBox(height: 16),

          Text(
            coordName,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _textPrimary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 3),
          const Text(
            'Bu konum için ne yapmak istersiniz?',
            style: TextStyle(fontSize: 12, color: _textMuted),
          ),
          const SizedBox(height: 18),
          const Divider(height: 1, color: _border),
          const SizedBox(height: 8),

          // ── 1. Konum Detayları — SADECE business claim varsa ──────────────
          if (status.isBusinessClaimed) ...[
            _MenuItem(
              icon: Icons.info_outline_rounded,
              label: 'Konum Detayları',
              subtitle: 'İşletme bilgileri ve yorumlar',
              color: _teal,
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CoordDetailPage(
                      coordId: coordId,
                      coordName: coordName,
                      isBusinessClaimed: true,
                      hasApprovedInfo: status.hasApprovedInfo,
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 4),
          ],

          // ── 2. Claim edilmemişse ───────────────────────────────────────────

          // ── Paylaş ────────────────────────────────────────────────────────
          _MenuItem(
            icon: Icons.ios_share_rounded,
            label: 'Paylaş',
            subtitle: 'Bu konumu arkadaşlarınla paylaş',
            color: _blue,
            onTap: () {
              Navigator.pop(context);
              // TODO: Share.share('...')
            },
          ),
          const SizedBox(height: 4),

          // ── Raporla ───────────────────────────────────────────────────────
          _MenuItem(
            icon: Icons.flag_outlined,
            label: 'Raporla',
            subtitle: 'Yanlış veya uygunsuz içerik bildir',
            color: _red,
            onTap: () {
              Navigator.pop(context);
              _showReportDialog(context);
            },
          ),

          // ── Konumu Sil — sadece owner görür ──────────────────────────────
          if (isOwner) ...[
            const SizedBox(height: 4),
            _MenuItem(
              icon: Icons.delete_outline_rounded,
              label: 'Konumu Sil',
              subtitle: 'Bu konumu ve bilgilerini kalıcı olarak gizle',
              color: _red,
              onTap: () {
                Navigator.pop(context);
                _showDeleteDialog(context);
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _handle() => Center(
        child: Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: _border,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      );

  // ── Sil Dialog ─────────────────────────────────────────────────────────────
  void _showDeleteDialog(BuildContext context) {
    final messenger = ScaffoldMessenger.of(context); // ← önce al

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: const [
            Icon(Icons.delete_outline_rounded, color: _red, size: 22),
            SizedBox(width: 10),
            Text('Konumu Sil',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ],
        ),
        content: const Text(
          'Bu konumu silmek istediğine emin misin?\n\n'
          'Paylaşımların korunur ama konum adı, fotoğrafı ve '
          'koordinatları gizlenir. Bu işlem geri alınamaz.',
          style: TextStyle(fontSize: 13, height: 1.55),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vazgeç', style: TextStyle(color: _textMuted)),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await _doSoftDelete(messenger); // ← messenger geç
            },
            child: const Text(
              'Evet, Sil',
              style: TextStyle(color: _red, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _doSoftDelete(ScaffoldMessengerState messenger) async {
    messenger.showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                  color: Colors.white, strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Text('Konum siliniyor...'),
          ],
        ),
        duration: Duration(seconds: 10),
      ),
    );

    final ok = await ApiProvider().softDeleteCoord(
      coordId: coordId,
      cityId: cityId,
    );

    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? '✅ Konum silindi. Paylaşımların korunuyor.'
              : '❌ Bir hata oluştu, tekrar dene.',
        ),
        backgroundColor: ok ? _teal : _red,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  // ── Rapor Dialog ───────────────────────────────────────────────────────────

  void _showReportDialog(BuildContext context) {
    String? _selectedReason;

    const reasons = {
      'wrong_info': 'Yanlış bilgi',
      'inappropriate': 'Uygunsuz içerik',
      'duplicate': 'Mükerrer / tekrar konum',
      'spam': 'Spam',
      'child_abuse': 'Çocuk istismarı / CSAE',
      'other': 'Diğer',
    };

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Konumu Raporla',
              style: TextStyle(fontWeight: FontWeight.w800)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Bildiri sebebini seçin:',
                style: TextStyle(fontSize: 13, color: _textMuted),
              ),
              const SizedBox(height: 12),
              ...reasons.entries.map((e) => RadioListTile<String>(
                    dense: true,
                    value: e.key,
                    groupValue: _selectedReason,
                    title: Text(e.value, style: const TextStyle(fontSize: 13)),
                    onChanged: (v) => setState(() => _selectedReason = v),
                    activeColor: _teal,
                  )),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Vazgeç', style: TextStyle(color: _textMuted)),
            ),
            TextButton(
              onPressed: _selectedReason == null
                  ? null
                  : () async {
                      Navigator.pop(ctx);
                      final result = await ApiProvider().reportCoord(
                        coordId: coordId,
                        reason: _selectedReason!,
                      );
                      if (context.mounted) {
                        final msg = switch (result) {
                          'ok' => 'Raporunuz iletildi, teşekkürler.',
                          'duplicate' => 'Bu konumu zaten raporladınız.',
                          _ => 'Bir hata oluştu, tekrar dene.',
                        };
                        final color = switch (result) {
                          'ok' => _teal,
                          'duplicate' => _amber,
                          _ => _red,
                        };
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(msg), backgroundColor: color),
                        );
                      }
                    },
              child: const Text('Raporla',
                  style: TextStyle(color: _red, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _MenuItem
// ─────────────────────────────────────────────────────────────────────────────
class _MenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;
  final VoidCallback? onTap;

  const _MenuItem({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    return Opacity(
      opacity: disabled ? 0.55 : 1.0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: color,
                        )),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: const TextStyle(
                            fontSize: 11, color: _textMuted, height: 1.3)),
                  ],
                ),
              ),
              if (!disabled)
                const Icon(Icons.chevron_right_rounded,
                    color: _textMuted, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _CoordInfoForm  —  Konum Bilgisi Ekle / Yeni Açıklama Öner
// ─────────────────────────────────────────────────────────────────────────────
class _CoordInfoForm extends StatefulWidget {
  final int coordId;
  final bool isSuggestion;

  const _CoordInfoForm({
    required this.coordId,
    this.isSuggestion = false,
  });

  @override
  State<_CoordInfoForm> createState() => _CoordInfoFormState();
}

class _CoordInfoFormState extends State<_CoordInfoForm> {
  final _descCtrl = TextEditingController();
  final List<File> _photos = [];
  bool _isSubmitting = false;

  @override
  void dispose() {
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    if (_photos.length >= 10) {
      _snack('En fazla 10 fotoğraf ekleyebilirsiniz');
      return;
    }
    final picked = await ImagePicker().pickMultiImage();
    if (picked.isEmpty || !mounted) return;

    final remaining = 10 - _photos.length;
    final toAdd = picked.take(remaining).map((x) => File(x.path)).toList();
    setState(() => _photos.addAll(toAdd));

    if (picked.length > remaining) {
      _snack('En fazla 10 fotoğraf eklenebilir, ${remaining} tanesi eklendi');
    }
  }

  Future<void> _submit() async {
    final desc = _descCtrl.text.trim();
    if (desc.isEmpty && _photos.isEmpty) {
      _snack('Lütfen açıklama yazın veya fotoğraf ekleyin');
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      final result = await ApiProvider().submitCoordInfo(
        coordId: widget.coordId,
        description: desc,
        photos: _photos,
      );
      if (result != null && mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(widget.isSuggestion
                ? '✅ Öneriniz iletildi, inceleme sonrası yayınlanacak'
                : '✅ Bilgileriniz iletildi, inceleme sonrası yayınlanacak'),
            backgroundColor: _teal,
          ),
        );
      } else {
        _snack('Bir hata oluştu, tekrar deneyin');
      }
    } catch (e) {
      _snack('Hata: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: _border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              widget.isSuggestion ? 'Yeni Açıklama Öner' : 'Konum Bilgisi Ekle',
              style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary),
            ),
            const SizedBox(height: 4),
            Text(
              widget.isSuggestion
                  ? 'Öneriniz incelenecek; onaylanırsa mevcut açıklamanın yerini alacak.'
                  : 'Onaylandıktan sonra bilgileriniz konumda yayınlanır ve adınız anılır.',
              style:
                  const TextStyle(fontSize: 12, color: _textMuted, height: 1.4),
            ),
            const SizedBox(height: 20),
            const Text('Açıklama',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary)),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: _bgColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: TextField(
                controller: _descCtrl,
                maxLines: 5,
                style: const TextStyle(fontSize: 14, color: _textPrimary),
                decoration: const InputDecoration(
                  hintText:
                      'Konumun tarihi, önemi, ilginç bilgiler, ziyaret ipuçları...',
                  hintStyle: TextStyle(color: _textMuted, fontSize: 13),
                  contentPadding: EdgeInsets.all(14),
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Fotoğraflar',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _textPrimary)),
                Text('${_photos.length}/10',
                    style: const TextStyle(fontSize: 12, color: _textMuted)),
              ],
            ),
            const SizedBox(height: 4),
            const Text('İnsan yüzü içeren fotoğraflar kabul edilmez.',
                style: TextStyle(fontSize: 11, color: _textMuted)),
            const SizedBox(height: 10),
            if (_photos.isNotEmpty) ...[
              SizedBox(
                height: 90,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _photos.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.file(_photos[i],
                            width: 90, height: 90, fit: BoxFit.cover),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: GestureDetector(
                          onTap: () => setState(() => _photos.removeAt(i)),
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.6),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.close_rounded,
                                color: Colors.white, size: 13),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (_photos.length < 10)
              GestureDetector(
                onTap: _pickPhoto,
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: _tealPale,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _tealMid),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_photo_alternate_rounded,
                          color: _teal, size: 18),
                      SizedBox(width: 8),
                      Text('Fotoğraf Ekle',
                          style: TextStyle(
                              color: _teal,
                              fontSize: 13,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _submit,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.send_rounded),
                label: Text(
                    _isSubmitting ? 'Gönderiliyor...' : 'İncelemeye Gönder'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _teal,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  textStyle: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _BusinessClaimForm
// ─────────────────────────────────────────────────────────────────────────────
class _BusinessClaimForm extends StatefulWidget {
  final int coordId;
  final String coordName;

  const _BusinessClaimForm({required this.coordId, required this.coordName});

  @override
  State<_BusinessClaimForm> createState() => _BusinessClaimFormState();
}

class _BusinessClaimFormState extends State<_BusinessClaimForm> {
  final _fullNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _businessNameCtrl = TextEditingController();
  File? _document;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _businessNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDocument() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked != null && mounted) {
      setState(() => _document = File(picked.path));
    }
  }

  Future<void> _submit() async {
    final fullName = _fullNameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final businessName = _businessNameCtrl.text.trim();

    if ([fullName, email, phone, businessName].any((s) => s.isEmpty)) {
      _snack('Lütfen tüm alanları doldurun');
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      final ok = await ApiProvider().submitBusinessClaim(
        coordId: widget.coordId,
        fullName: fullName,
        email: email,
        phone: phone,
        businessName: businessName,
        document: _document,
      );
      if (ok && mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('✅ Talebiniz alındı, inceleme sonrası bilgi verilecek'),
            backgroundColor: _indigo,
          ),
        );
      } else {
        _snack('Bir hata oluştu, tekrar deneyin');
      }
    } catch (e) {
      _snack('Hata: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: _border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            const Text('İşletme Sahipliği Talebi',
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary)),
            const SizedBox(height: 4),
            Text(
              '"${widget.coordName}" konumu için sahiplik talebi oluşturuyorsunuz.',
              style:
                  const TextStyle(fontSize: 12, color: _textMuted, height: 1.4),
            ),
            const SizedBox(height: 20),
            _FieldInput(
                ctrl: _fullNameCtrl,
                label: 'Ad Soyad',
                hint: 'Adınız ve soyadınız',
                icon: Icons.person_outline_rounded),
            const SizedBox(height: 12),
            _FieldInput(
                ctrl: _emailCtrl,
                label: 'E-posta',
                hint: 'iletisim@isletme.com',
                icon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress),
            const SizedBox(height: 12),
            _FieldInput(
                ctrl: _phoneCtrl,
                label: 'Telefon',
                hint: '05XX XXX XX XX',
                icon: Icons.phone_outlined,
                keyboardType: TextInputType.phone),
            const SizedBox(height: 12),
            _FieldInput(
                ctrl: _businessNameCtrl,
                label: 'İşletme Adı',
                hint: 'Resmi işletme adı',
                icon: Icons.store_outlined),
            const SizedBox(height: 16),
            const Text('Aidiyet Belgesi (opsiyonel)',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _textPrimary)),
            const SizedBox(height: 4),
            const Text(
              'Ruhsat, vergi levhası veya kira sözleşmesi. '
              'Belge olmadan da başvurabilirsiniz.',
              style: TextStyle(fontSize: 11, color: _textMuted, height: 1.4),
            ),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: _pickDocument,
              child: Container(
                height: 48,
                decoration: BoxDecoration(
                  color: _document != null ? _tealPale : _bgColor,
                  borderRadius: BorderRadius.circular(12),
                  border:
                      Border.all(color: _document != null ? _tealMid : _border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _document != null
                          ? Icons.check_circle_outline_rounded
                          : Icons.upload_file_rounded,
                      color: _document != null ? _teal : _textMuted,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _document != null ? 'Belge seçildi' : 'Belge Yükle',
                      style: TextStyle(
                        color: _document != null ? _teal : _textMuted,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _submit,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.send_rounded),
                label:
                    Text(_isSubmitting ? 'Gönderiliyor...' : 'Talebi Gönder'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _indigo,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  textStyle: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── _FieldInput ──────────────────────────────────────────────────────────────
class _FieldInput extends StatelessWidget {
  final TextEditingController ctrl;
  final String label;
  final String hint;
  final IconData icon;
  final TextInputType keyboardType;

  const _FieldInput({
    required this.ctrl,
    required this.label,
    required this.hint,
    required this.icon,
    this.keyboardType = TextInputType.text,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _textPrimary)),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: _bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: TextField(
            controller: ctrl,
            keyboardType: keyboardType,
            style: const TextStyle(fontSize: 14, color: _textPrimary),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(color: _textMuted, fontSize: 13),
              prefixIcon: Icon(icon, color: _teal, size: 18),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: InputBorder.none,
            ),
          ),
        ),
      ],
    );
  }
}
