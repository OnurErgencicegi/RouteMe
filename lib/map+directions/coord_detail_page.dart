// 📁 lib/map+directions/coord_detail_page.dart

import 'package:flutter/material.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────
const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFF3EC9B4);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF7F5F2);
const _border = Color(0xFFEDEBE6);
const _cardBg = Colors.white;
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);
const _indigo = Color(0xFF5C6BC0);
const _indigoPale = Color(0xFFE8EAF6);
const _gold = Color(0xFFFFB300);
const _goldPale = Color(0xFFFFF8E1);

// ─────────────────────────────────────────────────────────────────────────────
// CoordDetailPage
// ─────────────────────────────────────────────────────────────────────────────
class CoordDetailPage extends StatefulWidget {
  final int coordId;
  final String coordName;
  final bool isBusinessClaimed;
  final bool hasApprovedInfo;

  const CoordDetailPage({
    Key? key,
    required this.coordId,
    required this.coordName,
    required this.isBusinessClaimed,
    required this.hasApprovedInfo,
  }) : super(key: key);

  @override
  State<CoordDetailPage> createState() => _CoordDetailPageState();
}

class _CoordDetailPageState extends State<CoordDetailPage>
    with SingleTickerProviderStateMixin {
  TabController? _tabController;
  int _currentTab = 0;

  Map<String, dynamic>? _coordInfo;
  List<Map<String, dynamic>> _infoComments = [];
  List<Map<String, dynamic>> _bizComments = [];

  bool _loadingInfo = true;
  bool _loadingComments = true;

  final _commentCtrl = TextEditingController();
  bool _submitting = false;

  final _pageCtrl = PageController();
  int _photoIndex = 0;

  bool get _hasBoth => widget.isBusinessClaimed && widget.hasApprovedInfo;

  String get _activeCommentType {
    if (_hasBoth) return _currentTab == 0 ? 'coord_info' : 'business';
    return widget.isBusinessClaimed ? 'business' : 'coord_info';
  }

  // ─── Lifecycle ─────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    if (_hasBoth) {
      _tabController = TabController(length: 2, vsync: this);
      _tabController!.addListener(() {
        if (!_tabController!.indexIsChanging && mounted) {
          setState(() => _currentTab = _tabController!.index);
        }
      });
    }
    _fetchAll();
  }

  @override
  void dispose() {
    _tabController?.dispose();
    _commentCtrl.dispose();
    _pageCtrl.dispose();
    super.dispose();
  }

  // ─── Data ──────────────────────────────────────────────────────────────────

  Future<void> _fetchAll() async {
    await Future.wait([_fetchInfo(), _fetchComments()]);
  }

  Future<void> _fetchInfo() async {
    if (!widget.hasApprovedInfo) {
      if (mounted) setState(() => _loadingInfo = false);
      return;
    }
    try {
      final res = await ApiProvider().getCoordInfo(widget.coordId);
      if (mounted) {
        setState(() {
          _coordInfo = res?['info'] as Map<String, dynamic>?;
          _loadingInfo = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingInfo = false);
    }
  }

  Future<void> _fetchComments({bool reset = false}) async {
    if (reset && mounted) {
      setState(() {
        _infoComments = [];
        _bizComments = [];
      });
    }
    try {
      final futures = <Future>[];
      if (widget.hasApprovedInfo) {
        futures.add(
          ApiProvider()
              .getCoordComments(
                  coordId: widget.coordId, commentType: 'coord_info')
              .then((v) {
            if (mounted) setState(() => _infoComments = v);
          }),
        );
      }
      if (widget.isBusinessClaimed) {
        futures.add(
          ApiProvider()
              .getCoordComments(
                  coordId: widget.coordId, commentType: 'business')
              .then((v) {
            if (mounted) setState(() => _bizComments = v);
          }),
        );
      }
      await Future.wait(futures);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingComments = false);
    }
  }

  Future<void> _submitComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _submitting = true);
    try {
      final res = await ApiProvider().addCoordComment(
        coordId: widget.coordId,
        text: text,
        commentType: _activeCommentType,
      );
      if (res != null && mounted) {
        _commentCtrl.clear();
        FocusScope.of(context).unfocus();
        await _fetchComments(reset: true);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Yorum gönderilemedi')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // ─── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          Expanded(child: _buildBody()),
          _buildCommentBar(),
        ],
      ),
    );
  }

  // ── AppBar ─────────────────────────────────────────────────────────────────

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: false,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new_rounded,
            size: 18, color: _textPrimary),
        onPressed: () => Navigator.pop(context),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.coordName,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _textPrimary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            _hasBoth
                ? 'Topluluk & İşletme'
                : widget.isBusinessClaimed
                    ? 'Onaylı İşletme'
                    : 'Topluluk Bilgisi',
            style: const TextStyle(fontSize: 11, color: _textMuted),
          ),
        ],
      ),
      bottom: _hasBoth
          ? TabBar(
              controller: _tabController,
              labelColor: _teal,
              unselectedLabelColor: _textMuted,
              indicatorColor: _teal,
              indicatorWeight: 2.5,
              labelStyle:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              unselectedLabelStyle:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              tabs: const [
                Tab(text: 'Topluluk'),
                Tab(text: 'İşletme'),
              ],
            )
          : null,
    );
  }

  // ── Body router ────────────────────────────────────────────────────────────

  Widget _buildBody() {
    if (_hasBoth && _tabController != null) {
      return TabBarView(
        controller: _tabController,
        children: [
          _CommunityTab(
            coordId: widget.coordId,
            coordInfo: _coordInfo,
            comments: _infoComments,
            loadingInfo: _loadingInfo,
            loadingComments: _loadingComments,
            photoIndex: _photoIndex,
            pageCtrl: _pageCtrl,
            onPhotoChanged: (i) => setState(() => _photoIndex = i),
            onRefresh: _fetchAll,
          ),
          _BusinessTab(
            coordName: widget.coordName,
            comments: _bizComments,
            loadingComments: _loadingComments,
            onRefresh: () => _fetchComments(reset: true),
          ),
        ],
      );
    }
    if (widget.hasApprovedInfo) {
      return _CommunityTab(
        coordId: widget.coordId,
        coordInfo: _coordInfo,
        comments: _infoComments,
        loadingInfo: _loadingInfo,
        loadingComments: _loadingComments,
        photoIndex: _photoIndex,
        pageCtrl: _pageCtrl,
        onPhotoChanged: (i) => setState(() => _photoIndex = i),
        onRefresh: _fetchAll,
      );
    }
    return _BusinessTab(
      coordName: widget.coordName,
      comments: _bizComments,
      loadingComments: _loadingComments,
      onRefresh: () => _fetchComments(reset: true),
    );
  }

  // ── Yorum çubuğu ───────────────────────────────────────────────────────────

  Widget _buildCommentBar() {
    final insets = MediaQuery.of(context).viewInsets;
    final isBiz = _activeCommentType == 'business';
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: _border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(14, 10, 14, 10 + insets.bottom),
      child: Row(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: _bgColor,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: _border),
              ),
              child: TextField(
                controller: _commentCtrl,
                maxLines: null,
                style: const TextStyle(fontSize: 14, color: _textPrimary),
                decoration: InputDecoration(
                  hintText: isBiz
                      ? 'Deneyimini paylaş — başkaları okuyacak 👀'
                      : 'Aklındaki soruyu sor ya da bildiğini yaz ✍️',
                  hintStyle: const TextStyle(color: _textMuted, fontSize: 13),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  border: InputBorder.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: _submitting ? null : _submitComment,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isBiz ? _indigo : _teal,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: (isBiz ? _indigo : _teal).withOpacity(0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: _submitting
                  ? const Center(
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2),
                      ),
                    )
                  : const Icon(Icons.send_rounded,
                      color: Colors.white, size: 18),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _CommunityTab
// ─────────────────────────────────────────────────────────────────────────────
class _CommunityTab extends StatelessWidget {
  final int coordId;
  final Map<String, dynamic>? coordInfo;
  final List<Map<String, dynamic>> comments;
  final bool loadingInfo;
  final bool loadingComments;
  final int photoIndex;
  final PageController pageCtrl;
  final ValueChanged<int> onPhotoChanged;
  final Future<void> Function() onRefresh;

  const _CommunityTab({
    required this.coordId,
    required this.coordInfo,
    required this.comments,
    required this.loadingInfo,
    required this.loadingComments,
    required this.photoIndex,
    required this.pageCtrl,
    required this.onPhotoChanged,
    required this.onRefresh,
  });

  List<Map<String, dynamic>> get _photos =>
      List<Map<String, dynamic>>.from(coordInfo?['photos'] ?? []);

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: _teal,
      onRefresh: onRefresh,
      child: CustomScrollView(
        slivers: [
          // Fotoğraf carousel
          if (!loadingInfo && _photos.isNotEmpty)
            SliverToBoxAdapter(
              child: _PhotoCarousel(
                photos: _photos,
                index: photoIndex,
                pageCtrl: pageCtrl,
                onChanged: onPhotoChanged,
              ),
            ),

          // Info block
          SliverToBoxAdapter(
            child: loadingInfo
                ? const _InfoShimmer()
                : _InfoBlock(coordInfo: coordInfo),
          ),

          // Yorum başlığı
          SliverToBoxAdapter(
            child: _SectionHeader(
              icon: Icons.forum_outlined,
              label: 'Topluluk Yorumları',
              count: comments.length,
              color: _teal,
            ),
          ),

          // Yorum prompt bandı
          const SliverToBoxAdapter(child: _CommentPromptBand(isBiz: false)),

          // Yorumlar
          if (loadingComments)
            const SliverToBoxAdapter(child: _CommentsShimmer())
          else if (comments.isEmpty)
            const SliverToBoxAdapter(
              child: _EmptyComments(
                title: 'Henüz hiç yorum yok',
                subtitle:
                    'Bu mekânı bilen ilk kişi sensin gibi görünüyor.\nDeneyimini paylaş, sonraki ziyaretçiye yardım et.',
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, i) => _CommentTile(comment: comments[i]),
                childCount: comments.length,
              ),
            ),

          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _BusinessTab
// ─────────────────────────────────────────────────────────────────────────────
class _BusinessTab extends StatelessWidget {
  final String coordName;
  final List<Map<String, dynamic>> comments;
  final bool loadingComments;
  final Future<void> Function() onRefresh;

  const _BusinessTab({
    required this.coordName,
    required this.comments,
    required this.loadingComments,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: _indigo,
      onRefresh: onRefresh,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _BusinessBadge(name: coordName)),

          SliverToBoxAdapter(
            child: _SectionHeader(
              icon: Icons.chat_bubble_outline_rounded,
              label: 'Müşteri Yorumları',
              count: comments.length,
              color: _indigo,
            ),
          ),

          // Yorum prompt bandı
          const SliverToBoxAdapter(child: _CommentPromptBand(isBiz: true)),

          if (loadingComments)
            const SliverToBoxAdapter(child: _CommentsShimmer())
          else if (comments.isEmpty)
            const SliverToBoxAdapter(
              child: _EmptyComments(
                title: 'İlk yorumu sen yaz',
                subtitle:
                    'Buraya giden herkes senin yazdıklarını okuyacak.\nBir deneyimin varsa paylaş — bir kişiye bile yardım etse değer.',
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, i) => _CommentTile(comment: comments[i]),
                childCount: comments.length,
              ),
            ),

          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _PhotoCarousel
// ─────────────────────────────────────────────────────────────────────────────
class _PhotoCarousel extends StatelessWidget {
  final List<Map<String, dynamic>> photos;
  final int index;
  final PageController pageCtrl;
  final ValueChanged<int> onChanged;

  const _PhotoCarousel({
    required this.photos,
    required this.index,
    required this.pageCtrl,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 240,
          child: PageView.builder(
            controller: pageCtrl,
            itemCount: photos.length,
            onPageChanged: onChanged,
            itemBuilder: (_, i) {
              final url = photos[i]['photo_url'] as String? ?? '';
              final contributor =
                  photos[i]['contributor'] as Map<String, dynamic>?;
              final nick = contributor?['nick_name'] as String? ?? '';

              return Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(
                    url,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      color: _border,
                      child: const Icon(Icons.broken_image_rounded,
                          color: _textMuted, size: 32),
                    ),
                  ),
                  // Gradient scrim altta
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      height: 60,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            Colors.black.withOpacity(0.55),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                  // "Fotoğraf: @nick" etiketi
                  if (nick.isNotEmpty)
                    Positioned(
                      bottom: 10,
                      left: 12,
                      child: GestureDetector(
                        onTap: () {
                          // TODO: navigate to profile
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.45),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.photo_camera_rounded,
                                  size: 11, color: Colors.white70),
                              const SizedBox(width: 5),
                              Text(
                                'Fotoğraf: @$nick',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  // Fotoğraf sayacı
                  if (photos.length > 1)
                    Positioned(
                      bottom: 10,
                      right: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.45),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${i + 1}/${photos.length}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        if (photos.length > 1) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              photos.length,
              (i) => AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: i == index ? 20 : 6,
                height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: i == index ? _teal : _border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _InfoBlock
// ─────────────────────────────────────────────────────────────────────────────
class _InfoBlock extends StatefulWidget {
  final Map<String, dynamic>? coordInfo;
  const _InfoBlock({required this.coordInfo});

  @override
  State<_InfoBlock> createState() => _InfoBlockState();
}

class _InfoBlockState extends State<_InfoBlock> {
  bool _expanded = false;
  static const int _previewLines = 4;

  @override
  Widget build(BuildContext context) {
    if (widget.coordInfo == null) return const SizedBox.shrink();

    final description = widget.coordInfo!['description'] as String? ?? '';
    final contributor =
        widget.coordInfo!['contributor'] as Map<String, dynamic>?;
    final nick = contributor?['nick_name'] as String? ?? 'Anonim';
    final pfp = contributor?['pfp_image_url'] as String?;

    return Container(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Başlık satırı
          Row(
            children: [
              const Text(
                'Hakkında',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _tealPale,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.verified_rounded, color: _teal, size: 11),
                    SizedBox(width: 4),
                    Text(
                      'Topluluk onaylı',
                      style: TextStyle(
                        fontSize: 10,
                        color: _teal,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (description.isNotEmpty) ...[
            const SizedBox(height: 12),
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 250),
              crossFadeState: _expanded
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              firstChild: Text(
                description,
                maxLines: _previewLines,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  color: _textPrimary,
                  height: 1.65,
                ),
              ),
              secondChild: Text(
                description,
                style: const TextStyle(
                  fontSize: 14,
                  color: _textPrimary,
                  height: 1.65,
                ),
              ),
            ),
            // "Daha fazla / Daha az" linki
            if (description.length > 200) ...[
              const SizedBox(height: 6),
              GestureDetector(
                onTap: () => setState(() => _expanded = !_expanded),
                child: Text(
                  _expanded ? 'Daha az göster' : 'Tamamını oku →',
                  style: const TextStyle(
                    fontSize: 12,
                    color: _teal,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),
          ],

          // Contributor satırı
          GestureDetector(
            onTap: () {
              // TODO: navigate to profile
            },
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: _tealPale,
                  backgroundImage: pfp != null ? NetworkImage(pfp) : null,
                  child: pfp == null
                      ? Text(
                          nick.isNotEmpty ? nick[0].toUpperCase() : '?',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _teal,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '@$nick',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _teal,
                      ),
                    ),
                    const Text(
                      'Bu bilgiyi yazdı',
                      style: TextStyle(fontSize: 10, color: _textMuted),
                    ),
                  ],
                ),
                const Spacer(),
                const Icon(Icons.chevron_right_rounded,
                    color: _textMuted, size: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _BusinessBadge
// ─────────────────────────────────────────────────────────────────────────────
class _BusinessBadge extends StatelessWidget {
  final String name;
  const _BusinessBadge({required this.name});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: _indigoPale,
              borderRadius: BorderRadius.circular(16),
            ),
            child:
                const Icon(Icons.storefront_rounded, color: _indigo, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                  ),
                ),
                const Text(
                  'Sahiplenilmiş İşletme',
                  style: TextStyle(fontSize: 12, color: _textMuted),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: _indigoPale,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.verified_rounded, color: _indigo, size: 12),
                SizedBox(width: 4),
                Text(
                  'Onaylı',
                  style: TextStyle(
                    fontSize: 11,
                    color: _indigo,
                    fontWeight: FontWeight.w600,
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

// ─────────────────────────────────────────────────────────────────────────────
// _SectionHeader
// ─────────────────────────────────────────────────────────────────────────────
class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final Color color;

  const _SectionHeader({
    required this.icon,
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const Spacer(),
          if (count > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: color.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$count yorum',
                style: TextStyle(
                  fontSize: 11,
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _CommentPromptBand  —  yorum yazmayı tetikleyen ince bant
// ─────────────────────────────────────────────────────────────────────────────
class _CommentPromptBand extends StatelessWidget {
  final bool isBiz;
  const _CommentPromptBand({required this.isBiz});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isBiz ? _indigoPale : _tealPale,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isBiz ? _indigo.withOpacity(0.2) : _tealMid,
        ),
      ),
      child: Row(
        children: [
          Text(
            isBiz ? '💬' : '✍️',
            style: const TextStyle(fontSize: 15),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isBiz
                  ? 'Buraya gittin mi? Deneyimini paylaş — sonraki ziyaretçi sana soracak.'
                  : 'Bildiğin bir şey var mı? Yazdıkların bu mekânı daha iyi bir yere koyar.',
              style: TextStyle(
                fontSize: 12,
                color: isBiz ? _indigo : _teal,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _CommentTile
// ─────────────────────────────────────────────────────────────────────────────
class _CommentTile extends StatelessWidget {
  final Map<String, dynamic> comment;
  const _CommentTile({required this.comment});

  String _timeAgo(String? raw) {
    if (raw == null) return '';
    try {
      final dt = DateTime.parse(raw).toLocal();
      final diff = DateTime.now().difference(dt);
      if (diff.inSeconds < 60) return 'Az önce';
      if (diff.inMinutes < 60) return '${diff.inMinutes}dk';
      if (diff.inHours < 24) return '${diff.inHours}sa';
      if (diff.inDays < 7) return '${diff.inDays}g';
      return '${dt.day}.${dt.month}.${dt.year}';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = comment['user'] as Map<String, dynamic>? ?? {};
    final nick = user['nick_name'] as String? ?? 'Kullanıcı';
    final pfp = user['pfp_image_url'] as String?;
    final text = comment['text'] as String? ?? '';
    final createdAt = comment['created_at'] as String?;
    final replyCount = comment['reply_count'] as int? ?? 0;

    return Container(
      color: _cardBg,
      margin: const EdgeInsets.only(bottom: 1),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Avatar — tıklanabilir
          GestureDetector(
            onTap: () {
              // TODO: navigate to profile
            },
            child: CircleAvatar(
              radius: 18,
              backgroundColor: _tealPale,
              backgroundImage: pfp != null ? NetworkImage(pfp) : null,
              child: pfp == null
                  ? Text(
                      nick.isNotEmpty ? nick[0].toUpperCase() : '?',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _teal,
                      ),
                    )
                  : null,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: () {
                        // TODO: navigate to profile
                      },
                      child: Text(
                        '@$nick',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _textPrimary,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      _timeAgo(createdAt),
                      style: const TextStyle(fontSize: 11, color: _textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  text,
                  style: const TextStyle(
                    fontSize: 13,
                    color: _textPrimary,
                    height: 1.5,
                  ),
                ),
                if (replyCount > 0) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _tealPale,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$replyCount yanıt →',
                      style: const TextStyle(
                        fontSize: 11,
                        color: _teal,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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

// ─────────────────────────────────────────────────────────────────────────────
// _EmptyComments
// ─────────────────────────────────────────────────────────────────────────────
class _EmptyComments extends StatelessWidget {
  final String title;
  final String subtitle;
  const _EmptyComments({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 28),
      child: Column(
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: _tealPale,
              shape: BoxShape.circle,
              border: Border.all(color: _tealMid, width: 1.5),
            ),
            child: const Icon(Icons.chat_bubble_outline_rounded,
                color: _teal, size: 28),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: _textMuted,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _InfoShimmer
// ─────────────────────────────────────────────────────────────────────────────
class _InfoShimmer extends StatelessWidget {
  const _InfoShimmer();

  static Widget _box(double w, double h) => Container(
        width: w,
        height: h,
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: _border,
          borderRadius: BorderRadius.circular(6),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _box(90, 14),
          _box(double.infinity, 13),
          _box(double.infinity, 13),
          _box(200, 13),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _CommentsShimmer
// ─────────────────────────────────────────────────────────────────────────────
class _CommentsShimmer extends StatelessWidget {
  const _CommentsShimmer();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        3,
        (_) => Container(
          color: Colors.white,
          margin: const EdgeInsets.only(bottom: 1),
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: _border,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 100,
                      height: 12,
                      decoration: BoxDecoration(
                        color: _border,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      height: 12,
                      decoration: BoxDecoration(
                        color: _border,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: 150,
                      height: 12,
                      decoration: BoxDecoration(
                        color: _border,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
