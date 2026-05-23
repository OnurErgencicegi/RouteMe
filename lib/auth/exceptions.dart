// lib/auth/exceptions.dart

class DeactivatedAccountException implements Exception {
  const DeactivatedAccountException();
}

class BannedAccountException implements Exception {
  final String? bannedUntil;
  const BannedAccountException({this.bannedUntil});
}

class DeletedAccountException implements Exception {
  const DeletedAccountException();
}
