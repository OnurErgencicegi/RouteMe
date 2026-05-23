// 📁 lib/main.dart
import 'package:routeappyeni/widgets/account_gate.dart';
import 'package:flutter/material.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/mainpage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:routeappyeni/social/social_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'create_route/create_route.dart';
import 'map+directions/map/map.dart';
import 'profile/profile/profile.dart';
import 'auth/login.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:routeappyeni/auth/user_session.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'auth/secure_storage.dart';
import 'social/custom_header.dart';
import 'map+directions/directions_service/city_detection_service.dart';

// ── Global navigator key — auth listener'ın stack'i temizlemesi için ──────────
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await _loadEnv();
  await Hive.initFlutter();
  await _initSupabase();

  final cached = await CityDetectionService.getCachedOnly();
  if (cached != null) {
    globalCityId = cached;
    debugPrint('⚡ main: Hive cache → cityId=$cached');
    // Cache varsa arka planda güncelle
    CityDetectionService.detect().then((id) {
      if (id != null) debugPrint('✅ main (bg): GPS güncellendi → cityId=$id');
    });
  } else {
    // Cache yoksa uygulama açılmadan bekle
    final id = await CityDetectionService.detect();
    if (id != null) {
      debugPrint('✅ main: GPS tespit → cityId=$id');
    } else {
      debugPrint('📍 main: cityId tespit edilemedi, varsayılan kullanılacak');
    }
  }

  // ✅ TCP + TLS bağlantısını arka planda ısıt — await YOK, uygulamayı bloke etmez
  ApiProvider().ping().catchError((_) {});

  runApp(const ProviderScope(child: MyApp()));
}

Future<void> _loadEnv() async {
  await dotenv.load(fileName: ".env");
}

Future<void> _initSupabase() async {
  final secureStorage = SecureLocalStorage();

  final keepLoggedIn = await secureStorage.getKeepLoggedIn();
  if (!keepLoggedIn) {
    await secureStorage.removePersistedSession();
    debugPrint(
        '🔒 _initSupabase: keep_logged_in=false — eski session temizlendi');
  }

  try {
    await Supabase.initialize(
      url: dotenv.env['SUPABASE_URL'] ?? '',
      anonKey: dotenv.env['SUPABASE_ANON_KEY'] ?? '',
      authOptions: FlutterAuthClientOptions(
        localStorage: secureStorage,
      ),
    );
  } catch (e) {
    debugPrint('Supabase başlatma hatası: $e');
    if (e.toString().contains('Refresh token is not valid')) {
      debugPrint('GEÇERSİZ REFRESH TOKEN — Zorunlu temizlik yapılıyor.');
    }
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
    _startLoadingTimeout();
  }

  void _startLoadingTimeout() {
    Future.delayed(const Duration(seconds: 10), () {
      if (_isLoading && mounted) {
        setState(() {
          _isLoading = false;
          _isLoggedIn = false;
        });
      }
    });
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

        // Login / Verify stack'ini tamamen temizle, HomeScreen'e git
        navigatorKey.currentState?.pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => const AccountGate(child: HomeScreen()),
          ),
          (route) => false,
        );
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
    return MaterialApp(
        navigatorKey: navigatorKey, // ← stack temizleme için
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          primarySwatch: Colors.blue,
          useMaterial3: true,
        ),
        home: _isLoggedIn
            ? const AccountGate(child: HomeScreen())
            : const LoginScreen());
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;

  final GlobalKey<ProfileScreenState> _profileKey =
      GlobalKey<ProfileScreenState>();

  late final List<Widget> _screens = [
    const MainPage(),
    const SocialPage(),
    const CreateRouteScreen(),
    const MapScreen(),
    ProfileScreen(key: _profileKey),
  ];

  static const List<int> _pagesWithHeader = [1];

  void _onItemTapped(int index) {
    if (index == 4) {
      _profileKey.currentState?.refreshIfNeeded();
    }
    setState(() => _selectedIndex = index);
  }

  String _getHeaderTitle() {
    switch (_selectedIndex) {
      case 1:
        return 'Sosyal';
      default:
        return 'RouteApp';
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool shouldShowHeader = _pagesWithHeader.contains(_selectedIndex);

    return Scaffold(
      body: Column(
        children: [
          if (shouldShowHeader)
            CustomHeader(
              title: _getHeaderTitle(),
            ),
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
            icon: Icon(Icons.explore_outlined),
            activeIcon: Icon(Icons.explore),
            label: 'Keşfet',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.people_outline),
            activeIcon: Icon(Icons.people),
            label: 'Sosyal',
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
