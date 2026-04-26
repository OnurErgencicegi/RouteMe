import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:routeappyeni/social/funciton/visit_user_profile.dart';
import 'package:routeappyeni/map+directions/map/map.dart';

// ─── Renkler (social_page ile aynı) ─────────────────────────────────────────
const _teal = Color(0xFF2BAE9A);
const _cardColor = Color(0xFFFFFFFF);
const _border = Color(0xFFEDEBE6);
const _textMuted = Color(0xFF9B9B9B);
const _bg = Color(0xFFF7F6F3);
const _textDark = Color(0xFF1A1A1A);

// ─── Supabase client ─────────────────────────────────────────────────────────
final _supabase = Supabase.instance.client;

// ─────────────────────────────────────────────────────────────────────────────
// SearchOverlay
// ─────────────────────────────────────────────────────────────────────────────
class SearchOverlay extends StatefulWidget {
  const SearchOverlay({Key? key}) : super(key: key);

  @override
  State<SearchOverlay> createState() => _SearchOverlayState();
}

class _SearchOverlayState extends State<SearchOverlay>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  // Debounce
  Timer? _debounce;
  String _query = '';

  // Tab index → hangi aramanın tetikleneceğini bilmek için
  int _activeTab = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this)
      ..addListener(() {
        if (_tabController.indexIsChanging) return;
        setState(() => _activeTab = _tabController.index);
        // Tab değişince mevcut sorguyu o tab'da yeniden çalıştır
        _onQueryChanged(_query);
      });

    // Keyboard otomatik aç
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _focusNode.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            // ── Arama çubuğu + Geri butonu ───────────────────────────────
            Container(
              color: _cardColor,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  // Geri
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: const Icon(Icons.arrow_back_ios_new_rounded,
                        size: 20, color: _textDark),
                  ),
                  const SizedBox(width: 10),
                  // Input
                  Expanded(
                    child: Container(
                      height: 40,
                      decoration: BoxDecoration(
                        color: _bg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _border),
                      ),
                      child: TextField(
                        controller: _searchController,
                        focusNode: _focusNode,
                        style: const TextStyle(fontSize: 14, color: _textDark),
                        decoration: InputDecoration(
                          hintText: _hintForTab(_activeTab),
                          hintStyle:
                              const TextStyle(fontSize: 14, color: _textMuted),
                          prefixIcon: const Icon(Icons.search_rounded,
                              size: 18, color: _textMuted),
                          suffixIcon: _query.isNotEmpty
                              ? GestureDetector(
                                  onTap: () {
                                    _searchController.clear();
                                    _onQueryChanged('');
                                  },
                                  child: const Icon(Icons.close_rounded,
                                      size: 18, color: _textMuted),
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 11),
                        ),
                        onChanged: _onQueryChanged,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Tab Bar ───────────────────────────────────────────────────
            Container(
              color: _cardColor,
              child: Column(
                children: [
                  Container(height: 1, color: _border),
                  TabBar(
                    controller: _tabController,
                    labelColor: _teal,
                    unselectedLabelColor: _textMuted,
                    indicatorSize: TabBarIndicatorSize.label,
                    indicator: UnderlineTabIndicator(
                      borderSide: const BorderSide(color: _teal, width: 2.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                    dividerColor: Colors.transparent,
                    labelStyle: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    unselectedLabelStyle: const TextStyle(
                      fontWeight: FontWeight.w400,
                      fontSize: 13,
                    ),
                    tabAlignment: TabAlignment.fill,
                    tabs: const [
                      Tab(
                        iconMargin: EdgeInsets.only(bottom: 4),
                        icon: Icon(Icons.person_outline_rounded, size: 20),
                        text: 'Kullanıcılar',
                      ),
                      Tab(
                        iconMargin: EdgeInsets.only(bottom: 4),
                        icon: Icon(Icons.location_on_outlined, size: 20),
                        text: 'Konumlar',
                      ),
                      Tab(
                        iconMargin: EdgeInsets.only(bottom: 4),
                        icon: Icon(Icons.route_outlined, size: 20),
                        text: 'Rotalar',
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ── Tab İçerikleri ────────────────────────────────────────────
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _UsersTab(query: _query),
                  _LocationsTab(query: _query),
                  _RoutesTab(query: _query),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _hintForTab(int index) {
    switch (index) {
      case 0:
        return 'Kullanıcı ara...';
      case 1:
        return 'Konum ara...';
      case 2:
        return 'Rota ara...';
      default:
        return 'Ara...';
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// USERS TAB
// ─────────────────────────────────────────────────────────────────────────────
class _UsersTab extends StatefulWidget {
  final String query;
  const _UsersTab({required this.query});

  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  Future<List<Map<String, dynamic>>> _searchUsers(String query) async {
    if (query.isEmpty) return [];

    final response = await _supabase
        .from('get_user_profile')
        .select('user_id, nick_name, pfp_image_url')
        .ilike('nick_name', '%$query%')
        .limit(30);

    return List<Map<String, dynamic>>.from(response);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (widget.query.isEmpty) {
      return _EmptySearch(
        icon: Icons.person_search_outlined,
        message: 'Aramak istediğin kullanıcının\nkullancı adını yaz',
      );
    }

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _searchUsers(widget.query),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: _teal, strokeWidth: 2));
        }

        if (snapshot.hasError) {
          return _ErrorState(message: snapshot.error.toString());
        }

        final users = snapshot.data ?? [];

        if (users.isEmpty) {
          return _NoResults(query: widget.query, type: 'kullanıcı');
        }

        return ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: users.length,
          separatorBuilder: (_, __) =>
              Divider(height: 1, color: _border, indent: 72),
          itemBuilder: (context, i) {
            final user = users[i];
            return _UserTile(user: user);
          },
        );
      },
    );
  }
}

class _UserTile extends StatelessWidget {
  final Map<String, dynamic> user;
  const _UserTile({required this.user});

  @override
  Widget build(BuildContext context) {
    final nick = user['nick_name'] as String? ?? '';
    final avatarUrl = user['pfp_image_url'] as String?;

    return InkWell(
      onTap: () {
        FocusScope.of(context).unfocus();
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => VisitProfileScreen(nickName: nick),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            // Avatar
            CircleAvatar(
              radius: 22,
              backgroundColor: _border,
              backgroundImage:
                  avatarUrl != null ? NetworkImage(avatarUrl) : null,
              child: avatarUrl == null
                  ? Text(
                      nick.isNotEmpty ? nick[0].toUpperCase() : '?',
                      style: const TextStyle(
                          color: _teal,
                          fontWeight: FontWeight.bold,
                          fontSize: 16),
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            // Bilgiler
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '@$nick',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: _textDark,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                color: _textMuted, size: 20),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// LOCATIONS TAB
// ─────────────────────────────────────────────────────────────────────────────
class _LocationsTab extends StatefulWidget {
  final String query;
  const _LocationsTab({required this.query});

  @override
  State<_LocationsTab> createState() => _LocationsTabState();
}

class _LocationsTabState extends State<_LocationsTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  Future<List<Map<String, dynamic>>> _searchLocations(String query) async {
    if (query.isEmpty) return [];

    final response = await _supabase
        .from('coords')
        .select('id, name, latitude, longitude, "imageUrl", type_id, vicinity')
        .ilike('name', '%$query%')
        .limit(30);

    return List<Map<String, dynamic>>.from(response);
  }

  void _openSlider(BuildContext context, Map<String, dynamic> coord) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MapScreen(
          singleCoordData: {
            'id': coord['id'],
            'name': coord['name'] ?? '',
            'latitude': (coord['latitude'] as num).toDouble(),
            'longitude': (coord['longitude'] as num).toDouble(),
            'imageUrl': coord['imageUrl'] ?? '',
            'type_id': coord['type_id'],
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (widget.query.isEmpty) {
      return _EmptySearch(
        icon: Icons.location_searching_outlined,
        message: 'Aramak istediğin konumun\nadını yaz',
      );
    }

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _searchLocations(widget.query),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: _teal, strokeWidth: 2));
        }

        if (snapshot.hasError) {
          return _ErrorState(message: snapshot.error.toString());
        }

        final coords = snapshot.data ?? [];

        if (coords.isEmpty) {
          return _NoResults(query: widget.query, type: 'konum');
        }

        return ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: coords.length,
          separatorBuilder: (_, __) =>
              Divider(height: 1, color: _border, indent: 72),
          itemBuilder: (context, i) {
            final coord = coords[i];
            return _LocationTile(
              coord: coord,
              onTap: () => _openSlider(context, coord),
            );
          },
        );
      },
    );
  }
}

class _LocationTile extends StatelessWidget {
  final Map<String, dynamic> coord;
  final VoidCallback onTap;
  const _LocationTile({required this.coord, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final name = coord['name'] as String? ?? '';
    final vicinity = coord['vicinity'] as String? ?? '';
    final imageUrl = coord['imageUrl'] as String?;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            // Küçük önizleme resmi
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 44,
                height: 44,
                child: imageUrl != null && imageUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: imageUrl,
                        fit: BoxFit.cover,
                        placeholder: (_, __) =>
                            Container(color: const Color(0xFFEAF7F5)),
                        errorWidget: (_, __, ___) => _LocationFallback(),
                      )
                    : _LocationFallback(),
              ),
            ),
            const SizedBox(width: 12),
            // Bilgiler
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: _textDark,
                    ),
                  ),
                  if (vicinity.isNotEmpty)
                    Text(
                      vicinity,
                      style: const TextStyle(fontSize: 12, color: _textMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                color: _textMuted, size: 20),
          ],
        ),
      ),
    );
  }
}

class _LocationFallback extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFEAF7F5),
      child: const Icon(Icons.location_on_rounded, color: _teal, size: 22),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ROUTES TAB
// ─────────────────────────────────────────────────────────────────────────────
class _RoutesTab extends StatefulWidget {
  final String query;
  const _RoutesTab({required this.query});

  @override
  State<_RoutesTab> createState() => _RoutesTabState();
}

class _RoutesTabState extends State<_RoutesTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  Future<List<Map<String, dynamic>>> _searchRoutes(String query) async {
    if (query.isEmpty) return [];

    final response = await _supabase
        .from('routes')
        .select('id, route_name, user_id, created_at')
        .ilike('route_name', '%$query%')
        .limit(30);

    return List<Map<String, dynamic>>.from(response);
  }

  void _playRoute(BuildContext context, int routeId) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => MapScreen(routeId: routeId),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 320),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (widget.query.isEmpty) {
      return _EmptySearch(
        icon: Icons.route_outlined,
        message: 'Aramak istediğin rotanın\nadını yaz',
      );
    }

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _searchRoutes(widget.query),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: _teal, strokeWidth: 2));
        }

        if (snapshot.hasError) {
          return _ErrorState(message: snapshot.error.toString());
        }

        final routes = snapshot.data ?? [];

        if (routes.isEmpty) {
          return _NoResults(query: widget.query, type: 'rota');
        }

        return ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: routes.length,
          separatorBuilder: (_, __) =>
              Divider(height: 1, color: _border, indent: 72),
          itemBuilder: (context, i) {
            final route = routes[i];
            final id = (route['id'] as num).toInt();
            return _RouteTile(
              route: route,
              index: i,
              onTap: () => _playRoute(context, id),
            );
          },
        );
      },
    );
  }
}

class _RouteTile extends StatelessWidget {
  final Map<String, dynamic> route;
  final int index;
  final VoidCallback onTap;

  const _RouteTile({
    required this.route,
    required this.index,
    required this.onTap,
  });

  static const _accents = [
    Color(0xFF2BAE9A),
    Color(0xFF4A9CC8),
    Color(0xFF5BA85A),
    Color(0xFFD4845A),
    Color(0xFF9B7FD4),
    Color(0xFFD4A843),
  ];

  @override
  Widget build(BuildContext context) {
    final name = route['route_name'] as String? ?? 'Rota';
    final accent = _accents[index % _accents.length];

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            // Numara kutusu — routes_tab.dart ile aynı stil
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: accent.withOpacity(0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accent.withOpacity(0.25)),
              ),
              child: Center(
                child: Text(
                  (index + 1).toString().padLeft(2, '0'),
                  style: TextStyle(
                    color: accent,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Rota adı
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: _textDark,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(Icons.play_circle_outline_rounded,
                          size: 12, color: accent),
                      const SizedBox(width: 4),
                      Text(
                        'Rotayı Oynat',
                        style: TextStyle(
                          fontSize: 11,
                          color: accent,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: _textMuted, size: 20),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Yardımcı widget'lar
// ─────────────────────────────────────────────────────────────────────────────

class _EmptySearch extends StatelessWidget {
  final IconData icon;
  final String message;
  const _EmptySearch({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 52, color: _border),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style:
                const TextStyle(color: _textMuted, fontSize: 14, height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  final String query;
  final String type;
  const _NoResults({required this.query, required this.type});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.search_off_rounded, size: 52, color: _border),
          const SizedBox(height: 12),
          Text(
            '"$query" için $type bulunamadı',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _textMuted, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  const _ErrorState({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Bir hata oluştu:\n$message',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.red, fontSize: 13),
        ),
      ),
    );
  }
}
