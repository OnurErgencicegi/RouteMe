import 'package:flutter/material.dart';
import '/flask_request/api_provider.dart';

// --- TASARIM İÇİN GEREKLİ IMPORTLAR ---
import 'package:routeappyeni/social/funciton/activity_card_module.dart';
import 'package:routeappyeni/social/funciton/comment_model.dart';
// --------------------------------------

class VisitProfileScreen extends StatefulWidget {
  final String userId; // Ziyaret edilecek kişinin ID'si

  const VisitProfileScreen({Key? key, required this.userId}) : super(key: key);

  @override
  State<VisitProfileScreen> createState() => _VisitProfileScreenState();
}

class _VisitProfileScreenState extends State<VisitProfileScreen>
    with SingleTickerProviderStateMixin {
  final ApiProvider _apiProvider = ApiProvider();

  bool _isLoading = true;
  bool _isPrivate = false; // Hesap gizli mi?
  String _userName = 'Loading...';
  String? _profileImageUrl;
  String? _wallpaperImageUrl;

  List<Map<String, dynamic>> _routes = [];
  List<Map<String, dynamic>> _activities = [];
  List<String> _visitedCountryIds = [];

  late TabController _tabController;
  bool _likeLock = false; // Like işlemi için kilit

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _fetchVisitData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchVisitData() async {
    try {
      final data = await _apiProvider.visitUserProfile(widget.userId);

      if (data != null) {
        setState(() {
          _userName = data['user_name'] ?? 'No Name';
          _profileImageUrl = data['profile_image_url'];
          _wallpaperImageUrl = data['wallpaper_image_url'];

          // Python'dan gelen "is_private" bilgisini alıyoruz
          _isPrivate = data['is_private'] ?? false;

          // Eğer hesap gizli DEĞİLSE (veya ben sahibiysem) verileri doldur
          if (!_isPrivate) {
            // Rotaları doldur
            if (data['routes'] is List) {
              _routes = List<Map<String, dynamic>>.from(data['routes']);
            }

            // Aktiviteleri doldur ve Yorumları Parse Et
            if (data['recent_activities'] is List) {
              _activities =
                  List<Map<String, dynamic>>.from(data['recent_activities']);

              // ActivityCard için Comment objelerine çeviriyoruz
              _activities = _activities.map((activity) {
                activity['comments'] = (activity['comments'] ?? [])
                    .map((c) => Comment.fromJson(c))
                    .toList();
                return activity;
              }).toList();
            }

            // Ülkeleri doldur
            if (data['visited_country_ids'] is List) {
              _visitedCountryIds = List<String>.from(
                  data['visited_country_ids'].map((e) => e.toString()));
            }
          } else {
            // Hesap gizliyse listeleri boş bırakıyoruz
            _routes = [];
            _activities = [];
            _visitedCountryIds = [];
          }
        });
      }
    } catch (e) {
      debugPrint("Visit Profile Error: $e");
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  // --- LIKE FONKSİYONU ---
  void _toggleLike(int index) async {
    if (_likeLock) return;
    _likeLock = true;

    final activity = _activities[index];
    final activityId = activity['id'];
    // ID int mi string mi kontrolü (bazen json'dan farklı gelebilir)
    final int validId =
        activityId is int ? activityId : int.parse(activityId.toString());

    final liked = activity['liked_by_user'] ?? false;

    setState(() {
      _activities[index]['liked_by_user'] = !liked;
      _activities[index]['likes'] = (activity['likes'] ?? 0) + (liked ? -1 : 1);
    });

    try {
      await ApiProvider().toggleLike(validId);
    } catch (e) {
      // Hata olursa geri al
      setState(() {
        _activities[index]['liked_by_user'] = liked;
        _activities[index]['likes'] = activity['likes'];
      });
    } finally {
      _likeLock = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final wallpaperHeight = MediaQuery.of(context).size.height / 5;

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(wallpaperHeight + 50),
        child: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.pop(context), // Geri dönme butonu
          ),
          backgroundColor: Colors.transparent,
          elevation: 0,
          flexibleSpace: Stack(
            clipBehavior: Clip.none,
            children: [
              // --- WALLPAPER ---
              Container(
                height: wallpaperHeight + 50, // AppBar payı
                width: screenWidth,
                decoration: _wallpaperImageUrl != null &&
                        _wallpaperImageUrl!.isNotEmpty
                    ? BoxDecoration(
                        image: DecorationImage(
                          image: NetworkImage(_wallpaperImageUrl!),
                          fit: BoxFit.cover,
                          colorFilter: ColorFilter.mode(
                              Colors.black.withOpacity(0.4), BlendMode.darken),
                        ),
                      )
                    : BoxDecoration(color: Colors.grey[300]),
              ),
              // --- PROFIL FOTOĞRAFI ---
              Positioned(
                left: 16,
                bottom: -20, // Biraz daha yukarı aldım taşmaması için
                child: CircleAvatar(
                  radius: 54, // Çerçeve
                  backgroundColor: Colors.white,
                  child: CircleAvatar(
                    radius: 50,
                    backgroundImage: (_profileImageUrl != null &&
                            _profileImageUrl!.isNotEmpty)
                        ? NetworkImage(_profileImageUrl!)
                        : null,
                    backgroundColor: Colors.grey[200],
                    child: (_profileImageUrl == null ||
                            _profileImageUrl!.isEmpty)
                        ? const Icon(Icons.person, size: 50, color: Colors.grey)
                        : null,
                  ),
                ),
              ),
              // --- KULLANICI ADI ---
              Positioned(
                left: 130,
                bottom: 20,
                child: Text(
                  _userName,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    shadows: [Shadow(blurRadius: 5, color: Colors.black54)],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _buildBodyContent(),
    );
  }

  Widget _buildBodyContent() {
    // 1. DURUM: HESAP GİZLİ (Private)
    if (_isPrivate) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_outline, size: 80, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              "This Account is Private",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Follow this user to see their photos and videos.",
              style: TextStyle(color: Colors.grey[500]),
            )
          ],
        ),
      );
    }

    // 2. DURUM: HESAP AÇIK (Public)
    return Column(
      children: [
        const SizedBox(height: 25), // Header ile içerik arası boşluk
        _buildFlagsRow(), // Bayraklar

        // --- TAB BAR ---
        TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Routes'),
            Tab(text: 'Activities'),
          ],
          indicatorColor: Theme.of(context).primaryColor,
          labelColor: Theme.of(context).primaryColor,
          unselectedLabelColor: Colors.grey,
        ),

        // --- TAB İÇERİKLERİ ---
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              // Rotalar Sekmesi
              _buildRoutesList(),

              // Aktiviteler Sekmesi
              _buildActivitiesList(),
            ],
          ),
        ),
      ],
    );
  }

  // --- ROTALAR LİSTESİ (Tasarım ProfileScreen ile aynı) ---
  Widget _buildRoutesList() {
    if (_routes.isEmpty) {
      return const Center(child: Text("No routes shared yet."));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: _routes.length,
      itemBuilder: (context, index) {
        final route = _routes[index];
        return Card(
          elevation: 3,
          margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.deepPurple.shade50,
              child: const Icon(Icons.map, color: Colors.deepPurple),
            ),
            title: Text(
              route['route_name'] ?? 'Unnamed Route',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text("Route ID: ${route['route_id'] ?? route['id']}"),
            trailing: const Icon(Icons.arrow_forward_ios,
                size: 16, color: Colors.grey),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text("${route['route_name']} opening...")),
              );
              // Rota oynatma sayfasına yönlendirme kodunu buraya ekleyebilirsin
            },
          ),
        );
      },
    );
  }

  // --- AKTİVİTELER LİSTESİ (ActivityCard Kullanarak) ---
  Widget _buildActivitiesList() {
    if (_activities.isEmpty) {
      return const Center(child: Text("No activities yet."));
    }

    return ListView.builder(
      padding: const EdgeInsets.only(top: 8),
      itemCount: _activities.length,
      itemBuilder: (context, index) {
        return ActivityCard(
          activity: _activities[index],
          onLikePressed: () => _toggleLike(index),
          // Profil sahibi zaten bu kişi, resme tıklayınca bir şey yapmasına gerek yok
          onUserTap: () {},
          onRefreshRequest: () {
            // Yorum yapıldığında sayfayı yenilemek için
            _fetchVisitData();
          },
        );
      },
    );
  }

  // --- BAYRAKLAR (ProfileScreen ile aynı mantık) ---
  Widget _buildFlagsRow() {
    if (_visitedCountryIds.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: const Text(
            'Visited Countries',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.deepPurple,
            ),
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _visitedCountryIds.map((id) {
              return Container(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Image.asset(
                    'assets/country_flags/$id.png',
                    height: 40,
                    width: 60,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return const Icon(Icons.flag,
                          size: 40, color: Colors.grey);
                    },
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const Divider(),
      ],
    );
  }
}
