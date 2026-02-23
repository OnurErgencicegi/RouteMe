import 'package:flutter/material.dart';
import '/flask_request/api_provider.dart';
import 'package:routeappyeni/social/funciton/activity_card_optimized.dart';
import 'activity_model.dart';

class VisitProfileScreen extends StatefulWidget {
  final String nickName;

  const VisitProfileScreen({Key? key, required this.nickName})
      : super(key: key);

  @override
  State<VisitProfileScreen> createState() => _VisitProfileScreenState();
}

class _VisitProfileScreenState extends State<VisitProfileScreen>
    with SingleTickerProviderStateMixin {
  final ApiProvider _apiProvider = ApiProvider();

  bool _isLoading = true;
  bool _isPrivate = false;
  String _userName = 'Loading...';
  String? _profileImageUrl;
  String? _wallpaperImageUrl;
  String? _targetUserId;

  List<Map<String, dynamic>> _routes = [];
  List<ActivityModel> _activities = [];
  List<String> _visitedCountryIds = [];

  late TabController _tabController;

  // Takip durumu
  String _followStatus = 'not_following';
  bool _isProcessing = false;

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
      final data = await _apiProvider.visitUserProfile(widget.nickName);

      if (data != null) {
        setState(() {
          _userName = data['user_name'] ?? 'No Name';
          _profileImageUrl = data['profile_image_url'];
          _wallpaperImageUrl = data['wallpaper_image_url'];
          _isPrivate = data['is_private'] ?? false;
          _followStatus = data['follow_status'] ?? 'not_following';
          _targetUserId = data['target_user_id'];

          if (!_isPrivate) {
            if (data['routes'] is List) {
              _routes = List<Map<String, dynamic>>.from(data['routes']);
            }

            if (data['recent_activities'] is List) {
              final rawList = data['recent_activities'] as List;
              _activities =
                  rawList.map((json) => ActivityModel.fromJson(json)).toList();
            }

            if (data['visited_country_ids'] is List) {
              _visitedCountryIds = List<String>.from(
                  data['visited_country_ids'].map((e) => e.toString()));
            }
          } else {
            _routes = [];
            _activities = [];
            _visitedCountryIds = [];
          }
        });
      }
    } catch (e) {
      debugPrint("Visit Profile Error: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // ============================================================
  // TAKİP İŞLEMLERİ
  // ============================================================

  Future<void> _handleFollowAction() async {
    if (_isProcessing || _targetUserId == null) return;

    setState(() {
      _isProcessing = true;
    });

    try {
      Map<String, dynamic>? result;
      String originalStatus = _followStatus; // ✅ Eski durumu sakla

      switch (_followStatus) {
        case 'not_following':
        case 'follow_back':
          // Takip et
          result = await _apiProvider.sendFollowRequest(_targetUserId!);
          if (result != null) {
            setState(() {
              _followStatus = result?['status'] ?? 'pending';
            });
            _showSnackBar('Takip isteği gönderildi');
          }
          break;

        case 'following':
        case 'mutual':
        case 'pending':
          // Takipten çık veya isteği iptal et
          result = await _apiProvider.unfollow(_targetUserId!);
          if (result != null) {
            setState(() {
              _followStatus = 'not_following';
            });

            // ✅ Backend'den gelen bilgiye göre mesaj göster
            final wasPending =
                result['was_pending'] ?? (originalStatus == 'pending');
            _showSnackBar(
                wasPending ? 'Takip isteği iptal edildi' : 'Takipten çıkıldı');
          }
          break;

        default:
          break;
      }
    } catch (e) {
      _showSnackBar('Bir hata oluştu');
      debugPrint("Follow action error: $e");
    } finally {
      setState(() {
        _isProcessing = false;
      });
    }
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _navigateToAnotherProfile(String nickName) {
    // Aynı kullanıcıya tıklanırsa tekrar push yapma
    if (nickName == widget.nickName) {
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VisitProfileScreen(nickName: nickName),
      ),
    );
  }

  // ============================================================
  // UI HELPERS
  // ============================================================

  Widget _buildFollowButton() {
    if (_followStatus == 'self') {
      // Kendi profilimiz
      return const SizedBox.shrink();
    }

    String buttonText;
    Color buttonColor;
    IconData buttonIcon;

    switch (_followStatus) {
      case 'not_following':
        buttonText = 'Takip Et';
        buttonColor = Colors.deepPurple;
        buttonIcon = Icons.person_add;
        break;

      case 'follow_back':
        buttonText = 'Sende Takip Et';
        buttonColor = Colors.deepPurple;
        buttonIcon = Icons.person_add;
        break;

      case 'pending':
        buttonText = 'İstek Gönderildi';
        buttonColor = Colors.grey;
        buttonIcon = Icons.schedule;
        break;

      case 'following':
        buttonText = 'Takip Ediliyor';
        buttonColor = Colors.grey.shade400;
        buttonIcon = Icons.check;
        break;

      case 'mutual':
        buttonText = 'Arkadaş';
        buttonColor = Colors.deepPurple.shade300;
        buttonIcon = Icons.people;
        break;

      default:
        buttonText = 'Takip Et';
        buttonColor = Colors.deepPurple;
        buttonIcon = Icons.person_add;
    }

    return ElevatedButton.icon(
      onPressed: _isProcessing ? null : _handleFollowAction,
      icon: _isProcessing
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Icon(buttonIcon, size: 18),
      label: Text(buttonText),
      style: ElevatedButton.styleFrom(
        backgroundColor: buttonColor,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
    );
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
            onPressed: () => Navigator.pop(context),
          ),
          backgroundColor: Colors.transparent,
          elevation: 0,
          flexibleSpace: Stack(
            clipBehavior: Clip.none,
            children: [
              // WALLPAPER
              Container(
                height: wallpaperHeight + 50,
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
              // PROFİL FOTOĞRAFI
              Positioned(
                left: 16,
                bottom: -20,
                child: CircleAvatar(
                  radius: 54,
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
              // KULLANICI ADI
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
              // TAKİP BUTONU
              Positioned(
                right: 16,
                bottom: 5,
                child: _buildFollowButton(),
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
              _followStatus == 'pending'
                  ? "You've requested to follow this account."
                  : "Follow this user to see their photos and videos.",
              style: TextStyle(color: Colors.grey[500]),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            _buildFollowButton(),
          ],
        ),
      );
    }

    return Column(
      children: [
        const SizedBox(height: 25),
        _buildFlagsRow(),

        // TAB BAR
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

        // TAB İÇERİKLERİ
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildRoutesList(),
              _buildActivitiesList(),
            ],
          ),
        ),
      ],
    );
  }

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
              _showSnackBar("${route['route_name']} opening...");
            },
          ),
        );
      },
    );
  }

  Widget _buildActivitiesList() {
    if (_activities.isEmpty) {
      return const Center(child: Text("No activities yet."));
    }

    return ListView.builder(
      padding: const EdgeInsets.only(top: 8),
      itemCount: _activities.length,
      itemBuilder: (context, index) {
        return ActivityCardOptimized(
          activity: _activities[index],
          // Post sahibine tıklanınca - boş fonksiyon (kendi profilinde zaten)
          onUserTap: () {},
          // Yorumlardaki kullanıcılara tıklanınca
          onCommentUserTap: (String nickName) {
            _navigateToAnotherProfile(nickName);
          },
        );
      },
    );
  }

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
