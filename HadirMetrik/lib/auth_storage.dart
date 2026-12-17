import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class SessionStorage {
  Future<void> saveSession({
    required String token,
    required String accountKey,
    String? role,
  });

  Future<String?> readToken();
  Future<String?> readAccountKey();
  Future<String?> readRole();
  Future<void> clearSession();
}

class SecureSessionStorage implements SessionStorage {
  static const _tokenKey = 'hadirmetrik.auth.token.v1';
  static const _accountKey = 'hadirmetrik.auth.account_key.v1';
  static const _roleKey = 'hadirmetrik.auth.role.v1';

  final FlutterSecureStorage _storage;

  SecureSessionStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<void> saveSession({
    required String token,
    required String accountKey,
    String? role,
  }) async {
    try {
      await _storage.write(key: _tokenKey, value: token);
      await _storage.write(key: _accountKey, value: accountKey);
      if (role != null) {
        await _storage.write(key: _roleKey, value: role);
      } else {
        await _storage.delete(key: _roleKey);
      }
    } catch (e) {
      debugPrint('Failed to save session securely: $e');
    }
  }

  @override
  Future<String?> readToken() async {
    try {
      return await _storage.read(key: _tokenKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> readAccountKey() async {
    try {
      return await _storage.read(key: _accountKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> readRole() async {
    try {
      return await _storage.read(key: _roleKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> clearSession() async {
    try {
      await _storage.delete(key: _tokenKey);
      await _storage.delete(key: _accountKey);
      await _storage.delete(key: _roleKey);
    } catch (_) {}
  }
}

class InMemorySessionStorage implements SessionStorage {
  String? _token;
  String? _accountKey;
  String? _role;

  @override
  Future<void> saveSession({
    required String token,
    required String accountKey,
    String? role,
  }) async {
    _token = token;
    _accountKey = accountKey;
    _role = role;
  }

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<String?> readAccountKey() async => _accountKey;

  @override
  Future<String?> readRole() async => _role;

  @override
  Future<void> clearSession() async {
    _token = null;
    _accountKey = null;
    _role = null;
  }
}
