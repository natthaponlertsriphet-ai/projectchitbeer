import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/attendance_model.dart';
import '../models/work_settings_model.dart';
import '../services/admin_api_service.dart';
import 'auth_provider.dart';
import 'settings_provider.dart';

// -----------------------------------------------------------------------------
// Thai Date & Time Formatting Helpers (GMT+7 / Buddhist Era)
// -----------------------------------------------------------------------------
const List<String> kThaiMonths = [
  'มกราคม',
  'กุมภาพันธ์',
  'มีนาคม',
  'เมษายน',
  'พฤษภาคม',
  'มิถุนายน',
  'กรกฎาคม',
  'สิงหาคม',
  'กันยายน',
  'ตุลาคม',
  'พฤศจิกายน',
  'ธันวาคม',
];

const List<String> kThaiMonthsShort = [
  'ม.ค.',
  'ก.พ.',
  'มี.ค.',
  'เม.ย.',
  'พ.ค.',
  'มิ.ย.',
  'ก.ค.',
  'ส.ค.',
  'ก.ย.',
  'ต.ค.',
  'พ.ย.',
  'ธ.ค.',
];

DateTime nowBangkok() {
  return DateTime.now().toUtc().add(const Duration(hours: 7));
}

String todayIsoBangkok() {
  final now = nowBangkok();
  return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
}

String currentMonthIsoBangkok() {
  final now = nowBangkok();
  return '${now.year}-${now.month.toString().padLeft(2, '0')}';
}

String formatThaiDateLabel(String isoDate) {
  final parts = isoDate.split('-');
  if (parts.length != 3) return isoDate;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null || m < 1 || m > 12) return isoDate;
  return '$d ${kThaiMonths[m - 1]} ${y + 543}';
}

String formatThaiMonthLabel(String yearMonth) {
  final parts = yearMonth.split('-');
  if (parts.length != 2) return yearMonth;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (y == null || m == null || m < 1 || m > 12) return yearMonth;
  return '${kThaiMonths[m - 1]} ${y + 543}';
}

// -----------------------------------------------------------------------------
// Domain Models
// -----------------------------------------------------------------------------
class AdminEmployee {
  final int id;
  final String code;
  final String nameTh;
  final String nameEn;
  final int deptId;
  final String position;
  final String email;
  final String phone;
  final String status;
  final String joinDate;

  const AdminEmployee({
    required this.id,
    required this.code,
    required this.nameTh,
    required this.nameEn,
    required this.deptId,
    required this.position,
    required this.email,
    required this.phone,
    required this.status,
    required this.joinDate,
  });

  bool get isSuspended => status == 'suspended';

  factory AdminEmployee.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final id = rawId is num ? rawId.toInt() : int.tryParse('$rawId') ?? 0;
    final rawDept = json['deptId'] ?? json['departmentId'] ?? 1;
    final deptId = rawDept is num ? rawDept.toInt() : int.tryParse('$rawDept') ?? 1;
    return AdminEmployee(
      id: id,
      code: (json['code'] ?? json['empCode'] ?? '').toString(),
      nameTh: (json['nameTh'] ?? '').toString(),
      nameEn: (json['nameEn'] ?? '').toString(),
      deptId: deptId,
      position: (json['position'] ?? 'พนักงาน').toString(),
      email: (json['email'] ?? '').toString(),
      phone: (json['phone'] ?? '-').toString(),
      status: (json['status'] ?? 'active').toString(),
      joinDate: (json['joinDate'] ?? '').toString(),
    );
  }
}

class AdminAttendanceSession {
  final int round;
  final String checkIn;
  final String? checkOut;
  final int workMinutes;
  final String? workDurationText;

  const AdminAttendanceSession({
    required this.round,
    required this.checkIn,
    this.checkOut,
    this.workMinutes = 0,
    this.workDurationText,
  });

  bool get isOpen => checkIn.isNotEmpty && (checkOut == null || checkOut!.isEmpty);
  bool get isCompleted => checkIn.isNotEmpty && checkOut != null && checkOut!.isNotEmpty;

  factory AdminAttendanceSession.fromJson(Map<String, dynamic> json, int fallbackRound) {
    final rawRound = json['round'];
    final round = rawRound is num ? rawRound.toInt() : fallbackRound;
    final rawMins = json['workMinutes'] ?? json['work_minutes'] ?? 0;
    final mins = rawMins is num ? rawMins.toInt() : int.tryParse('$rawMins') ?? 0;
    return AdminAttendanceSession(
      round: round,
      checkIn: (json['checkIn'] ?? json['check_in'] ?? '').toString(),
      checkOut: json['checkOut']?.toString() ?? json['check_out']?.toString(),
      workMinutes: mins,
      workDurationText: json['workDurationText']?.toString(),
    );
  }
}

class AdminAttendanceRecord {
  final int id;
  final String date;
  final String empCode;
  final String checkIn;
  final String? checkOut;
  final String status; // normal | late | absent | leave
  final int lateMinutes;
  final String? lateDurationText;
  final int workMinutes;
  final double workHours;
  final String? workDurationText;
  final int otMinutes;
  final double otHours;
  final String? otDurationText;
  final String verifiedIp;
  final String wifiSsid;
  final List<AdminAttendanceSession> sessions;
  final bool hasOpenSession;

  const AdminAttendanceRecord({
    required this.id,
    required this.date,
    required this.empCode,
    required this.checkIn,
    this.checkOut,
    required this.status,
    this.lateMinutes = 0,
    this.lateDurationText,
    this.workMinutes = 0,
    this.workHours = 0,
    this.workDurationText,
    this.otMinutes = 0,
    this.otHours = 0,
    this.otDurationText,
    this.verifiedIp = '-',
    this.wifiSsid = '-',
    this.sessions = const [],
    this.hasOpenSession = false,
  });

  int get sessionCount => sessions.isNotEmpty ? sessions.length : (checkIn.isNotEmpty ? 1 : 0);

  String get firstCheckIn {
    if (sessions.isNotEmpty && sessions.first.checkIn.isNotEmpty) {
      return sessions.first.checkIn;
    }
    return checkIn;
  }

  String? get lastCompletedCheckOut {
    if (sessions.isNotEmpty) {
      for (var i = sessions.length - 1; i >= 0; i--) {
        if (sessions[i].isCompleted) return sessions[i].checkOut;
      }
      return null;
    }
    return (checkOut != null && checkOut!.isNotEmpty) ? checkOut : null;
  }

  String get formattedWorkDuration {
    if (workDurationText != null && workDurationText!.trim().isNotEmpty) {
      return workDurationText!.trim();
    }
    return formatWorkDuration(workMinutes: workMinutes, workHours: workHours);
  }

  String get formattedLateDuration {
    if (lateDurationText != null && lateDurationText!.trim().isNotEmpty) {
      return lateDurationText!.trim();
    }
    return formatLateDuration(lateMinutes);
  }

  String get formattedOtDuration {
    if (otDurationText != null && otDurationText!.trim().isNotEmpty && otDurationText!.trim() != '-') {
      return otDurationText!.trim();
    }
    return formatOtDuration(otMinutes);
  }

  factory AdminAttendanceRecord.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final id = rawId is num ? rawId.toInt() : int.tryParse('$rawId') ?? 0;
    final rawLate = json['lateMinutes'] ?? 0;
    final lateMins = rawLate is num ? rawLate.toInt() : int.tryParse('$rawLate') ?? 0;
    final rawWorkMins = json['workMinutes'] ?? 0;
    final workMins = rawWorkMins is num ? rawWorkMins.toInt() : int.tryParse('$rawWorkMins') ?? 0;
    final rawHours = json['workHours'] ?? 0;
    final workHrs = rawHours is num ? rawHours.toDouble() : double.tryParse('$rawHours') ?? 0.0;

    final rawSessions = json['sessions'];
    final parsedSessions = <AdminAttendanceSession>[];
    if (rawSessions is List) {
      for (var i = 0; i < rawSessions.length; i++) {
        final item = rawSessions[i];
        if (item is Map) {
          parsedSessions.add(
            AdminAttendanceSession.fromJson(Map<String, dynamic>.from(item), i + 1),
          );
        }
      }
    }

    final checkInStr = (json['checkIn'] ?? '').toString();
    final checkOutStr = json['checkOut']?.toString();
    final openFlag = json['hasOpenSession'] as bool? ??
        (parsedSessions.isNotEmpty
            ? parsedSessions.any((s) => s.isOpen)
            : (checkInStr.isNotEmpty && (checkOutStr == null || checkOutStr.isEmpty)));

    return AdminAttendanceRecord(
      id: id,
      date: (json['date'] ?? '').toString(),
      empCode: (json['empCode'] ?? '').toString(),
      checkIn: checkInStr,
      checkOut: checkOutStr,
      status: (json['status'] ?? 'normal').toString(),
      lateMinutes: lateMins,
      lateDurationText: json['lateDurationText']?.toString(),
      workMinutes: workMins > 0 ? workMins : (workHrs * 60).round(),
      workHours: workHrs,
      workDurationText: json['workDurationText']?.toString(),
      otMinutes: (json['otMinutes'] is num)
          ? (json['otMinutes'] as num).toInt()
          : (int.tryParse('${json['otMinutes'] ?? ''}') ?? 0),
      otHours: (json['otHours'] is num)
          ? (json['otHours'] as num).toDouble()
          : (double.tryParse('${json['otHours'] ?? ''}') ?? 0.0),
      otDurationText: json['otDurationText']?.toString(),
      verifiedIp: (json['verifiedIp'] ?? '-').toString(),
      wifiSsid: (json['wifiSsid'] ?? '-').toString(),
      sessions: parsedSessions,
      hasOpenSession: openFlag,
    );
  }
}

class AdminReportRow {
  final String empCode;
  final String nameTh;
  final int deptId;
  final int totalDays;
  final int normalDays;
  final int lateDays;
  final int totalSessions;
  final int totalLateMinutes;
  final String totalLateText;
  final int totalWorkMinutes;
  final String totalWorkText;
  final int totalOtMinutes;
  final String totalOtText;

  const AdminReportRow({
    required this.empCode,
    required this.nameTh,
    required this.deptId,
    required this.totalDays,
    required this.normalDays,
    required this.lateDays,
    required this.totalSessions,
    required this.totalLateMinutes,
    required this.totalLateText,
    required this.totalWorkMinutes,
    required this.totalWorkText,
    this.totalOtMinutes = 0,
    this.totalOtText = '-',
  });

  factory AdminReportRow.fromJson(Map<String, dynamic> json) {
    int toInt(dynamic v, [int fallback = 0]) =>
        v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? fallback;

    final totalLateMins = toInt(json['totalLateMinutes']);
    final totalWorkMins = toInt(json['totalWorkMinutes']);
    final rawLateText = json['totalLateText']?.toString().trim() ?? '';
    final rawWorkText = json['totalWorkText']?.toString().trim() ?? '';

    return AdminReportRow(
      empCode: (json['empCode'] ?? '').toString(),
      nameTh: (json['nameTh'] ?? json['empCode'] ?? '').toString(),
      deptId: toInt(json['deptId'], 1),
      totalDays: toInt(json['totalDays']),
      normalDays: toInt(json['normalDays']),
      lateDays: toInt(json['lateDays']),
      totalSessions: toInt(json['totalSessions']),
      totalLateMinutes: totalLateMins,
      totalLateText: rawLateText.isNotEmpty
          ? rawLateText
          : (totalLateMins > 0 ? formatLateDuration(totalLateMins) : '-'),
      totalWorkMinutes: totalWorkMins,
      totalWorkText: rawWorkText.isNotEmpty
          ? rawWorkText
          : formatWorkDuration(workMinutes: totalWorkMins),
    );
  }
}

class AdminWifiNetwork {
  final int id;
  final String ssid;
  final String bssid;
  final String subnet;
  final String publicIp;
  final String gateway;
  final String location;
  final bool isActive;
  final bool isPrimary;
  final bool isLockedOnly;

  const AdminWifiNetwork({
    required this.id,
    required this.ssid,
    required this.bssid,
    required this.subnet,
    this.publicIp = '',
    required this.gateway,
    required this.location,
    required this.isActive,
    required this.isPrimary,
    required this.isLockedOnly,
  });

  bool get isProtected =>
      isPrimary || isLockedOnly || ssid.toLowerCase() == 'chitholebrewing';

  AdminWifiNetwork copyWith({
    int? id,
    String? ssid,
    String? bssid,
    String? subnet,
    String? publicIp,
    String? gateway,
    String? location,
    bool? isActive,
    bool? isPrimary,
    bool? isLockedOnly,
  }) {
    return AdminWifiNetwork(
      id: id ?? this.id,
      ssid: ssid ?? this.ssid,
      bssid: bssid ?? this.bssid,
      subnet: subnet ?? this.subnet,
      publicIp: publicIp ?? this.publicIp,
      gateway: gateway ?? this.gateway,
      location: location ?? this.location,
      isActive: isActive ?? this.isActive,
      isPrimary: isPrimary ?? this.isPrimary,
      isLockedOnly: isLockedOnly ?? this.isLockedOnly,
    );
  }

  factory AdminWifiNetwork.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final id = rawId is num ? rawId.toInt() : int.tryParse('$rawId') ?? 0;
    return AdminWifiNetwork(
      id: id,
      ssid: (json['ssid'] ?? '').toString(),
      bssid: (json['bssid'] ?? '-').toString(),
      subnet: (json['subnet'] ?? '-').toString(),
      publicIp: (json['publicIp'] ?? '').toString(),
      gateway: (json['gateway'] ?? '-').toString(),
      location: (json['location'] ?? '-').toString(),
      isActive: json['isActive'] as bool? ?? true,
      isPrimary: json['isPrimary'] as bool? ?? false,
      isLockedOnly: json['isLockedOnly'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'ssid': ssid,
      'bssid': bssid,
      'subnet': subnet,
      if (publicIp.trim().isNotEmpty) 'publicIp': publicIp.trim(),
      'gateway': gateway,
      'location': location,
      'isActive': isActive,
      'isPrimary': isPrimary,
      if (isLockedOnly) 'isLockedOnly': true,
    };
  }
}

class AdminUserAccount {
  final int id;
  final String username;
  final String empCode;
  final String nameTh;
  final String nameEn;
  final String role; // admin | employee
  final int departmentId;
  final String departmentName;
  final String position;
  final String email;
  final String status; // active | suspended
  final String lastLogin;
  final String createdAt;

  const AdminUserAccount({
    required this.id,
    required this.username,
    required this.empCode,
    required this.nameTh,
    required this.nameEn,
    required this.role,
    required this.departmentId,
    required this.departmentName,
    required this.position,
    required this.email,
    required this.status,
    required this.lastLogin,
    required this.createdAt,
  });

  bool get isPrimaryAdmin => id == 1 || username.toLowerCase() == 'admin';
  bool get isSuspended => status == 'suspended';

  factory AdminUserAccount.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final id = rawId is num ? rawId.toInt() : int.tryParse('$rawId') ?? 0;
    final rawDept = json['departmentId'] ?? json['deptId'] ?? 1;
    final deptId = rawDept is num ? rawDept.toInt() : int.tryParse('$rawDept') ?? 1;
    return AdminUserAccount(
      id: id,
      username: (json['username'] ?? '').toString(),
      empCode: (json['empCode'] ?? '').toString(),
      nameTh: (json['nameTh'] ?? '').toString(),
      nameEn: (json['nameEn'] ?? '').toString(),
      role: (json['role'] ?? 'employee').toString(),
      departmentId: deptId,
      departmentName: (json['departmentName'] ?? '').toString(),
      position: (json['position'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      status: (json['status'] ?? 'active').toString(),
      lastLogin: (json['lastLogin'] ?? '-').toString(),
      createdAt: (json['createdAt'] ?? '').toString(),
    );
  }
}

// -----------------------------------------------------------------------------
// Service Provider
// -----------------------------------------------------------------------------
final adminApiServiceProvider = Provider<AdminApiService>((ref) {
  final token = ref.watch(authProvider.select((s) => s.token));
  return AdminApiService(tokenReader: () => token);
});

// -----------------------------------------------------------------------------
// Employees Provider
// -----------------------------------------------------------------------------
class AdminEmployeesNotifier
    extends StateNotifier<AsyncValue<List<AdminEmployee>>> {
  final AdminApiService _api;

  AdminEmployeesNotifier(this._api) : super(const AsyncValue.loading()) {
    refresh();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    try {
      final raw = await _api.fetchEmployees();
      final list = raw.map(AdminEmployee.fromJson).toList();
      if (mounted) state = AsyncValue.data(list);
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
    }
  }

  Future<void> addEmployee(Map<String, dynamic> payload) async {
    await _api.createEmployee(payload);
    await refresh();
  }

  Future<void> updateEmployee(int id, Map<String, dynamic> payload) async {
    await _api.updateEmployee(id, payload);
    await refresh();
  }

  Future<void> deleteEmployee(int id) async {
    await _api.deleteEmployee(id);
    await refresh();
  }
}

final adminEmployeesProvider = StateNotifierProvider<AdminEmployeesNotifier,
    AsyncValue<List<AdminEmployee>>>((ref) {
  final api = ref.watch(adminApiServiceProvider);
  return AdminEmployeesNotifier(api);
});

// -----------------------------------------------------------------------------
// Attendance Records Provider
// -----------------------------------------------------------------------------
class AdminAttendanceNotifier
    extends StateNotifier<AsyncValue<List<AdminAttendanceRecord>>> {
  final AdminApiService _api;

  AdminAttendanceNotifier(this._api) : super(const AsyncValue.loading()) {
    refresh();
  }

  Future<void> refresh({String? date, String? month}) async {
    state = const AsyncValue.loading();
    try {
      final raw = await _api.fetchAttendance(date: date, month: month);
      final list = raw.map(AdminAttendanceRecord.fromJson).toList();
      if (mounted) state = AsyncValue.data(list);
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
    }
  }
}

final adminAttendanceProvider = StateNotifierProvider<AdminAttendanceNotifier,
    AsyncValue<List<AdminAttendanceRecord>>>((ref) {
  final api = ref.watch(adminApiServiceProvider);
  return AdminAttendanceNotifier(api);
});

// -----------------------------------------------------------------------------
// Reports Summary Provider
// -----------------------------------------------------------------------------
class AdminReportsState {
  final String month; // YYYY-MM
  final AsyncValue<List<AdminReportRow>> summary;

  const AdminReportsState({
    required this.month,
    required this.summary,
  });

  AdminReportsState copyWith({
    String? month,
    AsyncValue<List<AdminReportRow>>? summary,
  }) {
    return AdminReportsState(
      month: month ?? this.month,
      summary: summary ?? this.summary,
    );
  }
}

class AdminReportsNotifier extends StateNotifier<AdminReportsState> {
  final AdminApiService _api;

  AdminReportsNotifier(this._api)
      : super(
          AdminReportsState(
            month: currentMonthIsoBangkok(),
            summary: const AsyncValue.loading(),
          ),
        ) {
    refresh();
  }

  Future<void> setMonth(String month) async {
    state = state.copyWith(month: month, summary: const AsyncValue.loading());
    await refresh(monthOverride: month);
  }

  Future<void> refresh({String? monthOverride}) async {
    final targetMonth = monthOverride ?? state.month;
    state = state.copyWith(
      month: targetMonth,
      summary: const AsyncValue.loading(),
    );
    try {
      final data = await _api.fetchReportsSummary(month: targetMonth);
      final rawSummary = data['summary'];
      final rows = rawSummary is List
          ? rawSummary
              .whereType<Map>()
              .map((e) => AdminReportRow.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : <AdminReportRow>[];
      if (mounted) {
        state = state.copyWith(summary: AsyncValue.data(rows));
      }
    } catch (e, st) {
      if (mounted) {
        state = state.copyWith(summary: AsyncValue.error(e, st));
      }
    }
  }
}

final adminReportsProvider =
    StateNotifierProvider<AdminReportsNotifier, AdminReportsState>((ref) {
  final api = ref.watch(adminApiServiceProvider);
  return AdminReportsNotifier(api);
});

// -----------------------------------------------------------------------------
// Wi-Fi Networks Provider
// -----------------------------------------------------------------------------
class AdminWifiNetworksNotifier
    extends StateNotifier<AsyncValue<List<AdminWifiNetwork>>> {
  final AdminApiService _api;

  AdminWifiNetworksNotifier(this._api) : super(const AsyncValue.loading()) {
    refresh();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    try {
      final raw = await _api.fetchWifiNetworks();
      final list = raw.map(AdminWifiNetwork.fromJson).toList();
      if (mounted) state = AsyncValue.data(list);
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
    }
  }

  Future<void> addNetwork({
    required String ssid,
    String subnet = '',
    String publicIp = '',
    String gateway = '-',
    String location = 'Wi-Fi สำรอง / สาขา',
  }) async {
    final List<AdminWifiNetwork> current = state.valueOrNull ??
        (await _api.fetchWifiNetworks())
            .map(AdminWifiNetwork.fromJson)
            .toList();
    final maxId = current.isEmpty
        ? 0
        : current.map((e) => e.id).reduce((a, b) => a > b ? a : b);
    final newId = maxId + 1;
    final next = [
      ...current,
      AdminWifiNetwork(
        id: newId,
        ssid: ssid.trim(),
        bssid: '-',
        subnet: subnet.trim().isEmpty ? '-' : subnet.trim(),
        publicIp: publicIp.trim(),
        gateway: gateway.trim().isEmpty ? '-' : gateway.trim(),
        location: location.trim().isEmpty ? 'Wi-Fi สำรอง / สาขา' : location.trim(),
        isActive: true,
        isPrimary: false,
        isLockedOnly: false,
      ),
    ];
    await _api.saveWifiNetworks(next.map((e) => e.toJson()).toList());
    await refresh();
  }

  Future<void> toggleActive(int id) async {
    final current = state.valueOrNull ?? [];
    final next = current
        .map((n) => n.id == id ? n.copyWith(isActive: !n.isActive) : n)
        .toList();
    await _api.saveWifiNetworks(next.map((e) => e.toJson()).toList());
    await refresh();
  }

  Future<void> deleteNetwork(int id) async {
    final current = state.valueOrNull ?? [];
    final next = current.where((n) => n.id != id).toList();
    await _api.saveWifiNetworks(next.map((e) => e.toJson()).toList());
    await refresh();
  }
}

final adminWifiNetworksProvider = StateNotifierProvider<
    AdminWifiNetworksNotifier, AsyncValue<List<AdminWifiNetwork>>>((ref) {
  final api = ref.watch(adminApiServiceProvider);
  return AdminWifiNetworksNotifier(api);
});

// -----------------------------------------------------------------------------
// Working Time Settings Provider
// -----------------------------------------------------------------------------
class AdminSettingsNotifier extends StateNotifier<AsyncValue<WorkSettings>> {
  final AdminApiService _api;
  final Ref _ref;

  AdminSettingsNotifier(this._api, this._ref)
      : super(const AsyncValue.loading()) {
    refresh();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    try {
      final raw = await _api.fetchSettings();
      if (mounted) state = AsyncValue.data(WorkSettings.fromJson(raw));
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
    }
  }

  Future<String> saveSettings({
    required String shiftStartTime,
    required String shiftEndTime,
    String? otStartTime,
    int? otStepMinutes,
    required int gracePeriodMinutes,
    required List<String> workDays,
    required bool requireWifiStrict,
  }) async {
    final res = await _api.saveSettings({
      'shiftStartTime': shiftStartTime,
      'shiftEndTime': shiftEndTime,
      if (otStartTime != null) 'otStartTime': otStartTime,
      if (otStepMinutes != null) 'otStepMinutes': otStepMinutes,
      'gracePeriodMinutes': gracePeriodMinutes,
      'workDays': workDays,
      'requireWifiStrict': requireWifiStrict,
    });
    final updated = WorkSettings.fromJson(res);
    if (mounted) state = AsyncValue.data(updated);
    _ref.invalidate(workSettingsProvider);
    return res['message']?.toString() ?? 'บันทึกการตั้งค่าเวลาทำงานสำเร็จ';
  }
}

final adminSettingsProvider =
    StateNotifierProvider<AdminSettingsNotifier, AsyncValue<WorkSettings>>(
        (ref) {
  final api = ref.watch(adminApiServiceProvider);
  return AdminSettingsNotifier(api, ref);
});

// -----------------------------------------------------------------------------
// User Accounts Provider
// -----------------------------------------------------------------------------
class AdminUsersNotifier
    extends StateNotifier<AsyncValue<List<AdminUserAccount>>> {
  final AdminApiService _api;

  AdminUsersNotifier(this._api) : super(const AsyncValue.loading()) {
    refresh();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    try {
      final raw = await _api.fetchUsers();
      final list = raw.map(AdminUserAccount.fromJson).toList();
      if (mounted) state = AsyncValue.data(list);
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
    }
  }

  Future<void> createUser(Map<String, dynamic> payload) async {
    await _api.createUser(payload);
    await refresh();
  }

  Future<void> updateUser(int id, Map<String, dynamic> payload) async {
    await _api.updateUser(id, payload);
    await refresh();
  }

  Future<void> deleteUser(int id) async {
    await _api.deleteUser(id);
    await refresh();
  }
}

final adminUsersProvider = StateNotifierProvider<AdminUsersNotifier,
    AsyncValue<List<AdminUserAccount>>>((ref) {
  final api = ref.watch(adminApiServiceProvider);
  return AdminUsersNotifier(api);
});
