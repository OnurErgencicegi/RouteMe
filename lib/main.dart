import 'package:flutter/material.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';
import 'social/home.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'create_route/create_route.dart';
import 'social/explore.dart';
import 'map+directions/map/map.dart';
import 'profile/profile.dart';
import 'auth/login.dart'; // globalSessionCleanup fonksiyonuna erişim sağlar
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

// --- YENİ EKLENEN IMPORTLAR ---
import 'package:routeappyeni/auth/user_session.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';
// -----------------------------------------------------------

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    // Supabase initialize (KRİTİK BÖLÜM: Refresh Token hatası burada yakalanır)
    await Supabase.initialize(
      url: 'https://xuqybohvvankrdsdppat.supabase.co',
      anonKey:
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Inh1cXlib2h2dmFua3Jkc2RwcGF0Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3Mzk2OTQ3ODEsImV4cCI6MjA1NTI3MDc4MX0.nUCy9hXR-MocBduAHAXj_RodpdwJos_sV6uJM1SHOiU',
    );
  } catch (e) {
    // !!! REFRESH TOKEN HATA YAKALAMA VE TEMİZLEME (Main Bloğu) !!!
    debugPrint("Supabase başlatma sırasında hata yakalandı: $e");

    if (e.toString().contains('Refresh token is not valid')) {
      debugPrint(
          "GEÇERSİZ REFRESH TOKEN YAKALANDI. Zorunlu Temizlik Yapılıyor.");

      await globalSessionCleanup(); // LoginScreen'den gelen temizlik
    }
    // Hata her ne olursa olsun, uygulama çalışmaya devam etmeli
  }

  globalCityId = await _getCityIdFromCurrentLocation();

  runApp(const ProviderScope(child: MyApp()));
}

Future<int> _getCityIdFromCurrentLocation() async {
  try {
    final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high);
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
    } else {
      debugPrint("⚠️ Placemarks empty, default city_id = 1.");
      return 1;
    }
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
  // Başlangıçta false, loading true.
  bool _isLoggedIn = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _setupAuthListener();
  }

  // --- KRİTİK GÜNCELLEME: TOKEN DİNLEYİCİSİ (Hata Kaynağını Kesme) ---
  void _setupAuthListener() {
    Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
      final session = data.session;

      // Hatanın tam olarak SnackBar'da göründüğü durum için ek kontrol
      if (data.event == AuthChangeEvent.signedOut) {
        // Eğer Supabase içeriden bir hata nedeniyle otomatik çıkış yaparsa (ki SnackBar'ı tetikler),
        // local veriyi de temizleyelim.
        UserSession().clearSession();
      }

      if (session != null) {
        // Oturum var!
        if (UserSession().nickName == null) {
          await _initializeUserSession();
        }

        if (mounted) {
          setState(() {
            _isLoggedIn = true;
            _isLoading = false;
          });
        }
      } else {
        // Oturum yok veya Token süresi doldu!
        if (mounted) {
          setState(() {
            _isLoggedIn = false;
            _isLoading = false;
          });
        }
      }
    });
  }

  // Kullanıcı bilgilerini çekip Global Session'a yazan yardımcı fonksiyon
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
        debugPrint(
            "✅ UserSession başarıyla yüklendi: ${UserSession().nickName}");
      }
    } catch (e) {
      debugPrint("⚠️ UserSession yüklenirken hata: $e");
    }
  }
  // -----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    // SDK henüz karar vermediyse veya veri çekiyorsa Loading göster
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

  static const List<Widget> _screens = [
    Home(),
    Explore(),
    CreateRouteScreen(),
    MapScreen(),
    ProfileScreen(),
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: false,
      body: _screens[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        selectedItemColor: Colors.blue,
        unselectedItemColor: Colors.grey,
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(
            icon: Icon(Icons.home),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.explore),
            label: 'Explore',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.add_location),
            label: 'Create Route',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.map),
            label: 'Map',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
