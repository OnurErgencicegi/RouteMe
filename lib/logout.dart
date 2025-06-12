import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'login.dart';

final _secureStorage = const FlutterSecureStorage();
// logout function that deletes the token and isLoggedIn value from secure storage and navigates to login screen
  // this function is called when the user clicks on the logout button in the app bar
  //also im calling this function in the timeout situation in the app
Future<void> globalLogout(BuildContext context) async {
  await _secureStorage.delete(key: 'jwt_token');
  await _secureStorage.write(key: 'isLoggedIn', value: 'false');

  if (context.mounted) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const LoginScreen()),
    );
  }
}
