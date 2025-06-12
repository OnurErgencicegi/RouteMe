import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';
import 'home.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'create_route/create_route.dart';
import 'explore.dart';
import 'map+directions/map/map.dart';
import 'profile/profile.dart';
import 'login.dart';
import 'flask_request/api_provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final apiProvider = ApiProvider();

  await apiProvider.saveSupabaseCredentials();
  await apiProvider.setApiKey();

  final supabaseUrl = await apiProvider.getSupabaseUrl();
  final supabaseAnonKey = await apiProvider.getSupabaseAnonKey();

  if (supabaseUrl == null || supabaseAnonKey == null) {
    throw Exception('Supabase credentials are missing from secure storage.');
  }

  await Supabase.initialize(
    url: supabaseUrl,
    anonKey: supabaseAnonKey,
  );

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
      debugPrint(
          "City found: $cityName -> id: \ ${matchedEntry.value}");
      return matchedEntry.value;
    } else {
      debugPrint("⚠️ Placemarks empty, default city_id =1.");
      return 1;
    }
  } catch (e) {
    debugPrint("❌ city couldnt seleceted: $e");
    return 1;
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  bool? _isLoggedIn;

  @override
  void initState() {
    super.initState();
    _checkLoginStatus();
  }

  Future<void> _checkLoginStatus() async {
    String? isLoggedIn = await _secureStorage.read(key: 'isLoggedIn');
    setState(() {
      _isLoggedIn = isLoggedIn == 'true';
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoggedIn == null) {
      return const MaterialApp(
        home: Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: _isLoggedIn! ? const HomeScreen() : const LoginScreen(),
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
