import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/attendance_model.dart';
import '../models/work_settings_model.dart';
import '../services/attendance_api_service.dart';
import 'auth_provider.dart';
import 'network_provider.dart';
import 'settings_provider.dart';

final attendanceApiProvider = Provider((ref) => AttendanceApiService());

class AttendanceState {
  final bool hasCheckedIn;
  final bool hasCheckedOut;
  final bool hasOpenSession;
  final DateTime? checkInTime;
  final DateTime? checkOutTime;
  final DateTime? activeCheckIn;
  final List<AttendanceSession> todaySessions;
  final AttendanceStatus todayStatus;
  final double todayHours;
  final int todayWorkMinutes;
  final String? todayWorkDurationText;
  final List<AttendanceRecord> history;
  final bool isLoading;
  final String? errorMessage;
  final String? successMessage;

  const AttendanceState({
    this.hasCheckedIn = false,
    this.hasCheckedOut = false,
    this.hasOpenSession = false,
    this.checkInTime,
    this.checkOutTime,
    this.activeCheckIn,
    this.todaySessions = const [],
    this.todayStatus = AttendanceStatus.normal,
    this.todayHours = 0.0,
    this.todayWorkMinutes = 0,
    this.todayWorkDurationText,
    this.history = const [],
    this.isLoading = false,
    this.errorMessage,
    this.successMessage,
  });

  int get sessionCount => todaySessions.length;
  int get nextRoundNumber => todaySessions.length + 1;

  AttendanceState copyWith({
    bool? hasCheckedIn,
    bool? hasCheckedOut,
    bool? hasOpenSession,
    DateTime? checkInTime,
    bool clearCheckIn = false,
    DateTime? checkOutTime,
    bool clearCheckOut = false,
    DateTime? activeCheckIn,
    bool clearActiveCheckIn = false,
    List<AttendanceSession>? todaySessions,
    AttendanceStatus? todayStatus,
    double? todayHours,
    int? todayWorkMinutes,
    String? todayWorkDurationText,
    bool clearTodayDurationText = false,
    List<AttendanceRecord>? history,
    bool? isLoading,
    String? errorMessage,
    String? successMessage,
  }) {
    return AttendanceState(
      hasCheckedIn: hasCheckedIn ?? this.hasCheckedIn,
      hasCheckedOut: hasCheckedOut ?? this.hasCheckedOut,
      hasOpenSession: hasOpenSession ?? this.hasOpenSession,
      checkInTime: clearCheckIn ? null : (checkInTime ?? this.checkInTime),
      checkOutTime: clearCheckOut ? null : (checkOutTime ?? this.checkOutTime),
      activeCheckIn: clearActiveCheckIn ? null : (activeCheckIn ?? this.activeCheckIn),
      todaySessions: todaySessions ?? this.todaySessions,
      todayStatus: todayStatus ?? this.todayStatus,
      todayHours: todayHours ?? this.todayHours,
      todayWorkMinutes: todayWorkMinutes ?? this.todayWorkMinutes,
      todayWorkDurationText: clearTodayDurationText
          ? null
          : (todayWorkDurationText ?? this.todayWorkDurationText),
      history: history ?? this.history,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      successMessage: successMessage,
    );
  }
}

final attendanceProvider = StateNotifierProvider<AttendanceNotifier, AttendanceState>((ref) {
  final api = ref.watch(attendanceApiProvider);
  final activeEmpCode = ref.watch(
    authProvider.select((s) => s.isAuthenticated ? s.user?.empCode : null),
  );
  return AttendanceNotifier(ref, api, activeEmpCode: activeEmpCode);
});

class AttendanceNotifier extends StateNotifier<AttendanceState> {
  final Ref _ref;
  final AttendanceApiService _api;

  AttendanceNotifier(
    this._ref,
    this._api, {
    String? activeEmpCode,
    AttendanceState? initialState,
    bool autoRefresh = true,
  }) : super(initialState ?? const AttendanceState()) {
    if (autoRefresh && activeEmpCode != null && activeEmpCode.isNotEmpty) {
      refreshHistory();
    }
  }

  static String _formatDateYmd(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Computes positive work minutes between check-in and check-out, supporting overnight shifts.
  static int computeWorkMinutes(DateTime checkIn, DateTime checkOut) {
    return computeSessionWorkMinutes(checkIn, checkOut);
  }

  /// Computes cumulative daily work minutes across all completed rounds.
  static int sumCompletedSessionMinutes(List<AttendanceSession> sessions) {
    return sessions
        .where((s) => s.isCompleted)
        .fold<int>(0, (sum, s) => sum + s.resolvedWorkMinutes);
  }

  AttendanceRecord _parseRecordFromMap(
    Map<String, dynamic> item, {
    required int employeeId,
    required String employeeName,
    required String departmentName,
    required DateTime fallbackDate,
  }) {
    final dateStr = item['date'] as String? ?? _formatDateYmd(fallbackDate);
    final date = DateTime.tryParse(dateStr) ?? fallbackDate;

    final List<AttendanceSession> sessions = [];
    if (item['sessions'] is List) {
      final rawSessions = item['sessions'] as List;
      for (var i = 0; i < rawSessions.length; i++) {
        if (rawSessions[i] is Map<String, dynamic>) {
          sessions.add(
            AttendanceSession.fromJson(
              rawSessions[i] as Map<String, dynamic>,
              date,
              fallbackRound: i + 1,
            ),
          );
        }
      }
    }

    final legacyIn = parseClockOnDate(date, item['checkIn'] as String?);
    final legacyOut = parseClockOnDate(date, item['checkOut'] as String?, afterTime: legacyIn);

    // Backward-compatible synthesis for legacy single-pair records without sessions[]
    if (sessions.isEmpty && legacyIn != null) {
      final legacyMins = (item['workMinutes'] as num?)?.toInt() ??
          (item['work_minutes'] as num?)?.toInt() ??
          (legacyOut != null ? computeSessionWorkMinutes(legacyIn, legacyOut) : 0);
      sessions.add(
        AttendanceSession(
          round: 1,
          checkIn: legacyIn,
          checkOut: legacyOut,
          workMinutes: legacyMins,
          workDurationText: item['workDurationText'] as String?,
          verifiedIp: item['verifiedIp'] as String?,
          wifiSsid: item['wifiSsid'] as String?,
        ),
      );
    }

    final hasOpen = (item['hasOpenSession'] as bool?) ??
        (sessions.isNotEmpty && sessions.last.isOpen);

    final firstIn = sessions.isNotEmpty ? sessions.first.checkIn : legacyIn;
    final lastCompletedOut = sessions.where((s) => s.isCompleted).isNotEmpty
        ? sessions.where((s) => s.isCompleted).last.checkOut
        : legacyOut;
    final activeIn = hasOpen
        ? (parseClockOnDate(date, item['activeCheckIn'] as String?) ??
            (sessions.isNotEmpty ? sessions.last.checkIn : firstIn))
        : null;

    final stStr = item['status'] as String? ?? 'normal';
    final st = stStr == 'late'
        ? AttendanceStatus.late
        : stStr == 'absent'
            ? AttendanceStatus.absent
            : (stStr == 'leave' || stStr == 'on_leave')
                ? AttendanceStatus.onLeave
                : AttendanceStatus.normal;

    final wHours = (item['workHours'] as num?)?.toDouble() ?? 0.0;
    int wMins = (item['workMinutes'] as num?)?.toInt() ??
        (item['work_minutes'] as num?)?.toInt() ??
        0;
    final sessionsSum = sumCompletedSessionMinutes(sessions);
    if (wMins <= 0 && sessionsSum > 0) {
      wMins = sessionsSum;
    }
    if (wMins <= 0 && wHours > 0) {
      wMins = (wHours * 60).round();
    }
    final wDurText = (item['workDurationText'] as String?) ??
        formatWorkDuration(workMinutes: wMins);

    final lateMins = (item['lateMinutes'] as num?)?.toInt() ??
        (item['late_minutes'] as num?)?.toInt() ??
        0;
    final lateDurText = (item['lateDurationText'] as String?) ??
        (item['late_duration_text'] as String?);

    return AttendanceRecord(
      id: (item['id'] as num?)?.toInt() ?? 0,
      employeeId: employeeId,
      employeeName: employeeName,
      departmentName: departmentName,
      date: date,
      checkInTime: firstIn,
      checkOutTime: hasOpen ? null : lastCompletedOut,
      status: st,
      lateMinutes: lateMins,
      lateDurationText: lateDurText,
      workHours: wHours > 0 ? wHours : double.parse((wMins / 60.0).toStringAsFixed(2)),
      workMinutes: wMins,
      workDurationText: wDurText,
      ipAddress: item['verifiedIp'] as String? ?? item['ip_address'] as String?,
      wifiSsid: item['wifiSsid'] as String? ?? 'chitholebrewing',
      sessions: sessions,
      hasOpenSession: hasOpen,
      activeCheckIn: activeIn,
    );
  }

  Future<void> refreshHistory() async {
    final authState = _ref.read(authProvider);
    final user = authState.user;
    if (!authState.isAuthenticated || user == null) {
      if (mounted) {
        state = const AttendanceState();
      }
      return;
    }

    final raw = await _api.fetchAttendance(empCode: user.empCode);
    if (!mounted) return;
    if (raw == null) {
      // Network/timeout error: preserve existing state instead of resetting to empty
      return;
    }

    // Use Bangkok (GMT+7) date to match server.mjs today/yesterday records accurately
    final nowBkk = DateTime.now().toUtc().add(const Duration(hours: 7));
    final todayStr = _formatDateYmd(nowBkk);
    final yesterdayStr = _formatDateYmd(nowBkk.subtract(const Duration(days: 1)));
    final targetEmpCode = user.empCode.trim().toLowerCase();

    AttendanceRecord? todayRecord;
    AttendanceRecord? yesterdayOpenRecord;

    final List<AttendanceRecord> parsed = [];
    for (final item in raw) {
      final empCode = (item['empCode'] as String? ?? '').trim().toLowerCase();
      if (empCode != targetEmpCode) continue;

      final record = _parseRecordFromMap(
        item,
        employeeId: user.id,
        employeeName: user.nameTh,
        departmentName: user.departmentName,
        fallbackDate: nowBkk,
      );
      parsed.add(record);

      final dateStr = (item['date'] as String? ?? _formatDateYmd(record.date)).trim();
      if (dateStr == todayStr) {
        todayRecord = record;
      } else if (dateStr == yesterdayStr && record.hasOpenSession) {
        yesterdayOpenRecord = record;
      }
    }

    final activeRecord = todayRecord ?? yesterdayOpenRecord;
    if (activeRecord != null) {
      final sessions = activeRecord.normalizedSessions;
      final hasOpen = activeRecord.hasOpenSession;
      final completedList = sessions.where((s) => s.isCompleted).toList();
      final lastOut = completedList.isNotEmpty ? completedList.last.checkOut : null;
      final totalMins = activeRecord.cumulativeWorkMinutes;

      state = state.copyWith(
        hasCheckedIn: sessions.isNotEmpty,
        hasCheckedOut: sessions.isNotEmpty && !hasOpen,
        hasOpenSession: hasOpen,
        checkInTime: activeRecord.checkInTime,
        clearCheckIn: activeRecord.checkInTime == null,
        checkOutTime: lastOut,
        clearCheckOut: lastOut == null,
        activeCheckIn: activeRecord.activeCheckIn,
        clearActiveCheckIn: !hasOpen || activeRecord.activeCheckIn == null,
        todaySessions: sessions,
        todayHours: double.parse((totalMins / 60.0).toStringAsFixed(2)),
        todayWorkMinutes: totalMins,
        todayWorkDurationText: formatWorkDuration(workMinutes: totalMins),
        todayStatus: activeRecord.status,
        history: parsed,
      );
    } else {
      state = state.copyWith(
        hasCheckedIn: false,
        hasCheckedOut: false,
        hasOpenSession: false,
        clearCheckIn: true,
        clearCheckOut: true,
        clearActiveCheckIn: true,
        todaySessions: const [],
        todayHours: 0.0,
        todayWorkMinutes: 0,
        clearTodayDurationText: true,
        todayStatus: AttendanceStatus.normal,
        history: parsed,
      );
    }
  }

  Future<bool> checkIn() async {
    final authState = _ref.read(authProvider);
    final user = authState.user;
    if (!authState.isAuthenticated || user == null) {
      state = state.copyWith(errorMessage: 'กรุณาเข้าสู่ระบบก่อนลงเวลา');
      return false;
    }

    if (state.hasOpenSession) {
      state = state.copyWith(
        errorMessage: 'คุณลงเวลาเข้างานรอบปัจจุบันไว้แล้ว กรุณาลงเวลาออกงานก่อนเริ่มรอบใหม่',
      );
      return false;
    }

    await _ref.read(networkProvider.notifier).refreshNetwork();
    final netState = _ref.read(networkProvider);

    // Fail-Closed Wi-Fi Security Check
    if (!netState.status.isAuthorizedWifi) {
      state = state.copyWith(
        errorMessage:
            'ไม่อนุญาตให้ลงเวลา: ต้องเชื่อมต่อ Wi-Fi บริษัทที่ได้รับอนุญาตเท่านั้น (ปัจจุบัน: ${netState.status.ssid})',
      );
      return false;
    }

    state = state.copyWith(isLoading: true, errorMessage: null, successMessage: null);

    final res = await _api.checkIn(
      empCode: user.empCode,
      employeeId: user.id,
      clientIp: netState.status.clientIp,
      ssid: netState.status.ssid,
    );

    if (res['unauthorized'] == true) {
      await _ref.read(authProvider.notifier).logout();
      return false;
    }

    if (res['success'] != true) {
      final errMsg = res['message'] as String? ?? 'ไม่สามารถลงเวลาเข้างานได้';
      // Re-sync today's attendance state from server (e.g. if server already has an open check-in)
      await refreshHistory();
      if (mounted) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: errMsg,
        );
      }
      return false;
    }

    final now = DateTime.now();
    final serverRecordMap = res['record'] is Map<String, dynamic>
        ? res['record'] as Map<String, dynamic>
        : null;
    final roundNum = (res['round'] as num?)?.toInt() ?? (state.todaySessions.length + 1);

    if (serverRecordMap != null) {
      final rec = _parseRecordFromMap(
        serverRecordMap,
        employeeId: user.id,
        employeeName: user.nameTh,
        departmentName: user.departmentName,
        fallbackDate: now,
      );
      final isLate = rec.status == AttendanceStatus.late;
      final totalMins = rec.cumulativeWorkMinutes;
      final lateSuffix = rec.formattedLateDuration.isNotEmpty
          ? 'มาสาย ${rec.formattedLateDuration}'
          : 'มาสาย';
      state = state.copyWith(
        isLoading: false,
        hasCheckedIn: true,
        hasCheckedOut: false,
        hasOpenSession: true,
        checkInTime: rec.checkInTime ?? now,
        activeCheckIn: rec.activeCheckIn ?? now,
        todaySessions: rec.normalizedSessions,
        todayHours: double.parse((totalMins / 60.0).toStringAsFixed(2)),
        todayWorkMinutes: totalMins,
        todayWorkDurationText: formatWorkDuration(workMinutes: totalMins),
        todayStatus: rec.status,
        successMessage: roundNum > 1
            ? 'บันทึกเวลาเข้างานรอบที่ $roundNum เรียบร้อย'
            : (isLate ? 'บันทึกเวลาเข้างานเรียบร้อย ($lateSuffix)' : 'บันทึกเวลาเข้างานเรียบร้อย (ตรงเวลา)'),
      );
    } else {
      final settings = _ref.read(workSettingsProvider).valueOrNull ?? WorkSettings.defaults();
      final nowTotalMinutes = (now.hour * 60) + now.minute;
      final isLate = roundNum == 1
          ? nowTotalMinutes > settings.lateThresholdTotalMinutes
          : state.todayStatus == AttendanceStatus.late;
      final updatedSessions = [
        ...state.todaySessions,
        AttendanceSession(
          round: roundNum,
          checkIn: now,
          wifiSsid: netState.status.ssid,
          verifiedIp: netState.status.clientIp,
        ),
      ];
      state = state.copyWith(
        isLoading: false,
        hasCheckedIn: true,
        hasCheckedOut: false,
        hasOpenSession: true,
        checkInTime: state.checkInTime ?? now,
        activeCheckIn: now,
        todaySessions: updatedSessions,
        todayStatus: isLate ? AttendanceStatus.late : AttendanceStatus.normal,
        successMessage: roundNum > 1
            ? 'บันทึกเวลาเข้างานรอบที่ $roundNum เรียบร้อย'
            : (isLate ? 'บันทึกเวลาเข้างานเรียบร้อย (มาสาย)' : 'บันทึกเวลาเข้างานเรียบร้อย (ตรงเวลา)'),
      );
    }

    await refreshHistory();
    return true;
  }

  Future<bool> checkOut() async {
    final authState = _ref.read(authProvider);
    final user = authState.user;
    if (!authState.isAuthenticated || user == null) {
      state = state.copyWith(errorMessage: 'กรุณาเข้าสู่ระบบก่อนลงเวลา');
      return false;
    }

    if (!state.hasOpenSession) {
      state = state.copyWith(
        errorMessage: 'ยังไม่ได้ลงเวลาเข้างานในรอบปัจจุบัน กรุณาลงเวลาเข้างานก่อน',
      );
      return false;
    }

    await _ref.read(networkProvider.notifier).refreshNetwork();
    final netState = _ref.read(networkProvider);

    // Fail-Closed Wi-Fi Security Check
    if (!netState.status.isAuthorizedWifi) {
      state = state.copyWith(
        errorMessage:
            'ไม่อนุญาตให้ลงเวลา: ต้องเชื่อมต่อ Wi-Fi บริษัทที่ได้รับอนุญาตเท่านั้น (ปัจจุบัน: ${netState.status.ssid})',
      );
      return false;
    }

    state = state.copyWith(isLoading: true, errorMessage: null, successMessage: null);

    final res = await _api.checkOut(
      empCode: user.empCode,
      employeeId: user.id,
      clientIp: netState.status.clientIp,
      ssid: netState.status.ssid,
    );

    if (res['unauthorized'] == true) {
      await _ref.read(authProvider.notifier).logout();
      return false;
    }

    if (res['success'] != true) {
      final errMsg = res['message'] as String? ?? 'ไม่สามารถลงเวลาออกงานได้';
      // Re-sync today's attendance state from server so button never stays out of sync
      await refreshHistory();
      if (mounted) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: errMsg,
        );
      }
      return false;
    }

    final now = DateTime.now();
    final serverRecordMap = res['record'] is Map<String, dynamic>
        ? res['record'] as Map<String, dynamic>
        : null;
    final roundNum = (res['round'] as num?)?.toInt() ?? state.todaySessions.length;

    if (serverRecordMap != null) {
      final rec = _parseRecordFromMap(
        serverRecordMap,
        employeeId: user.id,
        employeeName: user.nameTh,
        departmentName: user.departmentName,
        fallbackDate: now,
      );
      final totalMins = rec.cumulativeWorkMinutes;
      final durationText = formatWorkDuration(workMinutes: totalMins);
      state = state.copyWith(
        isLoading: false,
        hasCheckedIn: true,
        hasCheckedOut: true,
        hasOpenSession: false,
        checkOutTime: rec.checkOutTime ?? now,
        clearActiveCheckIn: true,
        todaySessions: rec.normalizedSessions,
        todayHours: double.parse((totalMins / 60.0).toStringAsFixed(2)),
        todayWorkMinutes: totalMins,
        todayWorkDurationText: durationText,
        successMessage: 'บันทึกเวลาออกงานรอบที่ $roundNum เรียบร้อย (รวมวันนี้ $durationText)',
      );
    } else {
      final openStart = state.activeCheckIn ?? state.checkInTime ?? now;
      final sessionMins = computeWorkMinutes(openStart, now);
      final updatedSessions = state.todaySessions.map((s) {
        if (s.isOpen) {
          return AttendanceSession(
            round: s.round,
            checkIn: s.checkIn,
            checkOut: now,
            workMinutes: sessionMins,
            workDurationText: formatWorkDuration(workMinutes: sessionMins),
            verifiedIp: netState.status.clientIp,
            wifiSsid: netState.status.ssid,
          );
        }
        return s;
      }).toList();
      final totalMins = sumCompletedSessionMinutes(updatedSessions);
      final durationText = formatWorkDuration(workMinutes: totalMins);

      state = state.copyWith(
        isLoading: false,
        hasCheckedIn: true,
        hasCheckedOut: true,
        hasOpenSession: false,
        checkOutTime: now,
        clearActiveCheckIn: true,
        todaySessions: updatedSessions,
        todayHours: double.parse((totalMins / 60.0).toStringAsFixed(2)),
        todayWorkMinutes: totalMins,
        todayWorkDurationText: durationText,
        successMessage: 'บันทึกเวลาออกงานรอบที่ $roundNum เรียบร้อย (รวมวันนี้ $durationText)',
      );
    }

    await refreshHistory();
    return true;
  }

  void clearMessages() {
    state = state.copyWith(errorMessage: null, successMessage: null);
  }
}
