import 'package:flutter/material.dart';
import 'package:routeappyeni/flask_request/supabase_auth_service.dart';
import 'package:routeappyeni/main.dart'; // HomeScreen varsa orada
import 'package:supabase_flutter/supabase_flutter.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _authService = SupabaseAuthService();

  late TabController _tabController;

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  final _registerEmailController = TextEditingController();
  final _registerPasswordController = TextEditingController();

  bool _keepLoggedIn = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    // Supabase Auth durum değişikliklerini dinle
    Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      final session = data.session;
      if (session != null) {
        // Oturum açıldıysa ana ekrana git
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const HomeScreen()),
          );
        }
      }
    });
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _login() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty) {
      _showSnackBar("Email and password required");
      return;
    }

    try {
      final response = await _authService.signInWithEmail(email, password);
      if (response.session != null) {
        // Başarılı girişte yönlendirme zaten listener ile yapılacak
      } else {
        _showSnackBar("Login failed");
      }
    } catch (e) {
      _showSnackBar("Error: ${e.toString()}");
    }
  }

  Future<void> _register() async {
    final email = _registerEmailController.text.trim();
    final password = _registerPasswordController.text;
    if (email.isEmpty || password.isEmpty) {
      _showSnackBar("Email and password required");
      return;
    }

    try {
      final response = await _authService.signUpWithEmail(email, password);
      if (response.user != null) {
        _showSnackBar("Registered successfully. Please verify your email.");
      } else {
        _showSnackBar("Registration failed");
      }
    } catch (e) {
      _showSnackBar("Error: ${e.toString()}");
    }
  }

  Future<void> _signInWithGoogle() async {
    try {
      await _authService
          .signInWithGoogle(); // Yönlendirme listener’da halledilir
    } catch (e) {
      _showSnackBar("Error: ${e.toString()}");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Login / Register")),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            TabBar(
              controller: _tabController,
              tabs: const [Tab(text: "Login"), Tab(text: "Sign Up")],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildLoginTab(),
                  _buildRegisterTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoginTab() {
    return SingleChildScrollView(
      child: Column(
        children: [
          TextField(
              controller: _emailController,
              decoration: const InputDecoration(labelText: "Email")),
          TextField(
              controller: _passwordController,
              decoration: const InputDecoration(labelText: "Password"),
              obscureText: true),
          Row(
            children: [
              Checkbox(
                value: _keepLoggedIn,
                onChanged: (value) {
                  setState(() {
                    _keepLoggedIn = value ?? false;
                  });
                },
              ),
              const Text("Stay logged in"),
            ],
          ),
          ElevatedButton(onPressed: _login, child: const Text("Login")),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            icon: Image.asset("assets/google_logo.png", height: 24),
            label: const Text("Sign in with Google"),
            onPressed: _signInWithGoogle,
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white, foregroundColor: Colors.black),
          )
        ],
      ),
    );
  }

  Widget _buildRegisterTab() {
    return SingleChildScrollView(
      child: Column(
        children: [
          TextField(
              controller: _registerEmailController,
              decoration: const InputDecoration(labelText: "Email")),
          TextField(
              controller: _registerPasswordController,
              decoration: const InputDecoration(labelText: "Password"),
              obscureText: true),
          ElevatedButton(onPressed: _register, child: const Text("Register")),
        ],
      ),
    );
  }
}
