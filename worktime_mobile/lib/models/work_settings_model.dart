class WorkSettings {
  final String shiftStartTime;
  final String shiftEndTime;
  final String otStartTime;
  final int otStepMinutes;
  final int gracePeriodMinutes;
  final List<String> workDays;
  final bool requireWifiStrict;

  const WorkSettings({
    this.shiftStartTime = '16:30',
    this.shiftEndTime = '00:30',
    this.otStartTime = '00:30',
    this.otStepMinutes = 30,
    this.gracePeriodMinutes = 15,
    this.workDays = const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
    this.requireWifiStrict = true,
  });

  factory WorkSettings.defaults() => const WorkSettings();

  factory WorkSettings.fromJson(Map<String, dynamic> json) {
    final source = (json['settings'] is Map<String, dynamic>)
        ? json['settings'] as Map<String, dynamic>
        : (json['data'] is Map<String, dynamic>)
            ? json['data'] as Map<String, dynamic>
            : json;

    final rawDays = source['workDays'];
    final parsedDays = rawDays is List
        ? rawDays.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'];

    final parsedEnd = (source['shiftEndTime'] as String?)?.trim().isNotEmpty == true
        ? (source['shiftEndTime'] as String).trim()
        : '00:30';
    final parsedOtStart = (source['otStartTime'] as String?)?.trim().isNotEmpty == true
        ? (source['otStartTime'] as String).trim()
        : parsedEnd;
    final rawStep = (source['otStepMinutes'] as num?)?.toInt() ?? 30;
    return WorkSettings(
      shiftStartTime: (source['shiftStartTime'] as String?)?.trim().isNotEmpty == true
          ? (source['shiftStartTime'] as String).trim()
          : '16:30',
      shiftEndTime: parsedEnd,
      otStartTime: parsedOtStart,
      otStepMinutes: rawStep >= 15 ? rawStep : 30,
      gracePeriodMinutes: (source['gracePeriodMinutes'] as num?)?.toInt() ?? 15,
      workDays: parsedDays.isNotEmpty ? parsedDays : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
      requireWifiStrict: source['requireWifiStrict'] as bool? ?? true,
    );
  }

  /// Calculates the late threshold time (shiftStartTime + gracePeriodMinutes) as HH:mm
  String get lateThresholdTime {
    final parts = shiftStartTime.split(':');
    final startHour = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 9) : 9;
    final startMin = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    final totalMinutes = (startHour * 60) + startMin + gracePeriodMinutes;
    final h = (totalMinutes ~/ 60) % 24;
    final m = totalMinutes % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  int get shiftStartTotalMinutes {
    final parts = shiftStartTime.split(':');
    final startHour = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 9) : 9;
    final startMin = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    return (startHour * 60) + startMin;
  }

  int get shiftEndTotalMinutes {
    final parts = shiftEndTime.split(':');
    final endHour = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 18) : 18;
    final endMin = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    return (endHour * 60) + endMin;
  }

  bool get isOvernightShift => shiftEndTotalMinutes < shiftStartTotalMinutes;

  int get lateThresholdTotalMinutes {
    return shiftStartTotalMinutes + gracePeriodMinutes;
  }

  bool isWorkDay(String dayCode) {
    final normalized = dayCode.toLowerCase();
    return workDays.any((d) => d.toLowerCase() == normalized);
  }

  String get workDaysSummaryTh {
    final lower = workDays.map((d) => d.toLowerCase()).toSet();
    if (lower.length == 5 &&
        lower.containsAll({'mon', 'tue', 'wed', 'thu', 'fri'})) {
      return 'จันทร์ – ศุกร์';
    }
    if (lower.length == 6 &&
        lower.containsAll({'mon', 'tue', 'wed', 'thu', 'fri', 'sat'})) {
      return 'จันทร์ – เสาร์';
    }
    if (lower.length == 7) {
      return 'ทุกวัน';
    }
    const map = {
      'mon': 'จ.',
      'tue': 'อ.',
      'wed': 'พ.',
      'thu': 'พฤ.',
      'fri': 'ศ.',
      'sat': 'ส.',
      'sun': 'อา.',
    };
    final labels = workDays.map((d) => map[d.toLowerCase()] ?? d).toList();
    return labels.isEmpty ? 'จันทร์ – ศุกร์' : labels.join(', ');
  }
}
