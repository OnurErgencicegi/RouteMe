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
import 'auth/login.dart'; // globalSessionCleanup fonksiyonuna erişim sağlar
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

// --- MEVCUT IMPORTLAR ---
import 'package:routeappyeni/auth/user_session.dart';
import 'package:routeappyeni/flask_request/api_provider.dart';

// ✅ YENİ IMPORT: DotEnv (Keyleri okumak için)
import 'package:flutter_dotenv/flutter_dotenv.dart';

// ✅ YENİ IMPORT: Secure Storage (Oluşturduğun dosyanın yolu)
import 'auth/secure_storage.dart';
// -----------------------------------------------------------

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ✅ 1. ADIM: .env dosyasını yükle
  // (Dosyanın projenin ana dizininde, pubspec.yaml ile yan yana olduğundan emin ol)
  await dotenv.load(fileName: ".env");

  try {
    // Supabase initialize
    // ARTIK TOKENLARI GÜVENLİ KUTUDA SAKLIYORUZ VE KEYLERİ .ENV'DEN ÇEKİYORUZ
    await Supabase.initialize(
      // 👇 Keyleri buradan çekiyoruz 👇
      url: dotenv.env['SUPABASE_URL'] ?? '',
      anonKey: dotenv.env['SUPABASE_ANON_KEY'] ?? '',

      // 👇 Secure Storage Ayarı 👇
      authOptions: FlutterAuthClientOptions(
        localStorage: SecureLocalStorage(),
      ),
    );
  } catch (e) {
    // !!! REFRESH TOKEN HATA YAKALAMA VE TEMİZLEME !!!
    debugPrint("Supabase başlatma sırasında hata yakalandı: $e");

    if (e.toString().contains('Refresh token is not valid')) {
      debugPrint(
          "GEÇERSİZ REFRESH TOKEN YAKALANDI. Zorunlu Temizlik Yapılıyor.");

      await globalSessionCleanup(); // LoginScreen'den gelen temizlik
    }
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

  // --- TOKEN DİNLEYİCİSİ ---
  void _setupAuthListener() {
    Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
      final session = data.session;

      // Otomatik çıkış durumunda local temizlik
      if (data.event == AuthChangeEvent.signedOut) {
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
        // Oturum yok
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
    // SDK henüz karar vermediyse loading göster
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
