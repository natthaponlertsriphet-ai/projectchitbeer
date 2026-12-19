import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/app_colors.dart';
import '../presentation/screens/login_screen.dart';
import '../presentation/screens/main_navigation_screen.dart';
import '../providers/auth_provider.dart';

class AppViewIds {
  // Admin Views (ADMIN_ONLY_VIEWS)
  static const String adminDashboard = 'view-admin-dashboard';
  static const String attendanceRecords = 'view-attendance-records';
  static const String employees = 'view-employees';
  static const String wifiNetworks = 'view-wifi-networks';
  static const String reports = 'view-reports';
  static const String exportExcel = 'view-export-excel';
  static const String workingSettings = 'view-working-settings';
  static const String userAccounts = 'view-user-accounts';

  // Employee Views
  static const String checkin = 'view-checkin';
  static const String employeeDashboard = 'view-employee-dashboard';
  static const String attendanceHistory = 'view-attendance-history';

  // Shared Views
  static const String profile = 'view-profile';

  static const Set<String> adminOnlyViews = {
    adminDashboard,
    attendanceRecords,
    employees,
    wifiNetworks,
    reports,
    exportExcel,
    workingSettings,
    userAccounts,
  };

  static const Set<String> allValidViews = {
    adminDashboard,
    attendanceRecords,
    employees,
    wifiNetworks,
    reports,
    exportExcel,
    workingSettings,
    userAccounts,
    checkin,
    employeeDashboard,
    attendanceHistory,
    profile,
  };
}

/// Active view ID inside `MainNavigationScreen` (null means role default).
final activeViewProvider = StateProvider<String?>((ref) => null);

class _AuthRouterRefreshNotifier extends ChangeNotifier {
  _AuthRouterRefreshNotifier(Ref ref) {
    _sub = ref.listen<AuthState>(
      authProvider,
      (_, __) => notifyListeners(),
    );
  }

  late final ProviderSubscription<AuthState> _sub;

  @override
  void dispose() {
    _sub.close();
    super.dispose();
  }
}

class _AuthSplashScreen extends StatelessWidget {
  const _AuthSplashScreen();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      backgroundColor: p.bgCanvas,
      body: Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: p.chitGold,
          ),
        ),
      ),
    );
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _AuthRouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  final router = GoRouter(
    initialLocation: '/loading',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final location = state.matchedLocation;

      if (!auth.isInitialized) {
        return location == '/loading' ? null : '/loading';
      }
      if (!auth.isAuthenticated) {
        return location == '/login' ? null : '/login';
      }
      if (location == '/login' || location == '/loading') {
        return '/';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/loading',
        builder: (context, state) => const _AuthSplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/',
        builder: (context, state) => const MainNavigationScreen(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
