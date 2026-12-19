enum AttendanceStatus { normal, late, absent, onLeave, halfDay }

/// Formats work duration cleanly as "X ชม. Y นาที"
String formatWorkDuration({int? workMinutes, double? workHours}) {
  int totalMinutes = 0;
  if (workMinutes != null && workMinutes > 0) {
    totalMinutes = workMinutes;
  } else if (workHours != null && workHours > 0) {
    totalMinutes = (workHours * 60).round();
  }
  if (totalMinutes < 0) totalMinutes = 0;
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  return '$hours ชม. $minutes นาที';
}

/// Formats late duration cleanly without raw minutes >= 60:
/// - <= 0 -> ""
/// - < 60 -> "15 นาที" (compact: "15 น.")
/// - >= 60 -> "1 ชม." or "14 ชม. 31 นาที" (compact: "14 ชม. 31 น.")
String formatLateDuration(int minutes, {bool compact = false}) {
  if (minutes <= 0) return '';
  if (minutes < 60) {
    return compact ? '$minutes น.' : '$minutes นาที';
  }
  final hours = minutes ~/ 60;
  final rem = minutes % 60;
  if (rem == 0) {
    return '$hours ชม.';
  }
  return compact ? '$hours ชม. $rem น.' : '$hours ชม. $rem นาที';
}

/// Formats Overtime (OT) duration cleanly in 30-min / 1-hr increments:
/// 0 -> "-", 30 -> "30 นาที", 60 -> "1 ชม.", 90 -> "1 ชม. 30 นาที"
String formatOtDuration(int minutes) {
  if (minutes <= 0) return '-';
  final hours = minutes ~/ 60;
  final rem = minutes % 60;
  if (hours == 0) return '$rem นาที';
  return rem == 0 ? '$hours ชม.' : '$hours ชม. $rem นาที';
}

/// Computes positive work minutes between check-in and check-out, supporting overnight shifts.
int computeSessionWorkMinutes(DateTime checkIn, DateTime checkOut) {
  var diff = checkOut.difference(checkIn).inMinutes;
  if (diff < 0) {
    diff += 24 * 60;
  }
  return diff < 0 ? 0 : diff;
}

/// Parses an "HH:mm" or "HH:mm:ss" clock string on [baseDate], wrapping +1 day if before [afterTime].
DateTime? parseClockOnDate(DateTime baseDate, String? clockStr, {DateTime? afterTime}) {
  if (clockStr == null || !clockStr.contains(':')) return null;
  final parts = clockStr.split(':').map((e) => int.tryParse(e.trim()) ?? 0).toList();
  if (parts.length < 2) return null;
  var dt = DateTime(
    baseDate.year,
    baseDate.month,
    baseDate.day,
    parts[0],
    parts[1],
    parts.length > 2 ? parts[2] : 0,
  );
  if (afterTime != null && dt.isBefore(afterTime)) {
    dt = dt.add(const Duration(days: 1));
  }
  return dt;
}

class AttendanceSession {
  final int round;
  final DateTime? checkIn;
  final DateTime? checkOut;
  final int workMinutes;
  final String? workDurationText;
  final String? verifiedIp;
  final String? wifiSsid;

  const AttendanceSession({
    required this.round,
    this.checkIn,
    this.checkOut,
    this.workMinutes = 0,
    this.workDurationText,
    this.verifiedIp,
    this.wifiSsid,
  });

  bool get isOpen => checkIn != null && checkOut == null;
  bool get isCompleted => checkIn != null && checkOut != null;

  int get resolvedWorkMinutes {
    if (workMinutes > 0) return workMinutes;
    if (checkIn != null && checkOut != null) {
      return computeSessionWorkMinutes(checkIn!, checkOut!);
    }
    return 0;
  }

  String get formattedDuration {
    if (workDurationText != null && workDurationText!.trim().isNotEmpty && isCompleted) {
      return workDurationText!.trim();
    }
    return formatWorkDuration(workMinutes: resolvedWorkMinutes);
  }

  factory AttendanceSession.fromJson(
    Map<String, dynamic> json,
    DateTime baseDate, {
    int fallbackRound = 1,
  }) {
    final cIn = parseClockOnDate(
          baseDate,
          json['checkIn'] as String? ?? json['check_in'] as String?,
        ) ??
        DateTime.tryParse(json['checkIn'] as String? ?? '');

    final outDateStr = json['checkOutDate'] as String?;
    final outBaseDate = (outDateStr != null && outDateStr.isNotEmpty)
        ? (DateTime.tryParse(outDateStr) ?? baseDate)
        : baseDate;
    final cOut = parseClockOnDate(
          outBaseDate,
          json['checkOut'] as String? ?? json['check_out'] as String?,
          afterTime: cIn,
        ) ??
        DateTime.tryParse(json['checkOut'] as String? ?? '');

    int mins = (json['workMinutes'] as num?)?.toInt() ??
        (json['work_minutes'] as num?)?.toInt() ??
        0;
    if (mins <= 0 && cIn != null && cOut != null) {
      mins = computeSessionWorkMinutes(cIn, cOut);
    }

    return AttendanceSession(
      round: (json['round'] as num?)?.toInt() ?? fallbackRound,
      checkIn: cIn,
      checkOut: cOut,
      workMinutes: mins,
      workDurationText: json['workDurationText'] as String? ??
          json['work_duration_text'] as String?,
      verifiedIp: json['verifiedIp'] as String? ?? json['ip_address'] as String?,
      wifiSsid: json['wifiSsid'] as String? ?? json['wifi_ssid'] as String?,
    );
  }
}

class AttendanceRecord {
  final int id;
  final int employeeId;
  final String employeeName;
  final String departmentName;
  final DateTime date;
  final DateTime? checkInTime;
  final DateTime? checkOutTime;
  final AttendanceStatus status;
  final int lateMinutes;
  final String? lateDurationText;
  final double workHours;
  final int workMinutes;
  final String? workDurationText;
  final int otMinutes;
  final double otHours;
  final String? otDurationText;
  final String? ipAddress;
  final String? wifiSsid;
  final bool isVerifiedWifi;
  final List<AttendanceSession> sessions;
  final bool hasOpenSession;
  final DateTime? activeCheckIn;

  const AttendanceRecord({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.departmentName,
    required this.date,
    this.checkInTime,
    this.checkOutTime,
    required this.status,
    this.lateMinutes = 0,
    this.lateDurationText,
    this.workHours = 0.0,
    this.workMinutes = 0,
    this.workDurationText,
    this.otMinutes = 0,
    this.otHours = 0.0,
    this.otDurationText,
    this.ipAddress,
    this.wifiSsid,
    this.isVerifiedWifi = true,
    this.sessions = const [],
    this.hasOpenSession = false,
    this.activeCheckIn,
  });

  /// Returns explicit multi-session rounds, or synthesizes Round 1 for legacy records.
  List<AttendanceSession> get normalizedSessions {
    if (sessions.isNotEmpty) return sessions;
    if (checkInTime != null) {
      final mins = workMinutes > 0
          ? workMinutes
          : (checkOutTime != null
              ? computeSessionWorkMinutes(checkInTime!, checkOutTime!)
              : 0);
      return [
        AttendanceSession(
          round: 1,
          checkIn: checkInTime,
          checkOut: checkOutTime,
          workMinutes: mins,
          workDurationText: workDurationText,
          verifiedIp: ipAddress,
          wifiSsid: wifiSsid,
        ),
      ];
    }
    return const [];
  }

  int get sessionCount => normalizedSessions.length;

  /// Cumulative work minutes across all completed rounds for this day.
  int get cumulativeWorkMinutes {
    if (sessions.isNotEmpty) {
      final sumCompleted = sessions
          .where((s) => s.isCompleted)
          .fold<int>(0, (sum, s) => sum + s.resolvedWorkMinutes);
      if (sumCompleted > 0) return sumCompleted;
    }
    if (workMinutes > 0) return workMinutes;
    if (checkInTime != null && checkOutTime != null) {
      return computeSessionWorkMinutes(checkInTime!, checkOutTime!);
    }
    if (workHours > 0) return (workHours * 60).round();
    return 0;
  }

  String get formattedWorkDuration {
    if (workDurationText != null && workDurationText!.trim().isNotEmpty) {
      return workDurationText!.trim();
    }
    return formatWorkDuration(workMinutes: cumulativeWorkMinutes);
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

  String get statusTextTh {
    switch (status) {
      case AttendanceStatus.normal:
        return 'ปกติ';
      case AttendanceStatus.late:
        return 'มาสาย';
      case AttendanceStatus.absent:
        return 'ขาดงาน';
      case AttendanceStatus.onLeave:
        return 'ลางาน';
      case AttendanceStatus.halfDay:
        return 'ครึ่งวัน';
    }
  }

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) {
    AttendanceStatus parseStatus(String? val) {
      switch (val) {
        case 'late':
          return AttendanceStatus.late;
        case 'absent':
          return AttendanceStatus.absent;
        case 'leave':
        case 'on_leave':
          return AttendanceStatus.onLeave;
        default:
          return AttendanceStatus.normal;
      }
    }

    final parsedDate = DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now();

    final List<AttendanceSession> parsedSessions = [];
    if (json['sessions'] is List) {
      final rawList = json['sessions'] as List;
      for (var i = 0; i < rawList.length; i++) {
        if (rawList[i] is Map<String, dynamic>) {
          parsedSessions.add(
            AttendanceSession.fromJson(
              rawList[i] as Map<String, dynamic>,
              parsedDate,
              fallbackRound: i + 1,
            ),
          );
        }
      }
    }

    final cIn = parsedSessions.isNotEmpty
        ? parsedSessions.first.checkIn
        : (parseClockOnDate(parsedDate, json['checkIn'] as String?) ??
            (json['check_in_time'] != null
                ? DateTime.tryParse(json['check_in_time'] as String)
                : null));

    final hasOpen = (json['hasOpenSession'] as bool?) ??
        (parsedSessions.isNotEmpty
            ? parsedSessions.last.isOpen
            : (cIn != null &&
                json['checkOut'] == null &&
                json['check_out_time'] == null));

    final cOut = hasOpen
        ? null
        : (parsedSessions.isNotEmpty
            ? parsedSessions.last.checkOut
            : (parseClockOnDate(parsedDate, json['checkOut'] as String?, afterTime: cIn) ??
                (json['check_out_time'] != null
                    ? DateTime.tryParse(json['check_out_time'] as String)
                    : null)));

    final activeIn = hasOpen
        ? (parseClockOnDate(parsedDate, json['activeCheckIn'] as String?) ??
            (parsedSessions.isNotEmpty ? parsedSessions.last.checkIn : cIn))
        : null;

    int totalMins = (json['work_minutes'] as num?)?.toInt() ??
        (json['workMinutes'] as num?)?.toInt() ??
        0;
    if (totalMins <= 0 && parsedSessions.isNotEmpty) {
      totalMins = parsedSessions
          .where((s) => s.isCompleted)
          .fold<int>(0, (sum, s) => sum + s.resolvedWorkMinutes);
    }

    return AttendanceRecord(
      id: (json['id'] as num?)?.toInt() ?? 0,
      employeeId: (json['employee_id'] as num?)?.toInt() ?? 1,
      employeeName: json['employee_name'] as String? ?? '',
      departmentName: json['department_name'] as String? ?? '',
      date: parsedDate,
      checkInTime: cIn,
      checkOutTime: cOut,
      status: parseStatus(json['status'] as String?),
      lateMinutes: (json['lateMinutes'] as num?)?.toInt() ??
          (json['late_minutes'] as num?)?.toInt() ??
          0,
      lateDurationText: json['lateDurationText'] as String? ??
          json['late_duration_text'] as String?,
      workHours: (json['work_hours'] as num?)?.toDouble() ??
          (json['workHours'] as num?)?.toDouble() ??
          (totalMins / 60.0),
      workMinutes: totalMins,
      workDurationText: json['work_duration_text'] as String? ??
          json['workDurationText'] as String?,
      otMinutes: (json['otMinutes'] as num?)?.toInt() ?? 0,
      otHours: (json['otHours'] as num?)?.toDouble() ??
          (((json['otMinutes'] as num?)?.toInt() ?? 0) / 60.0),
      otDurationText: json['otDurationText'] as String?,
      ipAddress: json['verifiedIp'] as String? ?? json['ip_address'] as String?,
      wifiSsid: json['wifiSsid'] as String? ?? json['wifi_ssid'] as String?,
      isVerifiedWifi: json['is_verified_wifi'] as bool? ?? true,
      sessions: parsedSessions,
      hasOpenSession: hasOpen,
      activeCheckIn: activeIn,
    );
  }
}
