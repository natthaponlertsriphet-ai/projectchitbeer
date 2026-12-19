import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../models/attendance_model.dart';
import '../../models/work_settings_model.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../routes/app_router.dart';
import '../widgets/app_card.dart';

class EmployeeDashboardScreen extends ConsumerStatefulWidget {
  const EmployeeDashboardScreen({super.key});

  @override
  ConsumerState<EmployeeDashboardScreen> createState() => _EmployeeDashboardScreenState();
}

class _EmployeeDashboardScreenState extends ConsumerState<EmployeeDashboardScreen> {
  int _scheduleWeekOffset = 0;
  late DateTime _selectedScheduleDate;

  static const List<String> _thaiMonthsShort = [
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

  static DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static String _formatYmd(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  static String _formatThaiShortDate(DateTime dt) =>
      '${dt.day} ${_thaiMonthsShort[dt.month - 1]}';

  static String _formatThaiWeekRange(DateTime monday) {
    final sunday = monday.add(const Duration(days: 6));
    final beYear = sunday.year + 543;
    return '${_formatThaiShortDate(monday)} – ${_formatThaiShortDate(sunday)} $beYear';
  }

  @override
  void initState() {
    super.initState();
    _selectedScheduleDate = _dateOnly(DateTime.now());
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    if (user == null) return const SizedBox.shrink();

    final p = context.palette;
    final attState = ref.watch(attendanceProvider);
    final workSettings = ref.watch(workSettingsProvider).valueOrNull ?? WorkSettings.defaults();
    final width = MediaQuery.sizeOf(context).width;
    final isCompactPhone = width <= 480;
    final isMobile = width <= AppColors.mobileBreakpoint;

    // KPI computations from attState.history
    final records = attState.history;
    final totalRecords = records.length;
    final lateCount = records.where((r) => r.status == AttendanceStatus.late).length;
    final normalCount = records.where((r) => r.status == AttendanceStatus.normal).length;
    final onTimeRate = totalRecords > 0 ? ((normalCount / totalRecords) * 100).round() : 100;
    final totalMinutes = records.fold<int>(0, (sum, r) => sum + r.cumulativeWorkMinutes);
    final recentRecords = records.take(8).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionHeader(
          title: 'ตารางเวลางาน & สรุปส่วนตัว',
          trailing: ElevatedButton.icon(
            onPressed: () {
              ref.read(activeViewProvider.notifier).state = AppViewIds.checkin;
            },
            icon: const Icon(Icons.access_time, size: 15),
            label: const Text('ไปที่หน้าลงเวลา'),
          ),
        ),

        // 4 KPI Cards (.stats-grid)
        _buildKpiGrid(
          context,
          isCompactPhone: isCompactPhone,
          isMobile: isMobile,
          cards: [
            AppStatCard(
              title: 'ข้อมูลพนักงาน',
              value: user.nameTh,
              valueFontSize: 19,
              trendText: '${user.empCode} • ${user.position}',
            ),
            AppStatCard(
              title: 'เข้างานตรงเวลา',
              value: '$onTimeRate%',
              valueColor: p.statusNormal,
              icon: Icons.check,
              iconColor: p.statusNormal,
              trendText: 'สัดส่วนการเข้างานตรงเวลา',
              trendTone: AppStatusTone.normal,
            ),
            AppStatCard(
              title: 'สถิติมาสาย',
              value: '$lateCount ครั้ง',
              valueColor: p.statusLate,
              icon: Icons.error_outline,
              iconColor: p.statusLate,
              trendText: 'รวมรายการมาสายทั้งหมด',
              trendTone: AppStatusTone.late,
            ),
            AppStatCard(
              title: 'เวลาทำงานสะสม',
              value: formatWorkDuration(workMinutes: totalMinutes),
              valueFontSize: 22,
              icon: Icons.access_time,
              trendText: 'คำนวณตามเวลาเข้า–ออกจริง',
            ),
          ],
        ),
        const SizedBox(height: 20),

        // Weekly Work Schedule & Past Attendance Checker Card
        _buildWeeklyScheduleCard(context, workSettings, attState),
        const SizedBox(height: 20),

        // Recent Personal Attendance Table
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    'ประวัติการลงเวลาล่าสุดของตนเอง',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.textPrimary),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      ref.read(activeViewProvider.notifier).state = AppViewIds.attendanceHistory;
                    },
                    child: const Text('ดูปฏิทินประวัติทั้งหมด →'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (recentRecords.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'ยังไม่มีประวัติการลงเวลา',
                    style: TextStyle(fontSize: 13, color: p.textMuted),
                    textAlign: TextAlign.center,
                  ),
                )
              else if (isMobile)
                ...recentRecords.map((r) => _buildMobileHistoryRow(context, r))
              else
                _buildDesktopHistoryTable(context, recentRecords),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildKpiGrid(
    BuildContext context, {
    required bool isCompactPhone,
    required bool isMobile,
    required List<Widget> cards,
  }) {
    if (isCompactPhone) {
      return Column(
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            cards[i],
            if (i < cards.length - 1) const SizedBox(height: 14),
          ],
        ],
      );
    }
    if (isMobile) {
      return Column(
        children: [
          Row(
            children: [
              Expanded(child: cards[0]),
              const SizedBox(width: 14),
              Expanded(child: cards[1]),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: cards[2]),
              const SizedBox(width: 14),
              Expanded(child: cards[3]),
            ],
          ),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          Expanded(child: cards[i]),
          if (i < cards.length - 1) const SizedBox(width: 14),
        ],
      ],
    );
  }

  Widget _buildWeeklyScheduleCard(
    BuildContext context,
    WorkSettings settings,
    AttendanceState attState,
  ) {
    final p = context.palette;
    const days = [
      ('Mon', 'จ.'),
      ('Tue', 'อ.'),
      ('Wed', 'พ.'),
      ('Thu', 'พฤ.'),
      ('Fri', 'ศ.'),
      ('Sat', 'ส.'),
      ('Sun', 'อา.'),
    ];

    final today = _dateOnly(DateTime.now());
    final currentMonday = today.subtract(Duration(days: today.weekday - 1));
    final weekMonday = currentMonday.add(Duration(days: _scheduleWeekOffset * 7));
    final weekDates = List<DateTime>.generate(7, (i) => weekMonday.add(Duration(days: i)));

    DateTime selectedDate = _selectedScheduleDate;
    if (selectedDate.isBefore(weekMonday) || selectedDate.isAfter(weekDates.last)) {
      selectedDate = _scheduleWeekOffset == 0 ? today : weekMonday;
    }

    final Map<String, AttendanceRecord> historyByDate = {};
    for (final rec in attState.history) {
      historyByDate[_formatYmd(rec.date)] = rec;
    }
    final todayKey = _formatYmd(today);
    if (!historyByDate.containsKey(todayKey) && attState.todaySessions.isNotEmpty) {
      historyByDate[todayKey] = AttendanceRecord(
        id: 0,
        employeeId: 0,
        employeeName: '',
        departmentName: '',
        date: today,
        checkInTime: attState.checkInTime,
        checkOutTime: attState.checkOutTime,
        status: attState.todayStatus,
        workHours: attState.todayHours,
        workMinutes: attState.todayWorkMinutes,
        workDurationText: attState.todayWorkDurationText,
        sessions: attState.todaySessions,
        hasOpenSession: attState.hasOpenSession,
        activeCheckIn: attState.activeCheckIn,
      );
    }

    int workedDays = 0;
    int lateDays = 0;
    int weekTotalMinutes = 0;
    for (final d in weekDates) {
      final rec = historyByDate[_formatYmd(d)];
      if (rec != null && rec.normalizedSessions.isNotEmpty) {
        workedDays++;
        if (rec.status == AttendanceStatus.late) lateDays++;
        weekTotalMinutes += rec.cumulativeWorkMinutes;
      }
    }

    final selectedKey = _formatYmd(selectedDate);
    final selectedRec = historyByDate[selectedKey];
    final selectedDayEntry = days[selectedDate.weekday - 1];
    final selectedIsWorkDay = settings.isWorkDay(selectedDayEntry.$1);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header + Week Nav
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.start,
            spacing: 12,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ตารางเวลางานประจำสัปดาห์ (Work Schedule)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'เวลาเข้างาน ${settings.shiftStartTime} – ${settings.shiftEndTime} น. • อนุโลมสาย ${settings.gracePeriodMinutes} นาที (สายหลัง ${settings.lateThresholdTime} น.)',
                    style: TextStyle(fontSize: 12, color: p.textMuted),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    height: 34,
                    child: OutlinedButton(
                      key: const Key('btn-prev-week'),
                      onPressed: () {
                        setState(() {
                          _scheduleWeekOffset -= 1;
                          _selectedScheduleDate = currentMonday.add(Duration(days: _scheduleWeekOffset * 7));
                        });
                      },
                      child: const Text('‹ สัปดาห์ก่อนหน้า', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                  Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.bgSubtle,
                      borderRadius: BorderRadius.circular(AppColors.radiusSm),
                      border: Border.all(color: p.borderSubtle),
                    ),
                    child: Text(
                      _formatThaiWeekRange(weekMonday),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (_scheduleWeekOffset != 0)
                    SizedBox(
                      height: 34,
                      child: OutlinedButton(
                        key: const Key('btn-current-week'),
                        onPressed: () {
                          setState(() {
                            _scheduleWeekOffset = 0;
                            _selectedScheduleDate = today;
                          });
                        },
                        child: const Text('สัปดาห์นี้', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  SizedBox(
                    height: 34,
                    child: OutlinedButton(
                      key: const Key('btn-next-week'),
                      onPressed: _scheduleWeekOffset < 0
                          ? () {
                              setState(() {
                                _scheduleWeekOffset += 1;
                                final newMonday = currentMonday.add(Duration(days: _scheduleWeekOffset * 7));
                                _selectedScheduleDate = _scheduleWeekOffset == 0 ? today : newMonday;
                              });
                            }
                          : null,
                      child: const Text('สัปดาห์ถัดไป ›', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 7-Day Responsive Grid (uses actual card width so tiles never cramp)
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 8.0;
              final gridCols = constraints.maxWidth >= 980
                  ? 7
                  : (constraints.maxWidth >= 560 ? 4 : 2);
              final itemWidth = (constraints.maxWidth - (spacing * (gridCols - 1))) / gridCols;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: List.generate(7, (idx) {
                  final entry = days[idx];
                  final dayDate = weekDates[idx];
                  final dayKey = _formatYmd(dayDate);
                  final rec = historyByDate[dayKey];
                  final hasAttendance = rec != null && rec.normalizedSessions.isNotEmpty;
                  final isWorkDay = settings.isWorkDay(entry.$1);
                  final isToday = dayKey == todayKey;
                  final isSelected = dayKey == selectedKey;
                  final isPast = dayDate.isBefore(today);

                  return SizedBox(
                    width: itemWidth,
                    child: InkWell(
                      key: Key('schedule-day-$dayKey'),
                      onTap: () => setState(() => _selectedScheduleDate = dayDate),
                      borderRadius: BorderRadius.circular(AppColors.radiusMd),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? p.bgSubtle
                              : (isWorkDay ? p.bgSurface : p.bgCanvas),
                          borderRadius: BorderRadius.circular(AppColors.radiusMd),
                          border: Border.all(
                            color: isSelected
                                ? (p.isDark ? p.chitGold : p.brandPrimary)
                                : (isToday
                                    ? p.statusNormal
                                    : (isWorkDay ? p.borderStrong : p.borderSubtle)),
                            width: isSelected ? 1.8 : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Text(
                                    '${entry.$2} ${_formatThaiShortDate(dayDate)}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: p.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (isToday)
                                  const AppStatusBadge(
                                    label: 'วันนี้',
                                    tone: AppStatusTone.normal,
                                    padding: EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                    fontSize: 9.5,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              isWorkDay
                                  ? '${settings.shiftStartTime}–${settings.shiftEndTime}'
                                  : 'วันหยุด',
                              style: TextStyle(
                                fontSize: 11,
                                color: p.textMuted,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.only(top: 6),
                              decoration: BoxDecoration(
                                border: Border(top: BorderSide(color: p.borderSubtle)),
                              ),
                              child: hasAttendance
                                  ? Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'เข้า ${rec.checkInTime != null ? DateFormat('HH:mm').format(rec.checkInTime!) : '--:--'} · ออก ${rec.hasOpenSession ? 'ทำงาน' : (rec.checkOutTime != null ? DateFormat('HH:mm').format(rec.checkOutTime!) : '--:--')}',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: p.textPrimary,
                                            fontFeatures: const [FontFeature.tabularFigures()],
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Wrap(
                                          spacing: 4,
                                          runSpacing: 2,
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              rec.formattedWorkDuration,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: p.statusNormalText,
                                                fontFeatures: const [FontFeature.tabularFigures()],
                                              ),
                                            ),
                                            if (rec.sessionCount > 1)
                                              AppRoundsChip(roundCount: rec.sessionCount),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        AppStatusBadge(
                                          label: rec.status == AttendanceStatus.late
                                              ? (rec.lateMinutes > 0
                                                  ? 'มาสาย ${formatLateDuration(rec.lateMinutes, compact: true)}'
                                                  : 'มาสาย')
                                              : 'ปกติ',
                                          tone: rec.status == AttendanceStatus.late
                                              ? AppStatusTone.late
                                              : AppStatusTone.normal,
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                          fontSize: 10,
                                        ),
                                      ],
                                    )
                                  : Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: p.bgSubtle,
                                        borderRadius: BorderRadius.circular(AppColors.radiusFull),
                                        border: Border.all(color: p.borderSubtle),
                                      ),
                                      child: Text(
                                        !isWorkDay
                                            ? 'OFF'
                                            : (isPast ? 'ไม่มีบันทึก' : 'กำหนดการ'),
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: p.textMuted,
                                        ),
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              );
            },
          ),
          const SizedBox(height: 14),

          // Weekly Summary Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: p.bgCanvas,
              borderRadius: BorderRadius.circular(AppColors.radiusMd),
              border: Border.all(color: p.borderSubtle),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    Text(
                      'มาทำงาน $workedDays วัน',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      'มาสาย $lateDays วัน',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      'รวมเวลาสัปดาห์นี้ ${formatWorkDuration(workMinutes: weekTotalMinutes)}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                OutlinedButton(
                  onPressed: () {
                    ref.read(activeViewProvider.notifier).state = AppViewIds.attendanceHistory;
                  },
                  child: const Text('ดูประวัติปฏิทินทั้งหมด →', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Selected Day Detail
          _buildSelectedDayDetail(
            context,
            selectedDate: selectedDate,
            today: today,
            dayShortLabel: selectedDayEntry.$2,
            isWorkDay: selectedIsWorkDay,
            settings: settings,
            record: selectedRec,
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedDayDetail(
    BuildContext context, {
    required DateTime selectedDate,
    required DateTime today,
    required String dayShortLabel,
    required bool isWorkDay,
    required WorkSettings settings,
    required AttendanceRecord? record,
  }) {
    final p = context.palette;
    final beYear = selectedDate.year + 543;
    final dateTitle = '$dayShortLabel ${_formatThaiShortDate(selectedDate)} $beYear';
    final isToday = _formatYmd(selectedDate) == _formatYmd(today);
    final isFuture = selectedDate.isAfter(today);
    final sessions = record?.normalizedSessions ?? const <AttendanceSession>[];
    final hasAttendance = sessions.isNotEmpty;

    String statusLabel;
    AppStatusTone tone;
    if (hasAttendance) {
      if (record!.status == AttendanceStatus.late) {
        final lateText = record.formattedLateDuration;
        statusLabel = lateText.isNotEmpty ? 'มาสาย $lateText' : 'มาสาย';
        tone = AppStatusTone.late;
      } else {
        statusLabel = 'ปกติ';
        tone = AppStatusTone.normal;
      }
    } else if (!isWorkDay) {
      statusLabel = 'วันหยุด';
      tone = AppStatusTone.neutral;
    } else if (isFuture) {
      statusLabel = 'กำหนดการ';
      tone = AppStatusTone.leave;
    } else {
      statusLabel = 'ไม่มีบันทึก';
      tone = AppStatusTone.neutral;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: p.bgSubtle,
        borderRadius: BorderRadius.circular(AppColors.radiusMd),
        border: Border.all(color: p.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isToday ? '$dateTitle (วันนี้)' : dateTitle,
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: p.textPrimary),
                  ),
                  Text(
                    isWorkDay
                        ? 'ตารางกะ: ${settings.shiftStartTime} – ${settings.shiftEndTime} น.'
                        : 'วันหยุดประจำสัปดาห์',
                    style: TextStyle(fontSize: 12, color: p.textMuted),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (sessions.length > 1) AppRoundsChip(roundCount: sessions.length),
                  AppStatusBadge(label: statusLabel, tone: tone),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (hasAttendance) ...[
            ...sessions.map((s) {
              final inStr = s.checkIn != null ? DateFormat('HH:mm:ss').format(s.checkIn!) : '--:--:--';
              final outStr = s.isOpen
                  ? 'กำลังทำงาน...'
                  : (s.checkOut != null ? DateFormat('HH:mm:ss').format(s.checkOut!) : '--:--:--');
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'ครั้งที่ ${s.round}: $inStr – $outStr',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: p.textPrimary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      s.formattedDuration,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              );
            }),
            Divider(color: p.borderSubtle, height: 14),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  'รวมเวลาทำงานวันนี้',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.textSecondary),
                ),
                Text(
                  record!.formattedWorkDuration,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.brandPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ] else
            Text(
              isFuture && isWorkDay
                  ? 'กำหนดการเข้างาน ${settings.shiftStartTime} – ${settings.shiftEndTime} น.'
                  : 'ไม่มีบันทึกการลงเวลาในวันนี้',
              style: TextStyle(fontSize: 12.5, color: p.textMuted),
            ),
        ],
      ),
    );
  }

  Widget _buildDesktopHistoryTable(BuildContext context, List<AttendanceRecord> records) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, constraints) {
        final tableWidth = math.max(constraints.maxWidth, 740.0);
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: tableWidth,
            child: Table(
              columnWidths: const {
                0: FlexColumnWidth(1.4),
                1: FlexColumnWidth(1.0),
                2: FlexColumnWidth(1.0),
                3: FlexColumnWidth(1.5),
                4: FlexColumnWidth(1.6),
                5: FlexColumnWidth(1.2),
              },
              children: [
                TableRow(
                  decoration: BoxDecoration(
                    color: p.bgCanvas,
                    border: Border(bottom: BorderSide(color: p.borderSubtle)),
                  ),
                  children: [
                    _th(context, 'วันที่'),
                    _th(context, 'เวลาเข้า'),
                    _th(context, 'เวลาออก'),
                    _th(context, 'รวมเวลาทำงาน'),
                    _th(context, 'สถานะ'),
                    _th(context, 'เครือข่าย Wi-Fi'),
                  ],
                ),
                ...records.map((r) {
                  final inStr = r.checkInTime != null ? DateFormat('HH:mm:ss').format(r.checkInTime!) : '--:--:--';
                  final outStr = r.hasOpenSession
                      ? 'กำลังทำงาน'
                      : (r.checkOutTime != null ? DateFormat('HH:mm:ss').format(r.checkOutTime!) : '--:--:--');
                  final dateStr = '${_formatThaiShortDate(r.date)} ${r.date.year + 543}';

                  return TableRow(
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: p.borderSubtle)),
                    ),
                    children: [
                      _td(context, dateStr),
                      _td(context, inStr),
                      _td(context, outStr),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Wrap(
                          spacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              r.formattedWorkDuration,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: p.textPrimary,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                            if (r.sessionCount > 1) AppRoundsChip(roundCount: r.sessionCount),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: AppStatusBadge(
                            label: r.status == AttendanceStatus.late && r.formattedLateDuration.isNotEmpty
                                ? 'มาสาย ${r.formattedLateDuration}'
                                : r.statusTextTh,
                            tone: r.status == AttendanceStatus.late
                                ? AppStatusTone.late
                                : AppStatusTone.normal,
                          ),
                        ),
                      ),
                      _td(context, r.wifiSsid ?? 'chitholebrewing'),
                    ],
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMobileHistoryRow(BuildContext context, AttendanceRecord r) {
    final p = context.palette;
    final inStr = r.checkInTime != null ? DateFormat('HH:mm').format(r.checkInTime!) : '--:--';
    final outStr = r.hasOpenSession
        ? 'กำลังทำงาน'
        : (r.checkOutTime != null ? DateFormat('HH:mm').format(r.checkOutTime!) : '--:--');
    final dateStr = '${_formatThaiShortDate(r.date)} ${r.date.year + 543}';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.bgCanvas,
        borderRadius: BorderRadius.circular(AppColors.radiusMd),
        border: Border.all(color: p.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(dateStr, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.textPrimary)),
              AppStatusBadge(
                label: r.status == AttendanceStatus.late && r.formattedLateDuration.isNotEmpty
                    ? 'มาสาย ${r.formattedLateDuration}'
                    : r.statusTextTh,
                tone: r.status == AttendanceStatus.late
                    ? AppStatusTone.late
                    : AppStatusTone.normal,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'เข้า $inStr – ออก $outStr',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: p.textSecondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                r.formattedWorkDuration,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _th(BuildContext context, String label) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: p.textMuted,
        ),
      ),
    );
  }

  Widget _td(BuildContext context, String text) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          color: p.textPrimary,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
