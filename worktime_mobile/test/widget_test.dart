import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:worktime_mobile/main.dart';
import 'package:worktime_mobile/models/attendance_model.dart';
import 'package:worktime_mobile/models/network_model.dart';
import 'package:worktime_mobile/models/user_model.dart';
import 'package:worktime_mobile/models/work_settings_model.dart';
import 'package:worktime_mobile/providers/admin_providers.dart';
import 'package:worktime_mobile/providers/attendance_provider.dart';
import 'package:worktime_mobile/providers/auth_provider.dart';
import 'package:worktime_mobile/providers/network_provider.dart';
import 'package:worktime_mobile/providers/theme_provider.dart';
import 'package:worktime_mobile/routes/app_router.dart';
import 'package:worktime_mobile/services/admin_api_service.dart';
import 'package:worktime_mobile/services/app_config_service.dart';
import 'package:worktime_mobile/services/attendance_api_service.dart';
import 'package:worktime_mobile/services/wifi_service.dart';

class MockWifiService extends WifiVerificationService {
  @override
  Future<NetworkStatusModel> verifyCurrentNetwork() async {
    return const NetworkStatusModel(
      isAuthorizedWifi: true,
      ssid: 'chitholebrewing',
      clientIp: '192.0.2.10',
      subnet: '192.0.2.0/24',
      location: 'Chit Hole Brewing - สำนักงานใหญ่ (จุดลงเวลาหลัก)',
      message: 'เชื่อมต่อเครือข่าย Wi-Fi หลัก chitholebrewing แล้ว (พร้อมลงเวลา)',
    );
  }
}

class MockAttendanceApiService extends AttendanceApiService {
  @override
  Future<Map<String, dynamic>> login({
    required String username,
    required String password,
    required String loginType,
  }) async {
    return {
      'success': true,
      'token': 'mock-token-123',
      'user': {
        'id': 2,
        'empCode': '001',
        'nameTh': 'พนักงาน ทดสอบ',
        'nameEn': 'Test Employee',
        'role': loginType == 'admin' ? 'admin' : 'employee',
        'departmentId': 1,
        'departmentName': 'Chit Holding',
        'position': 'Staff',
        'email': 'emp001@chitholding.com',
      },
    };
  }

  @override
  Future<Map<String, dynamic>> fetchMe(String token) async => {
        'success': false,
        'statusCode': 401,
        'message': 'Unauthorized',
      };

  @override
  Future<List<Map<String, dynamic>>> fetchAttendance({String? empCode}) async => [];

  @override
  Future<List<Map<String, dynamic>>> fetchEmployees() async => [];

  @override
  Future<Map<String, dynamic>?> fetchSettings() async => {
        'shiftStartTime': '09:00',
        'shiftEndTime': '18:00',
        'gracePeriodMinutes': 15,
        'workDays': ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'],
        'requireWifiStrict': true,
      };
}

class MockAdminApiService extends AdminApiService {
  MockAdminApiService() : super(tokenReader: () => 'mock-admin-token');

  @override
  Future<List<Map<String, dynamic>>> fetchEmployees() async => [
        {
          'id': 1,
          'code': '001',
          'nameTh': 'พนักงาน ทดสอบ',
          'nameEn': 'Test Employee',
          'deptId': 1,
          'position': 'Staff',
          'email': 'emp001@chitholding.com',
          'status': 'active',
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> fetchAttendance({
    String? date,
    String? month,
    String? empCode,
  }) async =>
      [];

  @override
  Future<Map<String, dynamic>> fetchReportsSummary({String? month}) async => {
        'month': month ?? 'all',
        'summary': [],
      };

  @override
  Future<List<Map<String, dynamic>>> fetchWifiNetworks() async => [];

  @override
  Future<Map<String, dynamic>> fetchSettings() async => {
        'shiftStartTime': '09:00',
        'shiftEndTime': '18:00',
        'gracePeriodMinutes': 15,
        'workDays': ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'],
        'requireWifiStrict': true,
      };

  @override
  Future<List<Map<String, dynamic>>> fetchUsers() async => [];
}

class TransientTimeoutMockApiService extends MockAttendanceApiService {
  @override
  Future<Map<String, dynamic>> fetchMe(String token) async {
    // Simulates a transient network blip (no 401/403 statusCode) during page reload
    return {
      'success': false,
      'statusCode': null,
      'message': 'Connection timeout',
    };
  }
}

void main() {
  test('formatWorkDuration formats minutes and decimal hours as X ชม. Y นาที', () {
    expect(formatWorkDuration(workMinutes: 495), '8 ชม. 15 นาที');
    expect(formatWorkDuration(workMinutes: 45), '0 ชม. 45 นาที');
    expect(formatWorkDuration(workMinutes: 0), '0 ชม. 0 นาที');
    expect(formatWorkDuration(workHours: 8.5), '8 ชม. 30 นาที');
  });

  test('formatLateDuration formats late minutes >= 60 as hours + minutes', () {
    expect(formatLateDuration(0), '');
    expect(formatLateDuration(-10), '');
    expect(formatLateDuration(15), '15 นาที');
    expect(formatLateDuration(15, compact: true), '15 น.');
    expect(formatLateDuration(60), '1 ชม.');
    expect(formatLateDuration(60, compact: true), '1 ชม.');
    expect(formatLateDuration(871), '14 ชม. 31 นาที');
    expect(formatLateDuration(871, compact: true), '14 ชม. 31 น.');

    final lateRecord = AttendanceRecord.fromJson({
      'id': 12,
      'date': '2026-12-05',
      'status': 'late',
      'lateMinutes': 871,
    });
    expect(lateRecord.formattedLateDuration, '14 ชม. 31 นาที');
  });

  test('WorkSettings parses /api/settings payload including overnight shift detection', () {
    final daySettings = WorkSettings.fromJson({
      'shiftStartTime': '09:00',
      'shiftEndTime': '18:00',
      'gracePeriodMinutes': 15,
      'workDays': ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'],
      'requireWifiStrict': true,
    });
    expect(daySettings.lateThresholdTime, '09:15');
    expect(daySettings.workDaysSummaryTh, 'จันทร์ – ศุกร์');
    expect(daySettings.isWorkDay('Mon'), true);
    expect(daySettings.isWorkDay('Sun'), false);
    expect(daySettings.isOvernightShift, false);

    final nightSettings = WorkSettings.fromJson({
      'shiftStartTime': '16:30',
      'shiftEndTime': '00:30',
      'gracePeriodMinutes': 15,
      'workDays': ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'],
    });
    expect(nightSettings.lateThresholdTime, '16:45');
    expect(nightSettings.isOvernightShift, true);
  });

  test('Overnight shift work duration handles midnight crossover without clamping to 0', () {
    final checkIn = DateTime(2026, 12, 4, 16, 30);
    final sameDateWrappedOut = DateTime(2026, 12, 4, 0, 30);
    final nextDayOut = DateTime(2026, 12, 5, 0, 30);

    expect(AttendanceNotifier.computeWorkMinutes(checkIn, sameDateWrappedOut), 480);
    expect(AttendanceNotifier.computeWorkMinutes(checkIn, nextDayOut), 480);

    final record = AttendanceRecord(
      id: 1,
      employeeId: 2,
      employeeName: 'พนักงาน ทดสอบ',
      departmentName: 'Chit Holding',
      date: DateTime(2026, 12, 4),
      checkInTime: checkIn,
      checkOutTime: sameDateWrappedOut,
      status: AttendanceStatus.normal,
    );
    expect(record.formattedWorkDuration, '8 ชม. 0 นาที');
  });

  test('Multi-session cumulative daily duration sums Round 1 + Round 2 accurately', () {
    final baseDate = DateTime(2026, 12, 5);
    final round1 = AttendanceSession(
      round: 1,
      checkIn: DateTime(2026, 12, 5, 9, 0),
      checkOut: DateTime(2026, 12, 5, 12, 0),
      workMinutes: 180,
      workDurationText: '3 ชม. 0 นาที',
    );
    final round2 = AttendanceSession(
      round: 2,
      checkIn: DateTime(2026, 12, 5, 13, 0),
      checkOut: DateTime(2026, 12, 5, 18, 0),
      workMinutes: 300,
      workDurationText: '5 ชม. 0 นาที',
    );

    expect(AttendanceNotifier.sumCompletedSessionMinutes([round1, round2]), 480);

    final record = AttendanceRecord(
      id: 10,
      employeeId: 2,
      employeeName: 'พนักงาน ทดสอบ',
      departmentName: 'Chit Holding',
      date: baseDate,
      checkInTime: round1.checkIn,
      checkOutTime: round2.checkOut,
      status: AttendanceStatus.normal,
      sessions: [round1, round2],
      hasOpenSession: false,
    );
    expect(record.sessionCount, 2);
    expect(record.cumulativeWorkMinutes, 480);
    expect(record.formattedWorkDuration, '8 ชม. 0 นาที');

    final fromBackendJson = AttendanceRecord.fromJson({
      'id': 11,
      'date': '2026-12-05',
      'status': 'normal',
      'hasOpenSession': false,
      'sessions': [
        {'round': 1, 'checkIn': '09:00:00', 'checkOut': '12:00:00', 'workMinutes': 180},
        {'round': 2, 'checkIn': '13:00:00', 'checkOut': '18:00:00', 'workMinutes': 300},
      ],
    });
    expect(fromBackendJson.sessionCount, 2);
    expect(fromBackendJson.cumulativeWorkMinutes, 480);
    expect(fromBackendJson.formattedWorkDuration, '8 ชม. 0 นาที');
  });

  testWidgets('Unauthenticated WorktimeApp renders web-parity LoginScreen',
      (WidgetTester tester) async {
    await initializeDateFormatting('th', null);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockApi = MockAttendanceApiService();
    final originalOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      if (details.exceptionAsString().contains('NetworkImageLoadException') ||
          details.exceptionAsString().contains('HTTP request failed')) {
        return;
      }
      originalOnError?.call(details);
    };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          wifiServiceProvider.overrideWithValue(MockWifiService()),
          attendanceApiProvider.overrideWithValue(mockApi),
          authProvider.overrideWith(
            (ref) => AuthNotifier(
              mockApi,
              autoRestore: false,
              initialState: const AuthState(isLoading: false, isInitialized: true),
            ),
          ),
        ],
        child: const WorktimeApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('เข้าสู่ระบบพนักงาน'), findsOneWidget);
    expect(find.text('พนักงาน (Employee)'), findsOneWidget);
    expect(find.text('ผู้ดูแลระบบ (Admin)'), findsOneWidget);
    expect(find.text('ลงเวลาเข้างาน'), findsNothing);
    expect(find.text('Admin Dashboard'), findsNothing);

    FlutterError.onError = originalOnError;
  });

  testWidgets('Authenticated Employee renders web-parity shell, circular check-in & multi-round panel',
      (WidgetTester tester) async {
    await initializeDateFormatting('th', null);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockApi = MockAttendanceApiService();
    const mockUser = UserModel(
      id: 2,
      empCode: '001',
      nameTh: 'พนักงาน ทดสอบ',
      nameEn: 'Test Employee',
      role: 'employee',
      departmentId: 1,
      departmentName: 'Chit Holding',
      position: 'Staff',
      email: 'emp001@chitholding.com',
      phone: '-',
      avatarUrl: '',
    );

    final sessions = [
      AttendanceSession(
        round: 1,
        checkIn: DateTime(2026, 12, 5, 9, 0),
        checkOut: DateTime(2026, 12, 5, 12, 0),
        workMinutes: 180,
        workDurationText: '3 ชม. 0 นาที',
      ),
      AttendanceSession(
        round: 2,
        checkIn: DateTime(2026, 12, 5, 13, 0),
        checkOut: DateTime(2026, 12, 5, 18, 0),
        workMinutes: 300,
        workDurationText: '5 ชม. 0 นาที',
      ),
    ];

    final originalOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      if (details.exceptionAsString().contains('NetworkImageLoadException') ||
          details.exceptionAsString().contains('HTTP request failed')) {
        return;
      }
      originalOnError?.call(details);
    };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          wifiServiceProvider.overrideWithValue(MockWifiService()),
          attendanceApiProvider.overrideWithValue(mockApi),
          authProvider.overrideWith(
            (ref) => AuthNotifier(
              mockApi,
              autoRestore: false,
              initialState: const AuthState(
                user: mockUser,
                token: 'mock-token-123',
                isLoading: false,
                isInitialized: true,
              ),
            ),
          ),
          attendanceProvider.overrideWith(
            (ref) => AttendanceNotifier(
              ref,
              mockApi,
              autoRefresh: false,
              initialState: AttendanceState(
                hasCheckedIn: true,
                hasCheckedOut: true,
                hasOpenSession: false,
                checkInTime: sessions.first.checkIn,
                checkOutTime: sessions.last.checkOut,
                todaySessions: sessions,
                todayHours: 8.0,
                todayWorkMinutes: 480,
                todayWorkDurationText: '8 ชม. 0 นาที',
              ),
            ),
          ),
        ],
        child: const WorktimeApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('EMPLOYEE PORTAL'), findsNothing);
    expect(find.text('ลงเวลาเข้างานรอบที่ 3'), findsOneWidget);
    expect(find.text('รอบการลงเวลาวันนี้'), findsOneWidget);
    expect(find.text('ครั้งที่ 1'), findsOneWidget);
    expect(find.text('ครั้งที่ 2'), findsOneWidget);
    expect(find.text('8 ชม. 0 นาที'), findsWidgets);
    expect(find.text('Admin Dashboard'), findsNothing);

    FlutterError.onError = originalOnError;
  });

  testWidgets('Employee Dashboard renders weekly work schedule and navigates past weeks',
      (WidgetTester tester) async {
    await initializeDateFormatting('th', null);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockApi = MockAttendanceApiService();
    const mockUser = UserModel(
      id: 2,
      empCode: '001',
      nameTh: 'พนักงาน ทดสอบ',
      nameEn: 'Test Employee',
      role: 'employee',
      departmentId: 1,
      departmentName: 'Chit Holding',
      position: 'Staff',
      email: 'emp001@chitholding.com',
      phone: '-',
      avatarUrl: '',
    );

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final currentMonday = today.subtract(Duration(days: today.weekday - 1));
    final prevWeekMonday = currentMonday.subtract(const Duration(days: 7));
    final prevWeekRecord = AttendanceRecord(
      id: 99,
      employeeId: 2,
      employeeName: 'พนักงาน ทดสอบ',
      departmentName: 'Chit Holding',
      date: prevWeekMonday,
      checkInTime: DateTime(prevWeekMonday.year, prevWeekMonday.month, prevWeekMonday.day, 16, 35),
      checkOutTime: DateTime(prevWeekMonday.year, prevWeekMonday.month, prevWeekMonday.day + 1, 0, 35),
      status: AttendanceStatus.normal,
      workHours: 8.0,
      workMinutes: 480,
      workDurationText: '8 ชม. 0 นาที',
      sessions: [
        AttendanceSession(
          round: 1,
          checkIn: DateTime(prevWeekMonday.year, prevWeekMonday.month, prevWeekMonday.day, 16, 35),
          checkOut: DateTime(prevWeekMonday.year, prevWeekMonday.month, prevWeekMonday.day + 1, 0, 35),
          workMinutes: 480,
          workDurationText: '8 ชม. 0 นาที',
        ),
      ],
    );

    final originalOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      if (details.exceptionAsString().contains('NetworkImageLoadException') ||
          details.exceptionAsString().contains('HTTP request failed')) {
        return;
      }
      originalOnError?.call(details);
    };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          wifiServiceProvider.overrideWithValue(MockWifiService()),
          attendanceApiProvider.overrideWithValue(mockApi),
          activeViewProvider.overrideWith((ref) => AppViewIds.employeeDashboard),
          authProvider.overrideWith(
            (ref) => AuthNotifier(
              mockApi,
              autoRestore: false,
              initialState: const AuthState(
                user: mockUser,
                token: 'mock-token-123',
                isLoading: false,
                isInitialized: true,
              ),
            ),
          ),
          attendanceProvider.overrideWith(
            (ref) => AttendanceNotifier(
              ref,
              mockApi,
              autoRefresh: false,
              initialState: AttendanceState(
                history: [prevWeekRecord],
              ),
            ),
          ),
        ],
        child: const WorktimeApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('ตารางเวลางานประจำสัปดาห์ (Work Schedule)'), findsOneWidget);

    final prevWeekBtn = find.byKey(const Key('btn-prev-week'));
    await tester.ensureVisible(prevWeekBtn);
    await tester.tap(prevWeekBtn);
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(const Key('btn-current-week')), findsOneWidget);
    expect(find.text('มาทำงาน 1 วัน'), findsOneWidget);
    expect(find.text('รวมเวลาสัปดาห์นี้ 8 ชม. 0 นาที'), findsOneWidget);
    expect(find.textContaining('ครั้งที่ 1: 16:35:00 – 00:35:00'), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn-current-week')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('btn-current-week')), findsNothing);

    FlutterError.onError = originalOnError;
  });

  testWidgets('Authenticated Admin renders web-parity shell and AdminDashboardScreen',
      (WidgetTester tester) async {
    await initializeDateFormatting('th', null);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final mockApi = MockAttendanceApiService();
    final mockAdminApi = MockAdminApiService();
    const mockAdmin = UserModel(
      id: 1,
      empCode: 'ADMIN-01',
      nameTh: 'ผู้ดูแลระบบ',
      nameEn: 'Administrator',
      role: 'admin',
      departmentId: 1,
      departmentName: 'Chit Holding',
      position: 'Administrator',
      email: 'admin@chitholding.com',
      phone: '-',
      avatarUrl: '',
    );

    final originalOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      if (details.exceptionAsString().contains('NetworkImageLoadException') ||
          details.exceptionAsString().contains('HTTP request failed')) {
        return;
      }
      originalOnError?.call(details);
    };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          wifiServiceProvider.overrideWithValue(MockWifiService()),
          attendanceApiProvider.overrideWithValue(mockApi),
          adminApiServiceProvider.overrideWithValue(mockAdminApi),
          authProvider.overrideWith(
            (ref) => AuthNotifier(
              mockApi,
              autoRestore: false,
              initialState: const AuthState(
                user: mockAdmin,
                token: 'mock-admin-token',
                isLoading: false,
                isInitialized: true,
              ),
            ),
          ),
        ],
        child: const WorktimeApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('ADMIN PORTAL'), findsNothing);
    expect(find.text('Admin Dashboard'), findsWidgets);
    expect(find.text('จัดการข้อมูลพนักงาน'), findsOneWidget);
    expect(find.text('จัดการเครือข่าย Wi-Fi'), findsOneWidget);
    expect(find.text('ลงเวลาเข้า–ออกงาน'), findsNothing);

    FlutterError.onError = originalOnError;
  });

  testWidgets('Cold unauthenticated startup never flashes ADMIN PORTAL before settling on LoginScreen',
      (WidgetTester tester) async {
    await initializeDateFormatting('th', null);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});
    AppConfigService.resetMemoryCacheForTest();

    final mockApi = MockAttendanceApiService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          wifiServiceProvider.overrideWithValue(MockWifiService()),
          attendanceApiProvider.overrideWithValue(mockApi),
        ],
        child: const WorktimeApp(),
      ),
    );

    // Frame 0 (/loading): zero ADMIN PORTAL, zero premature LoginScreen
    expect(find.text('ADMIN PORTAL'), findsNothing);
    expect(find.text('Admin Dashboard'), findsNothing);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // Settled on LoginScreen with zero ADMIN PORTAL flash
    expect(find.text('ADMIN PORTAL'), findsNothing);
    expect(find.text('เข้าสู่ระบบพนักงาน'), findsOneWidget);
  });

  testWidgets('Saved employee session restores saved view cleanly without flashing LoginScreen or ADMIN PORTAL',
      (WidgetTester tester) async {
    await initializeDateFormatting('th', null);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const savedEmp = UserModel(
      id: 2,
      empCode: '001',
      nameTh: 'พนักงาน ทดสอบ',
      nameEn: 'Test Employee',
      role: 'employee',
      departmentId: 1,
      departmentName: 'Chit Holding',
      position: 'Staff',
      email: 'emp001@chitholding.com',
      phone: '-',
      avatarUrl: '',
    );

    SharedPreferences.setMockInitialValues({
      'worktime_auth_token': 'persisted-emp-token',
      'worktime_auth_user': jsonEncode(savedEmp.toJson()),
      'worktime_active_view': AppViewIds.employeeDashboard,
    });
    AppConfigService.resetMemoryCacheForTest();

    final transientApi = TransientTimeoutMockApiService();
    final originalOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      if (details.exceptionAsString().contains('NetworkImageLoadException') ||
          details.exceptionAsString().contains('HTTP request failed')) {
        return;
      }
      originalOnError?.call(details);
    };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          wifiServiceProvider.overrideWithValue(MockWifiService()),
          attendanceApiProvider.overrideWithValue(transientApi),
        ],
        child: const WorktimeApp(),
      ),
    );

    // Frame 0 (/loading): neither LoginScreen nor ADMIN PORTAL renders
    expect(find.text('เข้าสู่ระบบพนักงาน'), findsNothing);
    expect(find.text('ADMIN PORTAL'), findsNothing);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // Restores directly to saved Employee Dashboard view, keeping session across transient timeout
    expect(find.text('เข้าสู่ระบบพนักงาน'), findsNothing);
    expect(find.text('ADMIN PORTAL'), findsNothing);
    expect(find.text('EMPLOYEE PORTAL'), findsNothing);
    expect(find.text('ตารางเวลางานประจำสัปดาห์ (Work Schedule)'), findsOneWidget);

    AppConfigService.resetMemoryCacheForTest();
    FlutterError.onError = originalOnError;
  });

  testWidgets('EmployeeDashboardScreen has zero overflows or exceptions across widths 1440, 1280, 1024, 768, 390 in Light & Dark themes',
      (WidgetTester tester) async {
    await initializeDateFormatting('th', null);
    final mockApi = MockAttendanceApiService();
    const mockUser = UserModel(
      id: 2,
      empCode: '001',
      nameTh: 'กฤษฎา วงษ์สุวรรณ (พนักงานทดสอบ)',
      nameEn: 'Test Employee',
      role: 'employee',
      departmentId: 1,
      departmentName: 'Chit Holding',
      position: 'Senior Operations Staff',
      email: 'emp001@chitholding.com',
      phone: '-',
      avatarUrl: '',
    );

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final richHistory = [
      AttendanceRecord(
        id: 101,
        employeeId: 2,
        employeeName: mockUser.nameTh,
        departmentName: '',
        date: today,
        checkInTime: DateTime(today.year, today.month, today.day, 16, 35),
        checkOutTime: DateTime(today.year, today.month, today.day + 1, 0, 35),
        status: AttendanceStatus.late,
        lateMinutes: 871,
        workHours: 8.0,
        workMinutes: 480,
        workDurationText: '8 ชม. 0 นาที',
        wifiSsid: 'chitholebrewing',
        sessions: [
          AttendanceSession(
            round: 1,
            checkIn: DateTime(today.year, today.month, today.day, 16, 35),
            checkOut: DateTime(today.year, today.month, today.day, 20, 35),
            workMinutes: 240,
            workDurationText: '4 ชม. 0 นาที',
          ),
          AttendanceSession(
            round: 2,
            checkIn: DateTime(today.year, today.month, today.day, 21, 0),
            checkOut: DateTime(today.year, today.month, today.day + 1, 1, 0),
            workMinutes: 240,
            workDurationText: '4 ชม. 0 นาที',
          ),
        ],
      ),
    ];

    final widths = [1440.0, 1280.0, 1024.0, 768.0, 390.0];
    final themes = [ThemeMode.light, ThemeMode.dark];
    final datasets = <String, List<AttendanceRecord>>{
      'rich_late_multiround': richHistory,
      'empty': const [],
    };

    for (final entry in datasets.entries) {
      for (final mode in themes) {
        for (final w in widths) {
          tester.view.physicalSize = Size(w, 900);
          tester.view.devicePixelRatio = 1.0;

          final List<FlutterErrorDetails> errors = [];
          final originalOnError = FlutterError.onError;
          FlutterError.onError = (FlutterErrorDetails details) {
            if (details.exceptionAsString().contains('NetworkImageLoadException') ||
                details.exceptionAsString().contains('HTTP request failed')) {
              return;
            }
            errors.add(details);
          };

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                wifiServiceProvider.overrideWithValue(MockWifiService()),
                attendanceApiProvider.overrideWithValue(mockApi),
                activeViewProvider.overrideWith((ref) => AppViewIds.employeeDashboard),
                themeProvider.overrideWith((ref) {
                  final n = ThemeNotifier();
                  n.setTheme(mode);
                  return n;
                }),
                authProvider.overrideWith(
                  (ref) => AuthNotifier(
                    mockApi,
                    autoRestore: false,
                    initialState: const AuthState(
                      user: mockUser,
                      token: 'mock-token-123',
                      isLoading: false,
                      isInitialized: true,
                    ),
                  ),
                ),
                attendanceProvider.overrideWith(
                  (ref) => AttendanceNotifier(
                    ref,
                    mockApi,
                    autoRefresh: false,
                    initialState: entry.value.isEmpty
                        ? const AttendanceState()
                        : AttendanceState(
                            hasCheckedIn: true,
                            hasCheckedOut: true,
                            todayStatus: AttendanceStatus.late,
                            todayWorkMinutes: 480,
                            todaySessions: entry.value.first.sessions,
                            history: entry.value,
                          ),
                  ),
                ),
              ],
              child: const WorktimeApp(),
            ),
          );
          await tester.pump(const Duration(milliseconds: 250));
          FlutterError.onError = originalOnError;

          expect(
            errors,
            isEmpty,
            reason:
                'Errors at dataset=${entry.key}, theme=$mode, width=$w: ${errors.map((e) => e.exceptionAsString()).join('\n')}',
          );
        }
      }
    }
    addTearDown(tester.view.resetPhysicalSize);
  });
}
