// 📁 lib/map+directions/wiki_info_card.dart
//
// Mekân panelinde Vikipedi özeti. Eşleşen madde yoksa hiçbir şey çizmez.
// Metin CC BY-SA lisanslıdır: kaynak adı ve madde bağlantısı her zaman
// görünür kalmalıdır.
import 'dart:ui' show PlatformDispatcher;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:url_launcher/url_launcher.dart';

const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFEAF7F5);
const _textPrimary = Color(0xFF1C1C1C);
const _textBody = Color(0xFF4A4A4A);
const _textMuted = Color(0xFF9B9B9B);

/// Aynı oturumda aynı mekân tekrar açılınca ağa gitmemek için.
final Map<String, Map<String, dynamic>?> _memo = {};

String _deviceLang() {
  final code = PlatformDispatcher.instance.locale.languageCode.toLowerCase();
  return const {'tr', 'en', 'de', 'ru'}.contains(code) ? code : 'en';
}

class WikiInfoCard extends StatefulWidget {
  final int coordId;
  const WikiInfoCard({super.key, required this.coordId});

  @override
  State<WikiInfoCard> createState() => _WikiInfoCardState();
}

class _WikiInfoCardState extends State<WikiInfoCard> {
  Map<String, dynamic>? _info;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(WikiInfoCard old) {
    super.didUpdateWidget(old);
    if (old.coordId != widget.coordId) {
      _info = null;
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.coordId;
    if (id <= 0) return;
    final lang = _deviceLang();
    final key = '$id:$lang';
    Map<String, dynamic>? info;
    if (_memo.containsKey(key)) {
      info = _memo[key];
    } else {
      info = await ApiProvider().getCoordWiki(coordId: id, lang: lang);
      // Ağ hatası (null) ezberlenmez; "yok" yanıtı ezberlenir.
      if (info != null) _memo[key] = info['found'] == true ? info : null;
      if (info?['found'] != true) info = null;
    }
    if (!mounted || id != widget.coordId) return;
    setState(() => _info = info);
  }

  void _openSheet() {
    final info = _info;
    if (info == null) return;
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _WikiSheet(info: info),
    );
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: info == null
          ? const SizedBox(width: double.infinity)
          : Material(
              color: Colors.white,
              child: InkWell(
                onTap: _openSheet,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: Color(0xFFEFEDE8)),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (info['extract'] as String? ?? '').trim(),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          height: 1.42,
                          color: _textBody,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(Icons.menu_book_rounded,
                              size: 13, color: _textMuted),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Kaynak: ${info['source'] ?? 'Wikipedia'} · '
                              '${info['license'] ?? 'CC BY-SA'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: _textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const Text(
                            'Devamını oku',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _teal,
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded,
                              size: 16, color: _teal),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _WikiSheet extends StatelessWidget {
  final Map<String, dynamic> info;
  const _WikiSheet({required this.info});

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final title = info['title'] as String? ?? '';
    final extract = (info['extract'] as String? ?? '').trim();
    final imageUrl = info['image_url'] as String? ?? '';
    final pageUrl = info['page_url'] as String? ?? '';
    final source = info['source'] as String? ?? 'Wikipedia';
    final license = info['license'] as String? ?? 'CC BY-SA';

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.4,
      maxChildSize: 0.94,
      expand: false,
      builder: (_, controller) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListView(
          controller: controller,
          padding: EdgeInsets.only(
            bottom: 24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (imageUrl.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: AspectRatio(
                    aspectRatio: 16 / 10,
                    child: CachedNetworkImage(
                      imageUrl: imageUrl,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(color: _tealPale),
                      errorWidget: (_, __, ___) => Container(
                        color: _tealPale,
                        child: const Icon(Icons.image_outlined,
                            color: _teal, size: 36),
                      ),
                    ),
                  ),
                ),
              ),
            if (imageUrl.isNotEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 6, 20, 0),
                child: Text(
                  'Görsel: Wikimedia Commons',
                  style: TextStyle(fontSize: 10.5, color: _textMuted),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  height: 1.15,
                  color: _textPrimary,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Text(
                extract,
                style: const TextStyle(
                  fontSize: 15.5,
                  height: 1.55,
                  color: _textBody,
                ),
              ),
            ),
            if (pageUrl.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _tealPale,
                    foregroundColor: _teal,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () => _open(pageUrl),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: Text(
                    '$source\'de tamamını oku',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Text(
                'Bu metin $source maddesinden alınmıştır ve $license lisansı '
                'ile paylaşılmaktadır.',
                style: const TextStyle(
                  fontSize: 11.5,
                  height: 1.4,
                  color: _textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
