import 'dart:developer';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Resilient auth session storage that pairs [FlutterSecureStorage] with an
/// in-memory cache and a [SharedPreferences] fallback so a corrupted Keystore
/// entry or platform secure-storage error never breaks login or API auth headers.
class SafeAuthStorage {
  static const String _tokenKey = 'auth_token';
  static const String _profileKey = 'user_profile';
  static const String _fallbackTokenKey = 'fallback_auth_token_v1';
  static const String _fallbackProfileKey = 'fallback_user_profile_v1';

  final FlutterSecureStorage _secureStorage;

  String? _memoryToken;
  String? _memoryProfile;

  SafeAuthStorage(this._secureStorage);

  Future<void> writeToken(String token) async {
    _memoryToken = token;
    await _writeValue(
      secureKey: _tokenKey,
      fallbackKey: _fallbackTokenKey,
      value: token,
    );
  }

  Future<String?> readToken() async {
    if (_memoryToken != null && _memoryToken!.isNotEmpty) {
      return _memoryToken;
    }
    final value = await _readValue(
      secureKey: _tokenKey,
      fallbackKey: _fallbackTokenKey,
    );
    if (value != null && value.isNotEmpty) {
      _memoryToken = value;
    }
    return value;
  }

  Future<void> writeProfile(String profileJson) async {
    _memoryProfile = profileJson;
    await _writeValue(
      secureKey: _profileKey,
      fallbackKey: _fallbackProfileKey,
      value: profileJson,
    );
  }

  Future<String?> readProfile() async {
    if (_memoryProfile != null && _memoryProfile!.isNotEmpty) {
      return _memoryProfile;
    }
    final value = await _readValue(
      secureKey: _profileKey,
      fallbackKey: _fallbackProfileKey,
    );
    if (value != null && value.isNotEmpty) {
      _memoryProfile = value;
    }
    return value;
  }

  Future<void> clearSession() async {
    _memoryToken = null;
    _memoryProfile = null;
    try {
      await _secureStorage.delete(key: _tokenKey);
    } catch (_) {}
    try {
      await _secureStorage.delete(key: _profileKey);
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_fallbackTokenKey);
      await prefs.remove(_fallbackProfileKey);
    } catch (_) {}
  }

  Future<void> _writeValue({
    required String secureKey,
    required String fallbackKey,
    required String value,
  }) async {
    try {
      await _secureStorage.write(key: secureKey, value: value);
      // Clear any previous fallback copy once secure write succeeds
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(fallbackKey);
      } catch (_) {}
      return;
    } catch (e) {
      log('⚠️ [SafeAuthStorage] Secure write failed for $secureKey: $e');
      // On Android KeyStore corruption (e.g., BadPaddingException), resetting
      // secure storage once allows subsequent writes to succeed cleanly.
      try {
        await _secureStorage.deleteAll();
        await _secureStorage.write(key: secureKey, value: value);
        return;
      } catch (retryErr) {
        log('⚠️ [SafeAuthStorage] Secure retry failed for $secureKey: $retryErr');
      }
    }

    // Fallback to SharedPreferences if secure storage is unavailable on device
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(fallbackKey, value);
    } catch (prefErr) {
      log('⚠️ [SafeAuthStorage] Fallback write failed for $fallbackKey: $prefErr');
    }
  }

  Future<String?> _readValue({
    required String secureKey,
    required String fallbackKey,
  }) async {
    try {
      final val = await _secureStorage.read(key: secureKey);
      if (val != null && val.isNotEmpty) return val;
    } catch (e) {
      log('⚠️ [SafeAuthStorage] Secure read failed for $secureKey: $e');
      try {
        await _secureStorage.deleteAll();
      } catch (_) {}
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final val = prefs.getString(fallbackKey);
      if (val != null && val.isNotEmpty) return val;
    } catch (_) {}
    return null;
  }
}
