import 'package:routeappyeni/auth/guest.dart';
import 'package:flutter/material.dart';
import 'package:routeappyeni/widgets/tap_burst.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/social/funciton/activity_model.dart';
import 'package:routeappyeni/social/funciton/comment_model.dart';
import 'package:routeappyeni/social/funciton/comment_section.dart';
import '/flask_request/api_provider.dart';
import 'package:routeappyeni/auth/user_session.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF4F6F8);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);
const _likeColor = Color(0xFFF07070);
const _dangerRed = Color(0xFFE05C5C);

// ─────────────────────────────────────────────────────────────────────────────

/// Kullanıcının istek listesindeki mekânlar. Bütün kartlar aynı kümeyi
/// paylaşır: bir kartta eklenen mekân diğer kartlarda da "Listende" görünür.
/// null: henüz yüklenmedi.
final ValueNotifier<Set<int>?> _wishIds = ValueNotifier<Set<int>?>(null);
Future<void>? _wishLoad;

Future<void> _ensureWishIds() => _wishLoad ??= () async {
      final ids = await ApiProvider().fetchWishlistCoordIds();
      _wishIds.value = {...ids, ...?_wishIds.value};
    }();

class ActivityCardOptimized extends StatefulWidget {
  final ActivityModel activity;
  final VoidCallback? onUserTap;
  final void Function(String nickName)? onCommentUserTap;
  final void Function(ActivityModel activity)? onPlaceTap;
  final VoidCallback? onDeleted;

  /// Mekân panelindeki görünüm: fotoğraf kartı doldurur; isim, açıklama ve
  /// beğeni/yorum fotoğrafın üstünde durur. Fotoğrafsız paylaşımda etkisizdir.
  final bool immersive;

  const ActivityCardOptimized({
    Key? key,
    required this.activity,
    this.onUserTap,
    this.onCommentUserTap,
    this.onPlaceTap,
    this.onDeleted,
    this.immersive = false,
  }) : super(key: key);

  @override
  State<ActivityCardOptimized> createState() => _ActivityCardOptimizedState();
}

class _ActivityCardOptimizedState extends State<ActivityCardOptimized> {
  late List<Comment> _comments;
  late bool _isLiked;
  late int _likesCount;
  late int _commentCount;

  bool _likeLock = false;
  bool _wishLock = false;
  bool _captionExpanded = false;
  bool _commentsExpanded = false;
  bool _commentsLoading = false;
  bool _commentsLoaded = false;

  // Kendi gönderimiz mi?
  bool get _isOwnPost {
    final myNick = UserSession().nickName ?? '';
    return myNick.isNotEmpty && widget.activity.nickName == myNick;
  }

  @override
  void initState() {
    super.initState();
    _comments = [];
    _isLiked = widget.activity.isLikedByMe;
    _likesCount = widget.activity.likesCount;
    _commentCount = widget.activity.commentCount;
    if (_canWish) _ensureWishIds();
  }

  // ─── İstek listesi ────────────────────────────────────────────────────────

  /// Başkasının, gerçek bir mekândaki paylaşımı: "ben de gitmek istiyorum"
  /// denebilir. Misafirin istek listesi yoktur.
  bool get _canWish =>
      !isGuest && !_isOwnPost && (widget.activity.coordId ?? 0) != 0;

  Future<void> _toggleWish() async {
    final id = widget.activity.coordId;
    if (id == null || _wishLock) return;
    setState(() => _wishLock = true);
    final result =
        await ApiProvider().toggleWishlist(id, activityId: widget.activity.id);
    if (!mounted) return;
    setState(() => _wishLock = false);
    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Listene eklenemedi, tekrar dene')),
      );
      return;
    }
    final next = {...?_wishIds.value};
    result ? next.add(id) : next.remove(id);
    _wishIds.value = next;
  }

  @override
  void didUpdateWidget(covariant ActivityCardOptimized oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activity != oldWidget.activity) {
      setState(() {
        _isLiked = widget.activity.isLikedByMe;
        _likesCount = widget.activity.likesCount;
        _commentCount = widget.activity.commentCount;
        if (widget.activity.id != oldWidget.activity.id) {
          _comments = [];
          _commentsLoaded = false;
          _commentsExpanded = false;
        }
      });
    }
  }

  // ─── Lazy load comments ───────────────────────────────────────────────────

  Future<void> _loadComments() async {
    if (_commentsLoaded || _commentsLoading) return;
    setState(() => _commentsLoading = true);
    try {
      final response = await ApiProvider().getComments(widget.activity.id);
      if (response != null && mounted) {
        setState(() {
          _comments = response;
          _commentsLoaded = true;
        });
      }
    } catch (e) {
      debugPrint('❌ Comment loading error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Yorumlar yüklenemedi')),
        );
      }
    } finally {
      if (mounted) setState(() => _commentsLoading = false);
    }
  }

  void _toggleComments() {
    setState(() => _commentsExpanded = !_commentsExpanded);
    if (_commentsExpanded && !_commentsLoaded) _loadComments();
  }

  // ─── Like (optimistic UI) ─────────────────────────────────────────────────

  Future<void> _toggleLike() async {
    if (!requireAccount(context)) return;
    if (_likeLock || widget.activity.id == 0) return;
    setState(() => _likeLock = true);
    final prev = _isLiked;
    setState(() {
      _isLiked = !_isLiked;
      _likesCount += _isLiked ? 1 : -1;
    });
    try {
      await ApiProvider().toggleLike(widget.activity.id);
      widget.activity.isLikedByMe = _isLiked;
    } catch (e) {
      setState(() {
        _isLiked = prev;
        _likesCount += _isLiked ? 1 : -1;
      });
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Hata: $e')));
      }
    } finally {
      if (mounted) setState(() => _likeLock = false);
    }
  }

  // ─── Add comment ──────────────────────────────────────────────────────────

  Future<void> _addComment(String text, String? parentId) async {
    try {
      final result = await ApiProvider().addComment(
        activityId: widget.activity.id,
        text: text,
        parentId: parentId,
      );
      if (!mounted) return;
      final session = UserSession();
      final realId = result?['comment_id']?.toString() ??
          'temp_${DateTime.now().millisecondsSinceEpoch}';
      setState(() {
        _comments.add(Comment(
          id: realId,
          text: text,
          nickName: session.nickName ?? 'Ben',
          pfpImageUrl: session.pfpUrl ?? '',
          parentId: parentId,
          createdAt: 'Şimdi',
        ));
        _commentCount += 1;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Yorum eklenemedi')),
        );
      }
    }
  }

  Future<void> _handleDeleteActivity() async {
    // Onay dialogu
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Gönderiyi sil',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        content: const Text(
          'Bu gönderi, beğenileri ve yorumlarıyla birlikte kalıcı olarak silinecek.',
          style: TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: _dangerRed),
            child: const Text('Sil',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      final ok =
          await ApiProvider().deleteActivity(activityId: widget.activity.id);
      if (!mounted) return;
      if (ok) {
        widget.onDeleted?.call(); // üst widget'ı bilgilendir
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gönderi silinemedi')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Hata: $e')),
      );
    }
  }
  // ─── Activity bildir ──────────────────────────────────────────────────────

  Future<void> _handleReportActivity() async {
    const reasons = {
      'spam': 'Spam / İstenmeyen içerik',
      'inappropriate': 'Uygunsuz içerik',
      'misleading': 'Yanıltıcı bilgi',
      'harassment': 'Taciz veya zorbalık',
      'child_abuse': 'Çocuk istismarı / CSAE',
      'other': 'Diğer',
    };

    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          '@${widget.activity.nickName} gönderisini bildir',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        children: reasons.entries
            .map((e) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, e.key),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(e.value, style: const TextStyle(fontSize: 14)),
                  ),
                ))
            .toList(),
      ),
    );

    if (selected == null || !mounted) return;

    final result = await ApiProvider().reportActivity(
      activityId: widget.activity.id,
      reason: selected,
    );

    if (!mounted) return;
    final msg = switch (result) {
      'ok' => 'Gönderi bildirildi ✅',
      'duplicate' => 'Bu gönderiyi zaten raporladınız.',
      _ => 'Bir hata oluştu',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      backgroundColor: _textPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bool hasImage = widget.activity.postImage.isNotEmpty;
    final bool hasCaption = widget.activity.postCaption.isNotEmpty;

    if (widget.immersive && hasImage) return _buildImmersive(hasCaption);

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
      elevation: 0,
      color: _cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: _border, width: 1),
      ),
      // Fotoğraf kartın kenarlarına kadar uzanır; köşeleri kart keser.
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
            child: _buildHeader(placeOnPhoto: hasImage),
          ),
          if (hasImage) _buildPostImage(),
          if (hasCaption)
            Padding(
              padding: EdgeInsets.fromLTRB(12, hasImage ? 10 : 0, 12, 0),
              child: _buildCaption(),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 12, 8),
            child: Row(
              children: [
                _buildLikeButton(),
                const SizedBox(width: 14),
                _buildCommentButton(),
                const Spacer(),
                if (_canWish) _buildWishButton(),
              ],
            ),
          ),
          if (_commentsExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: _buildCommentsSection(),
            ),
        ],
      ),
    );
  }

  /// Uzun yazı iki satırda kesilir; "devamı" ile açılır.
  Widget _buildCaption() {
    const style = TextStyle(fontSize: 15, height: 1.4, color: _textPrimary);
    final text = widget.activity.postCaption;
    return LayoutBuilder(builder: (context, box) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        maxLines: 2,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: box.maxWidth);
      final long = painter.didExceedMaxLines;
      painter.dispose();
      if (!long) return Text(text, style: style);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _captionExpanded = !_captionExpanded),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text,
              style: style,
              maxLines: _captionExpanded ? null : 2,
              overflow: _captionExpanded ? null : TextOverflow.ellipsis,
            ),
            if (!_captionExpanded)
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Text('devamı',
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: _textMuted)),
              ),
          ],
        ),
      );
    });
  }

  /// "Ben de gitmek istiyorum": mekânı istek listesine ekler / çıkarır.
  Widget _buildWishButton() {
    return ValueListenableBuilder<Set<int>?>(
      valueListenable: _wishIds,
      builder: (_, ids, __) {
        final on = ids?.contains(widget.activity.coordId) ?? false;
        return TapBurst(
          icon: Icons.favorite,
          color: _teal,
          enabled: !on && !_wishLock,
          child: Material(
            color: on ? _teal : _tealPale,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _wishLock ? null : _toggleWish,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      on ? Icons.favorite : Icons.favorite_border,
                      size: 15,
                      color: on ? Colors.white : const Color(0xFF1E8E7D),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      on ? 'Listende' : 'Ben de gitmek istiyorum',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: on ? Colors.white : const Color(0xFF1E8E7D),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ─── Header ───────────────────────────────────────────────────────────────

  /// [placeOnPhoto]: mekân adı fotoğrafın üstünde etiket olarak durur;
  /// başlıkta yalnızca zaman kalır ve küçük mekân görseli gösterilmez.
  Widget _buildHeader({bool placeOnPhoto = false}) {
    final bool showPlaceChip = !placeOnPhoto &&
        widget.onPlaceTap != null &&
        widget.activity.placeImageUrl.isNotEmpty &&
        (widget.activity.coordId ?? 0) != 0 &&
        widget.activity.latitude != null &&
        widget.activity.longitude != null;

    final when = _relativeTime(widget.activity.createdAt);
    final hasPlace = !placeOnPhoto && widget.activity.placeName.isNotEmpty;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Avatar
        GestureDetector(
          onTap: widget.onUserTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: _tealMid, width: 1.5),
            ),
            child: ClipOval(
              child: widget.activity.pfpImageUrl.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: widget.activity.pfpImageUrl,
                      fit: BoxFit.cover,
                      memCacheHeight: 100,
                      placeholder: (_, __) => Container(color: _tealPale),
                      errorWidget: (_, __, ___) =>
                          const Icon(Icons.person, color: _textMuted),
                    )
                  : const Icon(Icons.person, color: _textMuted),
            ),
          ),
        ),
        const SizedBox(width: 10),

        // Name + place
        Expanded(
          child: GestureDetector(
            onTap: widget.onUserTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.activity.nickName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: _textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                // Mekân ve zaman tek satırda: "Kız Kalesi · 3 gün önce"
                Row(
                  children: [
                    if (hasPlace) ...[
                      const Icon(Icons.location_on, size: 12, color: _teal),
                      const SizedBox(width: 2),
                      Flexible(
                        child: Text(
                          widget.activity.placeName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, color: _teal),
                        ),
                      ),
                    ],
                    if (when.isNotEmpty)
                      Text(
                        hasPlace ? ' · $when' : when,
                        maxLines: 1,
                        style:
                            const TextStyle(fontSize: 12.5, color: _textMuted),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),

        // Sağda yan yana: mekân görseli ve menü
        if (showPlaceChip) ...[
          _buildPlaceChip(),
          const SizedBox(width: 2),
        ],
        _buildMenu(Colors.grey[400]!),
      ],
    );
  }

  Widget _buildMenu(Color iconColor) {
    return SizedBox(
      width: 28,
      height: 28,
      child: PopupMenuButton<String>(
        padding: EdgeInsets.zero,
        iconSize: 18,
        icon: Icon(Icons.more_vert, size: 18, color: iconColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        itemBuilder: (_) => _isOwnPost
            ? [
                PopupMenuItem(
                  value: 'delete',
                  child: Row(children: [
                    Icon(Icons.delete_rounded, size: 16, color: _dangerRed),
                    const SizedBox(width: 8),
                    Text('Sil',
                        style: TextStyle(
                            fontSize: 13,
                            color: _dangerRed,
                            fontWeight: FontWeight.w600)),
                  ]),
                ),
              ]
            : [
                PopupMenuItem(
                  value: 'report',
                  child: Row(children: [
                    Icon(Icons.flag_rounded, size: 16, color: _dangerRed),
                    const SizedBox(width: 8),
                    Text('Bildir',
                        style: TextStyle(
                            fontSize: 13,
                            color: _dangerRed,
                            fontWeight: FontWeight.w600)),
                  ]),
                ),
              ],
        onSelected: (val) {
          if (val == 'delete') _handleDeleteActivity();
          if (val == 'report') _handleReportActivity();
        },
      ),
    );
  }

  // ─── Mekân paneli görünümü ────────────────────────────────────────────────

  Widget _buildImmersive(bool hasCaption) {
    final a = widget.activity;
    final when = _relativeTime(a.createdAt);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF102824).withOpacity(0.18),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: AspectRatio(
              aspectRatio: 4 / 5,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(
                    imageUrl: a.postImage,
                    fit: BoxFit.cover,
                    memCacheHeight: 900,
                    placeholder: (_, __) => Container(color: _tealPale),
                    errorWidget: (_, __, ___) => Container(
                      color: _tealPale,
                      child: const Icon(Icons.broken_image, color: _teal),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x80061C19),
                          Color(0x00061C19),
                          Color(0x00061C19),
                          Color(0xD9061C19),
                        ],
                        stops: [0.0, 0.26, 0.55, 1.0],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    left: 14,
                    right: 8,
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: widget.onUserTap,
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _tealPale,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: ClipOval(
                              child: a.pfpImageUrl.isNotEmpty
                                  ? CachedNetworkImage(
                                      imageUrl: a.pfpImageUrl,
                                      fit: BoxFit.cover,
                                      memCacheHeight: 100,
                                      errorWidget: (_, __, ___) => const Icon(
                                          Icons.person,
                                          color: _textMuted),
                                    )
                                  : const Icon(Icons.person, color: _textMuted),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: GestureDetector(
                            onTap: widget.onUserTap,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a.nickName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (when.isNotEmpty)
                                  Text(
                                    when,
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.8),
                                      fontSize: 11.5,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        _buildMenu(Colors.white),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 8,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (hasCaption)
                          Padding(
                            padding: const EdgeInsets.only(left: 4, bottom: 4),
                            child: Text(
                              a.postCaption,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                height: 1.4,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        Row(
                          children: [
                            _buildLikeButton(idle: Colors.white),
                            const SizedBox(width: 14),
                            _buildCommentButton(idle: Colors.white),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_commentsExpanded)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _cardColor,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _border),
            ),
            child: _buildCommentsSection(),
          ),
      ],
    );
  }

  /// "04/05/2026 22:42" ya da ISO tarihini "3 gün önce" gibi gösterir.
  /// Çözülemezse gelen metni olduğu gibi döndürür.
  static String _relativeTime(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return '';
    DateTime? t;
    final m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})(?:\s+(\d{2}):(\d{2}))?')
        .firstMatch(text);
    if (m != null) {
      t = DateTime(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!),
          int.parse(m[4] ?? '0'), int.parse(m[5] ?? '0'));
    } else {
      t = DateTime.tryParse(text)?.toLocal();
    }
    if (t == null) return text;
    final d = DateTime.now().difference(t);
    if (d.isNegative || d.inMinutes < 1) return 'şimdi';
    if (d.inMinutes < 60) return '${d.inMinutes} dk önce';
    if (d.inHours < 24) return '${d.inHours} sa önce';
    if (d.inDays < 7) return '${d.inDays} gün önce';
    const months = [
      'Oca',
      'Şub',
      'Mar',
      'Nis',
      'May',
      'Haz',
      'Tem',
      'Ağu',
      'Eyl',
      'Eki',
      'Kas',
      'Ara'
    ];
    final sameYear = t.year == DateTime.now().year;
    return '${t.day} ${months[t.month - 1]}${sameYear ? '' : ' ${t.year}'}';
  }

  Widget _buildPlaceChip() {
    return GestureDetector(
      onTap: () => widget.onPlaceTap?.call(widget.activity),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: CachedNetworkImage(
              imageUrl: widget.activity.placeImageUrl,
              width: 44,
              height: 44,
              fit: BoxFit.cover,
              placeholder: (_, __) =>
                  Container(width: 44, height: 44, color: _tealPale),
              errorWidget: (_, __, ___) => Container(
                width: 44,
                height: 44,
                color: _tealPale,
                child: const Icon(Icons.map, size: 20, color: _teal),
              ),
            ),
          ),
          Positioned(
            bottom: 3,
            right: 3,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.90),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.location_on, size: 10, color: _teal),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPostImage() {
    final place = widget.activity.placeName;
    final canOpen = widget.onPlaceTap != null &&
        (widget.activity.coordId ?? 0) != 0 &&
        widget.activity.latitude != null &&
        widget.activity.longitude != null;
    return Stack(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: CachedNetworkImage(
            imageUrl: widget.activity.postImage,
            width: double.infinity,
            fit: BoxFit.cover,
            memCacheHeight: 800,
            placeholder: (_, __) => Container(height: 200, color: _tealPale),
            errorWidget: (_, __, ___) =>
                const SizedBox(height: 200, child: Icon(Icons.broken_image)),
          ),
        ),
        // Mekân etiketi: paylaşımın nerede yapıldığı fotoğrafın üstünde.
        if (place.isNotEmpty)
          Positioned(
            left: 10,
            right: 10,
            bottom: 10,
            child: Align(
              alignment: Alignment.centerLeft,
              child: GestureDetector(
                onTap: canOpen
                    ? () => widget.onPlaceTap?.call(widget.activity)
                    : null,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 6, 11, 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.52),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.location_on,
                          size: 14, color: Colors.white),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          place,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      if (canOpen)
                        const Icon(Icons.chevron_right_rounded,
                            size: 15, color: Colors.white70),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildLikeButton({Color idle = _textMuted}) {
    return TapBurst(
      icon: Icons.favorite,
      color: _likeColor,
      enabled: !_isLiked && !_likeLock,
      child: InkWell(
        onTap: _toggleLike,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(4.0),
          child: Row(
            children: [
              Icon(
                _isLiked ? Icons.favorite : Icons.favorite_border,
                color: _isLiked ? _likeColor : idle,
                size: 22,
              ),
              const SizedBox(width: 6),
              Text(
                '$_likesCount',
                style: TextStyle(
                  color: _isLiked ? _likeColor : idle,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCommentButton({Color idle = _textMuted}) {
    return InkWell(
      onTap: _toggleComments,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(4.0),
        child: Row(
          children: [
            Icon(
              _commentsExpanded
                  ? Icons.chat_bubble_rounded
                  : Icons.chat_bubble_outline_rounded,
              color: _commentsExpanded ? _teal : idle,
              size: 22,
            ),
            const SizedBox(width: 6),
            Text(
              '$_commentCount',
              style: TextStyle(
                color: _commentsExpanded ? _teal : idle,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommentsSection() {
    if (_commentsLoading) {
      return const Padding(
        padding: EdgeInsets.all(16.0),
        child: Center(child: CircularProgressIndicator(color: _teal)),
      );
    }
    if (!_commentsLoaded) {
      return const Padding(
        padding: EdgeInsets.all(16.0),
        child: Center(child: Text('Yorumlar yükleniyor...')),
      );
    }
    return CommentSection(
      comments: _comments,
      onCommentSubmitted: _addComment,
      onCommentDeleted: (commentId) async {
        await ApiProvider().deleteComment(commentId: commentId);
        setState(() {
          _comments.removeWhere((c) => c.id == commentId);
          _commentCount = (_commentCount - 1).clamp(0, _commentCount);
        });
      },
      onUserTap: widget.onCommentUserTap,
      commentSource: 'comments',
      isActivityOwner: _isOwnPost, // ← EKLE
    );
  }
}
