import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/user_model.dart';
import '../services/app_config_service.dart';
import '../services/attendance_api_service.dart';
import 'attendance_provider.dart';

class AuthState {
  final UserModel? user;
  final String? token;
  final bool isLoading;
  final bool isInitialized;
  final String? errorMessage;

  const AuthState({
    this.user,
    this.token,
    this.isLoading = false,
    this.isInitialized = false,
    this.errorMessage,
  });

  bool get isAuthenticated =>
      user != null && token != null && token!.trim().isNotEmpty;

  AuthState copyWith({
    UserModel? user,
    bool clearUser = false,
    String? token,
    bool clearToken = false,
    bool? isLoading,
    bool? isInitialized,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      token: clearToken ? null : (token ?? this.token),
      isLoading: isLoading ?? this.isLoading,
      isInitialized: isInitialized ?? this.isInitialized,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final api = ref.watch(attendanceApiProvider);
  return AuthNotifier(api);
});

class AuthNotifier extends StateNotifier<AuthState> {
  final AttendanceApiService _api;

  AuthNotifier(
    this._api, {
    bool autoRestore = true,
    AuthState? initialState,
  }) : super(initialState ??
            AuthState(
              isLoading: autoRestore,
              isInitialized: !autoRestore,
            )) {
    if (autoRestore) {
      _restoreSession();
    }
  }

  Future<void> _restoreSession() async {
    final results = await Future.wait([
      AppConfigService.getAuthToken(),
      AppConfigService.getSavedUser(),
      AppConfigService.getSavedActiveView(),
    ]);
    final token = results[0] as String?;
    final savedUser = results[1] as UserModel?;

    if (token == null || token.isEmpty) {
      if (mounted) {
        state = const AuthState(isLoading: false, isInitialized: true);
      }
      return;
    }

    // Hydrate saved user + token immediately so refresh never flashes LoginScreen
    // and never blocks on network latency.
    if (savedUser != null) {
      if (mounted) {
        state = AuthState(
          user: savedUser,
          token: token,
          isLoading: false,
          isInitialized: true,
        );
      }
      unawaited(_revalidateTokenInBackground(token));
      return;
    }

    // Token exists without cached user profile: validate before leaving /loading
    final res = await _api.fetchMe(token);
    if (!mounted) return;

    if (res['success'] == true && res['user'] is Map<String, dynamic>) {
      final user = UserModel.fromJson(res['user'] as Map<String, dynamic>);
      await AppConfigService.saveSession(token: token, user: user);
      if (mounted) {
        state = AuthState(
          user: user,
          token: token,
          isLoading: false,
          isInitialized: true,
        );
      }
      return;
    }

    final statusCode = res['statusCode'] as int?;
    if (statusCode == 401 || statusCode == 403 || res['unauthorized'] == true) {
      await AppConfigService.clearSession();
    }
    if (mounted) {
      state = const AuthState(isLoading: false, isInitialized: true);
    }
  }

  Future<void> _revalidateTokenInBackground(String token) async {
    final res = await _api.fetchMe(token);
    if (!mounted || state.token != token) return;

    if (res['success'] == true && res['user'] is Map<String, dynamic>) {
      final refreshedUser = UserModel.fromJson(res['user'] as Map<String, dynamic>);
      await AppConfigService.saveSession(token: token, user: refreshedUser);
      if (mounted && state.token == token) {
        state = state.copyWith(user: refreshedUser);
      }
      return;
    }

    // Only clear session & redirect to /login on explicit 401/403 unauthorized,
    // never on a transient connection timeout during page reload.
    final statusCode = res['statusCode'] as int?;
    if (statusCode == 401 || statusCode == 403 || res['unauthorized'] == true) {
      await AppConfigService.clearSession();
      if (mounted && state.token == token) {
        state = const AuthState(isLoading: false, isInitialized: true);
      }
    }
  }

  Future<bool> login({
    required String username,
    required String password,
    required String loginType,
  }) async {
    final trimmedUser = username.trim();
    if (trimmedUser.isEmpty || password.isEmpty) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'กรุณากรอกชื่อผู้ใช้และรหัสผ่านให้ครบถ้วน',
      );
      return false;
    }

    state = state.copyWith(isLoading: true, clearError: true);

    final res = await _api.login(
      username: trimmedUser,
      password: password,
      loginType: loginType,
    );

    if (!mounted) return false;

    if (res['success'] == true &&
        res['token'] is String &&
        (res['token'] as String).trim().isNotEmpty &&
        res['user'] is Map<String, dynamic>) {
      final token = (res['token'] as String).trim();
      final user = UserModel.fromJson(res['user'] as Map<String, dynamic>);
      await AppConfigService.saveSession(token: token, user: user);
      if (mounted) {
        state = AuthState(
          user: user,
          token: token,
          isLoading: false,
          isInitialized: true,
        );
      }
      return true;
    }

    state = state.copyWith(
      isLoading: false,
      isInitialized: true,
      errorMessage: res['message'] as String? ?? 'ชื่อผู้ใช้หรือรหัสผ่านไม่ถูกต้อง',
    );
    return false;
  }

  Future<void> logout() async {
    await AppConfigService.clearSession();
    if (mounted) {
      state = const AuthState(isLoading: false, isInitialized: true);
    }
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(clearError: true);
    }
  }
}
