import 'package:flutter/material.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';
import 'social/home.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'create_route/create_route.dart';
import 'social/explore.dart';
import 'map+directions/map/map.dart';
import 'profile/profile/profile.dart';
import 'auth/login.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

// --- MEVCUT IMPORTLAR ---
import 'package:routeappyeni/auth/user_session.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';

// ✅ DotEnv
import 'package:flutter_dotenv/flutter_dotenv.dart';

// ✅ Secure Storage
import 'auth/secure_storage.dart';

// ✅ Custom Header
import 'social/custom_header.dart';
// -----------------------------------------------------------

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 🔁 REFACTOR: .env yükleme ayrı fonksiyona alındı
  await _loadEnv();

  // 🔁 REFACTOR: Supabase init ayrı fonksiyona alındı
  await _initSupabase();

  // 🔁 REFACTOR: city init net isimli fonksiyona alındı
  globalCityId = await _getCityIdFromCurrentLocation();

  runApp(const ProviderScope(child: MyApp()));
}

/// 🔁 REFACTOR: .env yükleme fonksiyonu
Future<void> _loadEnv() async {
  await dotenv.load(fileName: ".env");
}

/// 🔁 REFACTOR: Supabase başlatma fonksiyonu
Future<void> _initSupabase() async {
  try {
    await Supabase.initialize(
      url: dotenv.env['SUPABASE_URL'] ?? '',
      anonKey: dotenv.env['SUPABASE_ANON_KEY'] ?? '',
      authOptions: FlutterAuthClientOptions(
        localStorage: SecureLocalStorage(),
      ),
    );
  } catch (e) {
    debugPrint("Supabase başlatma sırasında hata yakalandı: $e");

    if (e.toString().contains('Refresh token is not valid')) {
      debugPrint(
          "GEÇERSİZ REFRESH TOKEN YAKALANDI. Zorunlu Temizlik Yapılıyor.");
      await globalSessionCleanup();
    }
  }
}

Future<int> _getCityIdFromCurrentLocation() async {
  try {
    final position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );

    final placemarks = await placemarkFromCoordinates(
      position.latitude,
      position.longitude,
    );

    if (placemarks.isNotEmpty) {
      final cityName = placemarks.first.locality?.toLowerCase() ?? '';

      final matchedEntry = cityNameToId.entries.firstWhere(
        (entry) => cityName.contains(entry.key),
        orElse: () => const MapEntry('istanbul', 1),
      );

      debugPrint("City found: $cityName -> id: ${matchedEntry.value}");
      return matchedEntry.value;
    }

    debugPrint("⚠️ Placemarks empty, default city_id = 1.");
    return 1;
  } catch (e) {
    debugPrint("❌ city couldn't be selected: $e");
    return 1;
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  bool _isLoggedIn = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _setupAuthListener();
  }

  void _setupAuthListener() {
    Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
      final session = data.session;

      if (data.event == AuthChangeEvent.signedOut) {
        UserSession().clearSession();
      }

      if (session != null) {
        if (UserSession().nickName == null) {
          await _initializeUserSession();
        }

        if (!mounted) return;
        setState(() {
          _isLoggedIn = true;
          _isLoading = false;
        });
      } else {
        if (!mounted) return;
        setState(() {
          _isLoggedIn = false;
          _isLoading = false;
        });
      }
    });
  }

  Future<void> _initializeUserSession() async {
    try {
      final apiProvider = ApiProvider();
      final profileData = await apiProvider.getUserProfile();

      if (profileData != null) {
        UserSession().saveSession(
          id: Supabase.instance.client.auth.currentUser?.id,
          nick: profileData['user_name']?.toString(),
          pfp: profileData['profile_image_url']?.toString(),
        );

        debugPrint("✅ UserSession yüklendi: ${UserSession().nickName}");
      }
    } catch (e) {
      debugPrint("⚠️ UserSession yüklenirken hata: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
      ),
      home: _isLoggedIn ? const HomeScreen() : const LoginScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;

  // Sayfalar listesi
  static const List<Widget> _screens = [
    Home(),
    Explore(),
    CreateRouteScreen(),
    MapScreen(),
    ProfileScreen(),
  ];

  // Header gösterilecek sayfaların index'leri
  static const List<int> _pagesWithHeader = [0, 1]; // Home ve Explore

  void _onItemTapped(int index) {
    setState(() => _selectedIndex = index);
  }

  // Header title'ları
  String _getHeaderTitle() {
    switch (_selectedIndex) {
      case 0:
        return 'Ana Sayfa';
      case 1:
        return 'Keşfet';
      default:
        return 'RouteApp';
    }
  }

  // Arama fonksiyonu
  void _handleSearch(String query) {
    debugPrint('Arama: $query');
    // TODO: Arama mantığını implement edin
  }

  // Bildirim fonksiyonu
  void _handleNotifications() {
    // CustomHeader içinde zaten modal gösteriliyor
    // Ek bir şey yapmaya gerek yok
  }

  @override
  Widget build(BuildContext context) {
    // Header'ı gösterilmeli mi?
    final bool shouldShowHeader = _pagesWithHeader.contains(_selectedIndex);

    return Scaffold(
      body: Column(
        children: [
          // ✅ Conditional Header - Sadece Home ve Explore'da göster
          if (shouldShowHeader)
            CustomHeader(
              title: _getHeaderTitle(),
              onSearch: _handleSearch,
              onNotificationTap: _handleNotifications,
            ),

          // ✅ Sayfa içeriği
          Expanded(
            child: _screens[_selectedIndex],
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomNavBar(),
    );
  }

  Widget _buildBottomNavBar() {
    return Container(
      decoration: BoxDecoration(
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: Colors.blue.shade700,
        unselectedItemColor: Colors.grey.shade600,
        selectedFontSize: 12,
        unselectedFontSize: 11,
        elevation: 0,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Ana Sayfa',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.explore_outlined),
            activeIcon: Icon(Icons.explore),
            label: 'Keşfet',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.add_location_outlined),
            activeIcon: Icon(Icons.add_location),
            label: 'Rota Ekle',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.map_outlined),
            activeIcon: Icon(Icons.map),
            label: 'Harita',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            activeIcon: Icon(Icons.person),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}
