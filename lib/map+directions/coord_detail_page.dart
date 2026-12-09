// 📁 lib/map+directions/coord_detail_page.dart

import 'package:flutter/material.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
import 'package:routeappyeni/social/funciton/comment_model.dart';
import 'package:routeappyeni/social/funciton/comment_section.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────
const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFF3EC9B4);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF4F6F8);
const _border = Color(0xFFEDEBE6);
const _cardBg = Colors.white;
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);
const _indigo = Color(0xFF5C6BC0);
const _indigoPale = Color(0xFFE8EAF6);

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
  List<Comment> _infoComments = [];
  List<Comment> _bizComments = [];

  bool _loadingInfo = true;
  bool _loadingComments = true;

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
            if (mounted) {
              setState(
                  () => _infoComments = v.map(Comment.fromCoordJson).toList());
            }
          }),
        );
      }
      if (widget.isBusinessClaimed) {
        futures.add(
          ApiProvider()
              .getCoordComments(
                  coordId: widget.coordId, commentType: 'business')
              .then((v) {
            if (mounted) {
              setState(
                  () => _bizComments = v.map(Comment.fromCoordJson).toList());
            }
          }),
        );
      }
      await Future.wait(futures);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingComments = false);
    }
  }

  // ─── Comment Submit ─────────────────────────────────────────────────────────

  Future<void> _handleCommentSubmit(
      String text, String? parentId, String commentType) async {
    try {
      final res = await ApiProvider().addCoordComment(
        coordId: widget.coordId,
        text: text,
        commentType: commentType,
        parentId: parentId,
      );
      if (res != null && mounted) {
        await _fetchComments(reset: true);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Yorum gönderilemedi')),
        );
      }
    }
  }

  // ─── Comment Delete ─────────────────────────────────────────────────────────

  Future<void> _handleCommentDelete(String commentId) async {
    await ApiProvider().deleteCoordComment(commentId: commentId);
    if (mounted) await _fetchComments(reset: true);
  }

  // ─── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      appBar: _buildAppBar(),
      body: _buildBody(),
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
            onCommentSubmit: (text, parentId) =>
                _handleCommentSubmit(text, parentId, 'coord_info'),
            onCommentDelete: _handleCommentDelete,
            onUserTap: (nick) => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => VisitProfileScreen(nickName: nick),
              ),
            ),
          ),
          _BusinessTab(
            coordName: widget.coordName,
            comments: _bizComments,
            loadingComments: _loadingComments,
            onRefresh: () => _fetchComments(reset: true),
            onCommentSubmit: (text, parentId) =>
                _handleCommentSubmit(text, parentId, 'business'),
            onCommentDelete: _handleCommentDelete,
            onUserTap: (nick) => Navigator.push(
              // ← ekle
              context,
              MaterialPageRoute(
                builder: (_) => VisitProfileScreen(nickName: nick),
              ),
            ),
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
        onCommentSubmit: (text, parentId) =>
            _handleCommentSubmit(text, parentId, 'coord_info'),
        onCommentDelete: _handleCommentDelete,
        onUserTap: (nick) => Navigator.push(
          // ← ekle
          context,
          MaterialPageRoute(
            builder: (_) => VisitProfileScreen(nickName: nick),
          ),
        ),
      );
    }
    return _BusinessTab(
      coordName: widget.coordName,
      comments: _bizComments,
      loadingComments: _loadingComments,
      onRefresh: () => _fetchComments(reset: true),
      onCommentSubmit: (text, parentId) =>
          _handleCommentSubmit(text, parentId, 'business'),
      onCommentDelete: _handleCommentDelete,
      onUserTap: (nick) => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VisitProfileScreen(nickName: nick),
        ),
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
  final List<Comment> comments;
  final bool loadingInfo;
  final bool loadingComments;
  final int photoIndex;
  final PageController pageCtrl;
  final ValueChanged<int> onPhotoChanged;
  final Future<void> Function() onRefresh;
  final Future<void> Function(String text, String? parentId) onCommentSubmit;
  final Future<void> Function(String commentId) onCommentDelete;
  final void Function(String nickName) onUserTap;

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
    required this.onCommentSubmit,
    required this.onCommentDelete,
    required this.onUserTap,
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
          if (!loadingInfo && _photos.isNotEmpty)
            SliverToBoxAdapter(
              child: _PhotoCarousel(
                photos: _photos,
                index: photoIndex,
                pageCtrl: pageCtrl,
                onChanged: onPhotoChanged,
              ),
            ),
          SliverToBoxAdapter(
            child: loadingInfo
                ? const _InfoShimmer()
                : _InfoBlock(coordInfo: coordInfo),
          ),
          SliverToBoxAdapter(
            child: loadingComments
                ? const _CommentsShimmer()
                : CommentSection(
                    comments: comments,
                    onCommentSubmitted: onCommentSubmit,
                    onCommentDeleted: onCommentDelete,
                    commentSource: 'coord_comments',
                    onUserTap: onUserTap,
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
  final List<Comment> comments;
  final bool loadingComments;
  final Future<void> Function() onRefresh;
  final Future<void> Function(String text, String? parentId) onCommentSubmit;
  final Future<void> Function(String commentId) onCommentDelete;
  final void Function(String nickName) onUserTap;

  const _BusinessTab({
    required this.coordName,
    required this.comments,
    required this.loadingComments,
    required this.onRefresh,
    required this.onCommentSubmit,
    required this.onCommentDelete,
    required this.onUserTap,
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
            child: loadingComments
                ? const _CommentsShimmer()
                : CommentSection(
                    comments: comments,
                    onCommentSubmitted: onCommentSubmit,
                    onCommentDeleted: onCommentDelete,
                    onUserTap: onUserTap,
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
          child: Stack(
            children: [
              PageView.builder(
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
                                Colors.transparent
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (nick.isNotEmpty)
                        Positioned(
                          bottom: 10,
                          left: 12,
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
                                Text('Fotoğraf: @$nick',
                                    style: const TextStyle(
                                        fontSize: 11,
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ),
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
                            child: Text('${i + 1}/${photos.length}',
                                style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600)),
                          ),
                        ),
                    ],
                  );
                },
              ),

              // ── Sol ok ──────────────────────────────────────────────
              if (photos.length > 1 && index > 0)
                Positioned(
                  left: 8,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: GestureDetector(
                      onTap: () => pageCtrl.previousPage(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeInOut,
                      ),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.45),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.chevron_left_rounded,
                            color: Colors.white, size: 20),
                      ),
                    ),
                  ),
                ),

              // ── Sağ ok ──────────────────────────────────────────────
              if (photos.length > 1 && index < photos.length - 1)
                Positioned(
                  right: 8,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: GestureDetector(
                      onTap: () => pageCtrl.nextPage(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeInOut,
                      ),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.45),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.chevron_right_rounded,
                            color: Colors.white, size: 20),
                      ),
                    ),
                  ),
                ),
            ],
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
          GestureDetector(
            onTap: () {
              if (nick.isNotEmpty && nick != 'Anonim') {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => VisitProfileScreen(nickName: nick),
                  ),
                );
              }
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
