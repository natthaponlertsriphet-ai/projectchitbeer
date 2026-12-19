import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/network_provider.dart';
import '../../providers/theme_provider.dart';
import '../../routes/app_router.dart';
import '../../services/app_config_service.dart';
import '../../services/app_update_service.dart';
import '../widgets/app_card.dart';
import '../widgets/app_logo.dart';
import 'admin/admin_dashboard_screen.dart';
import 'admin/attendance_records_screen.dart';
import 'admin/employees_screen.dart';
import 'admin/export_excel_screen.dart';
import 'admin/reports_screen.dart';
import 'admin/user_accounts_screen.dart';
import 'admin/wifi_networks_screen.dart';
import 'admin/working_settings_screen.dart';
import 'employee_dashboard_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';

class _NavItemSpec {
  final String viewId;
  final String label;
  final IconData icon;
  final String? badge;

  const _NavItemSpec({
    required this.viewId,
    required this.label,
    required this.icon,
    this.badge,
  });
}

class MainNavigationScreen extends ConsumerStatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  ConsumerState<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends ConsumerState<MainNavigationScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late Timer _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _restoreSavedActiveView();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AppUpdateService.checkAndPrompt(context, showUpToDateMessage: false);
      }
    });
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  Future<void> _restoreSavedActiveView() async {
    // Only restore from storage if no explicit view was already selected
    if (ref.read(activeViewProvider) != null) return;
    final saved = await AppConfigService.getSavedActiveView();
    if (!mounted || saved == null || saved.isEmpty) return;
    if (!AppViewIds.allValidViews.contains(saved)) return;
    final auth = ref.read(authProvider);
    final user = auth.user;
    if (!auth.isAuthenticated || user == null) return;
    if (!user.isAdmin && AppViewIds.adminOnlyViews.contains(saved)) return;
    if (ref.read(activeViewProvider) == null) {
      ref.read(activeViewProvider.notifier).state = saved;
    }
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    super.dispose();
  }

  String _resolveActiveView(UserModel user, String? rawView) {
    final fallback = user.isAdmin ? AppViewIds.adminDashboard : AppViewIds.checkin;
    if (rawView == null || rawView.isEmpty || !AppViewIds.allValidViews.contains(rawView)) {
      return fallback;
    }
    // RBAC guard matching switchView() + ADMIN_ONLY_VIEWS in js/app.js
    if (!user.isAdmin && AppViewIds.adminOnlyViews.contains(rawView)) {
      return AppViewIds.checkin;
    }
    return rawView;
  }

  void _selectView(String viewId, {bool closeDrawer = false}) {
    final user = ref.read(authProvider).user;
    final safeView = user != null ? _resolveActiveView(user, viewId) : viewId;
    ref.read(activeViewProvider.notifier).state = safeView;
    AppConfigService.saveActiveView(safeView);
    if (closeDrawer && (_scaffoldKey.currentState?.isDrawerOpen ?? false)) {
      Navigator.of(context).pop();
    }
  }

  Widget _buildViewBody(String viewId) {
    switch (viewId) {
      case AppViewIds.adminDashboard:
        return AdminDashboardScreen(
          onOpenRecords: () => _selectView(AppViewIds.attendanceRecords),
        );
      case AppViewIds.attendanceRecords:
        return const AttendanceRecordsScreen();
      case AppViewIds.employees:
        return const EmployeesScreen();
      case AppViewIds.wifiNetworks:
        return const WifiNetworksScreen();
      case AppViewIds.reports:
        return const ReportsScreen();
      case AppViewIds.exportExcel:
        return const ExportExcelScreen();
      case AppViewIds.workingSettings:
        return const WorkingSettingsScreen();
      case AppViewIds.userAccounts:
        return const UserAccountsScreen();
      case AppViewIds.employeeDashboard:
        return const EmployeeDashboardScreen();
      case AppViewIds.attendanceHistory:
        return const HistoryScreen();
      case AppViewIds.profile:
        return const ProfileScreen();
      case AppViewIds.checkin:
      default:
        return const HomeScreen();
    }
  }

  String _initialsFor(UserModel user) {
    final code = user.empCode.trim();
    if (user.isAdmin) return 'AD';
    if (code.length >= 2) return code.substring(0, 2).toUpperCase();
    if (user.nameTh.trim().isNotEmpty) return user.nameTh.trim().characters.first;
    return 'EM';
  }

  Future<void> _confirmLogout() async {
    final p = context.palette;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.logout, color: p.statusAbsent, size: 22),
            const SizedBox(width: 8),
            const Text('ออกจากระบบ', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          ],
        ),
        content: Text(
          'คุณต้องการออกจากระบบและกลับไปยังหน้าเข้าสู่ระบบหรือไม่?',
          style: TextStyle(fontSize: 14, color: p.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: p.statusAbsent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ออกจากระบบ'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      ref.read(activeViewProvider.notifier).state = null;
      await ref.read(authProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final user = auth.user;
    if (!auth.isAuthenticated || user == null) {
      return Scaffold(
        backgroundColor: context.palette.bgCanvas,
        body: const SizedBox.shrink(),
      );
    }

    // Persist active view changes triggered by child screens (e.g. EmployeeDashboardScreen)
    ref.listen<String?>(activeViewProvider, (prev, next) {
      if (next != null && next.isNotEmpty && next != prev) {
        final currentUser = ref.read(authProvider).user;
        if (currentUser != null) {
          AppConfigService.saveActiveView(_resolveActiveView(currentUser, next));
        }
      }
    });

    final p = context.palette;
    final netState = ref.watch(networkProvider);
    final rawView = ref.watch(activeViewProvider) ?? AppConfigService.peekCachedActiveView;
    final activeView = _resolveActiveView(user, rawView);
    final width = MediaQuery.sizeOf(context).width;
    final isDesktopSidebar = width > AppColors.mobileBreakpoint;
    final isCompactPhone = width <= 480;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: p.bgCanvas,
      drawer: isDesktopSidebar
          ? null
          : Drawer(
              width: AppColors.sidebarWidth,
              backgroundColor: p.bgSurface,
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
              child: SafeArea(
                child: _buildSidebarContent(
                  user: user,
                  activeView: activeView,
                  netState: netState,
                  closeDrawerOnTap: true,
                ),
              ),
            ),
      body: Column(
        children: [
          // Top Global Header (72px)
          _buildTopHeader(
            user: user,
            netState: netState,
            showMenuButton: !isDesktopSidebar,
            hideCenterInfo: !isDesktopSidebar,
            compactClock: width <= 1280,
            hideBrandBadge: isCompactPhone,
            hideUserMeta: !isDesktopSidebar,
          ),

          // Main Content Area (Permanent Sidebar on >768px + Viewport)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isDesktopSidebar)
                  Container(
                    width: AppColors.sidebarWidth,
                    decoration: BoxDecoration(
                      color: p.bgSurface,
                      border: Border(right: BorderSide(color: p.borderSubtle)),
                    ),
                    child: _buildSidebarContent(
                      user: user,
                      activeView: activeView,
                      netState: netState,
                      closeDrawerOnTap: false,
                    ),
                  ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      isDesktopSidebar ? 32 : 16,
                      isDesktopSidebar ? 28 : 20,
                      isDesktopSidebar ? 32 : 16,
                      (isDesktopSidebar ? 28 : 20) + MediaQuery.paddingOf(context).bottom,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: AppColors.contentMaxWidth),
                        child: _buildViewBody(activeView),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopHeader({
    required UserModel user,
    required NetworkState netState,
    required bool showMenuButton,
    required bool hideCenterInfo,
    required bool compactClock,
    required bool hideBrandBadge,
    required bool hideUserMeta,
  }) {
    final p = context.palette;
    final isAuthWifi = netState.status.isAuthorizedWifi;
    final clockStr = DateFormat('HH:mm:ss').format(_now);
    final topInset = MediaQuery.paddingOf(context).top;
    final horizontalPad = hideBrandBadge ? 14.0 : 24.0;

    return Container(
      height: AppColors.headerHeight + topInset,
      padding: EdgeInsets.fromLTRB(horizontalPad, topInset, horizontalPad, 0),
      decoration: BoxDecoration(
        color: p.isDark ? p.bgSurface.withValues(alpha: 0.94) : p.bgSurface,
        border: Border(bottom: BorderSide(color: p.borderSubtle)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.isDark ? 0.45 : 0.06),
            blurRadius: p.isDark ? 4 : 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          // Brand Section
          if (showMenuButton) ...[
            InkWell(
              onTap: () => _scaffoldKey.currentState?.openDrawer(),
              borderRadius: BorderRadius.circular(AppColors.radiusSm),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: p.bgSurface,
                  borderRadius: BorderRadius.circular(AppColors.radiusSm),
                  border: Border.all(color: p.borderSubtle),
                ),
                child: Icon(Icons.menu, size: 18, color: p.textPrimary),
              ),
            ),
            const SizedBox(width: 10),
          ],
          ChitHoldingLogo(
            height: hideBrandBadge ? 28 : 34,
            maxWidth: hideBrandBadge ? 140 : 168,
          ),

          // Center Live Info: Server Clock & Wi-Fi Status Pill (flexible so it never overflows)
          if (hideCenterInfo)
            const Spacer()
          else
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: p.bgSubtle,
                          borderRadius: BorderRadius.circular(AppColors.radiusFull),
                          border: Border.all(color: p.borderSubtle),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: p.statusNormal,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: p.statusNormal.withValues(alpha: 0.25),
                                    blurRadius: 0,
                                    spreadRadius: 3,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 7),
                            if (!compactClock)
                              Text(
                                'เวลาเซิร์ฟเวอร์: ',
                                style: TextStyle(fontSize: 12, color: p.textSecondary),
                              ),
                            Text(
                              clockStr,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: p.textPrimary,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: isAuthWifi ? p.statusNormalBg : p.statusAbsentBg,
                            borderRadius: BorderRadius.circular(AppColors.radiusFull),
                            border: Border.all(
                              color: isAuthWifi ? p.statusNormalBorder : p.statusAbsentBorder,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isAuthWifi ? Icons.wifi : Icons.wifi_off,
                                size: 13,
                                color: isAuthWifi ? p.statusNormalText : p.statusAbsentText,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  isAuthWifi ? 'Wi-Fi: ${netState.status.ssid}' : 'Wi-Fi ภายนอก',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: isAuthWifi ? p.statusNormalText : p.statusAbsentText,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Right Header Actions: Theme Toggle + User Profile Chip
          InkWell(
            onTap: () => ref.read(themeProvider.notifier).toggleTheme(),
            borderRadius: BorderRadius.circular(AppColors.radiusSm),
            child: Tooltip(
              message: 'สลับธีม สว่าง / มืด',
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: p.bgSurface,
                  borderRadius: BorderRadius.circular(AppColors.radiusSm),
                  border: Border.all(color: p.borderSubtle),
                ),
                child: Icon(
                  p.isDark ? Icons.wb_sunny_outlined : Icons.dark_mode_outlined,
                  size: 16,
                  color: p.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: () => _selectView(AppViewIds.profile),
            borderRadius: BorderRadius.circular(AppColors.radiusFull),
            child: Container(
              padding: EdgeInsets.fromLTRB(4, 3, hideUserMeta ? 4 : 10, 3),
              decoration: BoxDecoration(
                color: p.bgSurface,
                borderRadius: BorderRadius.circular(AppColors.radiusFull),
                border: Border.all(color: p.borderSubtle),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: p.brandPrimary,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      _initialsFor(user),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: p.textInverse,
                      ),
                    ),
                  ),
                  if (!hideUserMeta) ...[
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 120),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            user.nameTh,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            user.isAdmin ? 'Administrator' : user.position,
                            style: TextStyle(fontSize: 10.5, color: p.textMuted),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebarContent({
    required UserModel user,
    required String activeView,
    required NetworkState netState,
    required bool closeDrawerOnTap,
  }) {
    final p = context.palette;
    final isAuthWifi = netState.status.isAuthorizedWifi;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (user.isAdmin) ...[
                    _navGroupTitle('ภาพรวมผู้ดูแลระบบ', first: true),
                    _navItem(
                      const _NavItemSpec(
                        viewId: AppViewIds.adminDashboard,
                        label: 'Admin Dashboard',
                        icon: Icons.grid_view_rounded,
                      ),
                      activeView: activeView,
                      isAdmin: true,
                      closeDrawer: closeDrawerOnTap,
                    ),
                    _navItem(
                      const _NavItemSpec(
                        viewId: AppViewIds.attendanceRecords,
                        label: 'ปฏิทินลงเวลารายวัน',
                        icon: Icons.calendar_today_outlined,
                      ),
                      activeView: activeView,
                      isAdmin: true,
                      closeDrawer: closeDrawerOnTap,
                    ),
                    _navGroupTitle('การจัดการองค์กร'),
                    _navItem(
                      const _NavItemSpec(
                        viewId: AppViewIds.employees,
                        label: 'จัดการข้อมูลพนักงาน',
                        icon: Icons.groups_outlined,
                      ),
                      activeView: activeView,
                      isAdmin: true,
                      closeDrawer: closeDrawerOnTap,
                    ),
                    _navItem(
                      const _NavItemSpec(
                        viewId: AppViewIds.wifiNetworks,
                        label: 'จัดการเครือข่าย Wi-Fi',
                        icon: Icons.wifi,
                      ),
                      activeView: activeView,
                      isAdmin: true,
                      closeDrawer: closeDrawerOnTap,
                    ),
                    _navGroupTitle('รายงานและส่งออก'),
                    _navItem(
                      const _NavItemSpec(
                        viewId: AppViewIds.reports,
                        label: 'รายงานสรุปการเข้างาน',
                        icon: Icons.bar_chart_rounded,
                      ),
                      activeView: activeView,
                      isAdmin: true,
                      closeDrawer: closeDrawerOnTap,
                    ),
                    _navItem(
                      const _NavItemSpec(
                        viewId: AppViewIds.exportExcel,
                        label: 'ส่งออกรายงาน Excel',
                        icon: Icons.download_outlined,
                      ),
                      activeView: activeView,
                      isAdmin: true,
                      closeDrawer: closeDrawerOnTap,
                    ),
                    _navGroupTitle('ตั้งค่าระบบและสิทธิ์'),
                    _navItem(
                      const _NavItemSpec(
                        viewId: AppViewIds.workingSettings,
                        label: 'กำหนดเวลาทำงาน & เกณฑ์สาย',
                        icon: Icons.settings_outlined,
                      ),
                      activeView: activeView,
                      isAdmin: true,
                      closeDrawer: closeDrawerOnTap,
                    ),
                    _navItem(
                      const _NavItemSpec(
                        viewId: AppViewIds.userAccounts,
                        label: 'จัดการบัญชี & สิทธิ์ผู้ใช้',
                        icon: Icons.manage_accounts_outlined,
                      ),
                      activeView: activeView,
                      isAdmin: true,
                      closeDrawer: closeDrawerOnTap,
                    ),
                  ] else ...[
                    _navGroupTitle('เมนูพนักงาน', first: true),
                    _navItem(
                      const _NavItemSpec(
                        viewId: AppViewIds.checkin,
                        label: 'ลงเวลาเข้า–ออกงาน',
                        icon: Icons.access_time,
                        badge: 'LIVE',
                      ),
                      activeView: activeView,
                      isAdmin: false,
                      closeDrawer: closeDrawerOnTap,
                    ),
                    _navItem(
                      const _NavItemSpec(
                        viewId: AppViewIds.employeeDashboard,
                        label: 'ตารางเวลางาน & สรุปส่วนตัว',
                        icon: Icons.calendar_today_outlined,
                      ),
                      activeView: activeView,
                      isAdmin: false,
                      closeDrawer: closeDrawerOnTap,
                    ),
                    _navItem(
                      const _NavItemSpec(
                        viewId: AppViewIds.attendanceHistory,
                        label: 'ประวัติการลงเวลาส่วนตัว',
                        icon: Icons.history,
                      ),
                      activeView: activeView,
                      isAdmin: false,
                      closeDrawer: closeDrawerOnTap,
                    ),
                  ],
                  _navGroupTitle('บัญชีและแอปพลิเคชัน'),
                  _navItem(
                    const _NavItemSpec(
                      viewId: AppViewIds.profile,
                      label: 'โปรไฟล์',
                      icon: Icons.person_outline,
                    ),
                    activeView: activeView,
                    isAdmin: user.isAdmin,
                    closeDrawer: closeDrawerOnTap,
                  ),
                ],
              ),
            ),
          ),

          // Bottom Live Wi-Fi Widget in Sidebar (.wifi-live-widget)
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.bgCanvas,
              borderRadius: BorderRadius.circular(AppColors.radiusMd),
              border: Border.all(color: p.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'WI-FI สำนักงาน',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                          color: p.textMuted,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    AppStatusBadge(
                      label: netState.isChecking
                          ? 'CHECKING'
                          : (isAuthWifi ? 'VERIFIED' : 'BLOCKED'),
                      tone: isAuthWifi ? AppStatusTone.normal : AppStatusTone.absent,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      fontSize: 10,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: isAuthWifi ? p.statusNormal : p.statusAbsent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        netState.status.ssid,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: p.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'IP: ${netState.status.clientIp}',
                  style: TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    color: p.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 34,
                  child: OutlinedButton.icon(
                    onPressed: () => AppUpdateService.checkAndPrompt(
                      context,
                      showUpToDateMessage: true,
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: p.bgSurface,
                      foregroundColor: p.textPrimary,
                      side: BorderSide(color: p.borderStrong),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppColors.radiusSm),
                      ),
                    ),
                    icon: const Icon(Icons.system_update_alt, size: 13),
                    label: const Text(
                      'ตรวจสอบอัพเดทเวอร์ชั่นใหม่ล่าสุด',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 34,
                  child: OutlinedButton.icon(
                    onPressed: _confirmLogout,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: p.statusAbsentBg,
                      foregroundColor: p.statusAbsentText,
                      side: BorderSide(color: p.statusAbsentBorder),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppColors.radiusSm),
                      ),
                    ),
                    icon: const Icon(Icons.logout, size: 14),
                    label: const Text('ออกจากระบบ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _navGroupTitle(String title, {bool first = false}) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(10, first ? 4 : 14, 10, 6),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: p.textMuted,
        ),
      ),
    );
  }

  Widget _navItem(
    _NavItemSpec item, {
    required String activeView,
    required bool isAdmin,
    required bool closeDrawer,
  }) {
    final p = context.palette;
    final isActive = item.viewId == activeView;
    final accentColor = isAdmin ? p.chitGold : p.statusNormal;

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: InkWell(
        onTap: () => _selectView(item.viewId, closeDrawer: closeDrawer),
        borderRadius: BorderRadius.circular(AppColors.radiusSm),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isActive ? p.bgSubtle : Colors.transparent,
            borderRadius: BorderRadius.circular(AppColors.radiusSm),
            border: isActive
                ? Border(left: BorderSide(color: accentColor, width: 3))
                : null,
          ),
          child: Row(
            children: [
              Icon(
                item.icon,
                size: 16,
                color: isActive
                    ? p.textPrimary
                    : p.textSecondary.withValues(alpha: 0.78),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  item.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                    color: isActive ? p.textPrimary : p.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (item.badge != null)
                AppStatusBadge(
                  label: item.badge!,
                  tone: AppStatusTone.normal,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  fontSize: 10,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
