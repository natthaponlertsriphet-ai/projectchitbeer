import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';

class AppConfigService {
  static const String _keyServerUrl = 'worktime_server_url';
  static const String _keyAuthToken = 'worktime_auth_token';
  static const String _keyAuthUser = 'worktime_auth_user';
  static const String _keyActiveView = 'worktime_active_view';

  // Legacy profile keys cleared on logout
  static const String _keyEmpCode = 'worktime_emp_code';
  static const String _keyEmpName = 'worktime_emp_name';
  static const String _keyEmpDept = 'worktime_emp_dept';
  static const String _keyEmpPos = 'worktime_emp_pos';
  static const String _keyUserRole = 'worktime_user_role';

  static const String defaultServerUrl = String.fromEnvironment(
    'WORKTIME_SERVER_URL',
    defaultValue: 'http://localhost:3000',
  );

  // In-memory caches so session & active view are readable without storage races
  static String? _cachedToken;
  static String? _cachedActiveView;

  /// Synchronous peek of cached active view (pre-populated during session restore).
  static String? get peekCachedActiveView => _cachedActiveView;

  static String get _resolvedDefaultServerUrl {
    if (kIsWeb) {
      final host = Uri.base.host.trim();
      if (host.isNotEmpty) {
        final scheme = Uri.base.scheme == 'https' ? 'https' : 'http';
        return '$scheme://$host:3000';
      }
      return 'http://localhost:3000';
    }
    return defaultServerUrl;
  }

  static Future<String> getServerUrl() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_keyServerUrl);
      if (saved != null && saved.trim().isNotEmpty) {
        return saved.trim().replaceAll(RegExp(r'/+$'), '');
      }
    } catch (_) {}
    return _resolvedDefaultServerUrl;
  }

  static Future<void> setServerUrl(String url) async {
    final cleaned = url.trim().replaceAll(RegExp(r'/+$'), '');
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyServerUrl, cleaned);
    } catch (_) {}
  }

  static Future<String?> getAuthToken() async {
    if (_cachedToken != null && _cachedToken!.isNotEmpty) {
      return _cachedToken;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(_keyAuthToken);
      if (token != null && token.trim().isNotEmpty) {
        _cachedToken = token.trim();
        return _cachedToken;
      }
    } catch (_) {}
    return null;
  }

  static Future<UserModel?> getSavedUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_keyAuthUser);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          return UserModel.fromJson(decoded);
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> getSavedActiveView() async {
    if (_cachedActiveView != null && _cachedActiveView!.isNotEmpty) {
      return _cachedActiveView;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_keyActiveView);
      if (saved != null && saved.trim().isNotEmpty) {
        _cachedActiveView = saved.trim();
        return _cachedActiveView;
      }
    } catch (_) {}
    return null;
  }

  static Future<void> saveActiveView(String viewId) async {
    final cleaned = viewId.trim();
    if (cleaned.isEmpty) return;
    _cachedActiveView = cleaned;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyActiveView, cleaned);
    } catch (_) {}
  }

  static Future<void> saveSession({
    required String token,
    required UserModel user,
  }) async {
    _cachedToken = token;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyAuthToken, token);
      await prefs.setString(_keyAuthUser, jsonEncode(user.toJson()));
    } catch (_) {}
  }

  static Future<void> clearSession() async {
    _cachedToken = null;
    _cachedActiveView = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyAuthToken);
      await prefs.remove(_keyAuthUser);
      await prefs.remove(_keyActiveView);
      await prefs.remove(_keyEmpCode);
      await prefs.remove(_keyEmpName);
      await prefs.remove(_keyEmpDept);
      await prefs.remove(_keyEmpPos);
      await prefs.remove(_keyUserRole);
    } catch (_) {}
  }

  /// Resets static in-memory caches between widget tests.
  @visibleForTesting
  static void resetMemoryCacheForTest() {
    _cachedToken = null;
    _cachedActiveView = null;
  }
}
