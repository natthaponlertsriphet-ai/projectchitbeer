import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../models/attendance_model.dart';
import '../../providers/attendance_provider.dart';
import '../widgets/app_card.dart';
import '../widgets/date_range_picker_widget.dart';
import '../widgets/thai_calendar_widget.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  late DateRangeSelection _range;

  @override
  void initState() {
    super.initState();
    _range = DateRangeSelection.fromPreset('all');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final attState = ref.watch(attendanceProvider);
    final history = attState.history;

    // Build calendar markers from personal history
    final Map<String, CalendarDayMarker> markers = {};
    for (final rec in history) {
      final key = ThaiCalendarWidget.formatYmd(rec.date);
      final prev = markers[key];
      markers[key] = CalendarDayMarker(
        hasNormal: (prev?.hasNormal ?? false) || rec.status == AttendanceStatus.normal,
        hasLate: (prev?.hasLate ?? false) || rec.status == AttendanceStatus.late,
        count: (prev?.count ?? 0) + 1,
      );
    }

    final filteredHistory =
        history.where((r) => _range.matchesDateTime(r.date)).toList();

    final historyListCard = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: p.bgSubtle,
              borderRadius: BorderRadius.circular(AppColors.radiusSm),
              border: Border.all(color: p.borderSubtle),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    !_range.isAll
                        ? 'ประวัติการลงเวลาช่วงวันที่ ${_range.displayLabel} (${filteredHistory.length} รายการ)'
                        : 'บันทึกเวลาการทำงานย้อนหลังทั้งหมดของฉัน (${history.length} รายการ)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary),
                  ),
                ),
                if (!_range.isAll)
                  const AppStatusBadge(
                    label: 'กรองตามช่วงวันที่',
                    tone: AppStatusTone.normal,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (filteredHistory.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              decoration: BoxDecoration(
                color: p.bgCanvas,
                borderRadius: BorderRadius.circular(AppColors.radiusMd),
                border: Border.all(color: p.borderSubtle),
              ),
              child: Text(
                !_range.isAll
                    ? 'ไม่พบรายการลงเวลาในช่วงวันที่เลือก'
                    : 'ไม่พบข้อมูลประวัติการลงเวลา',
                style: TextStyle(fontSize: 13, color: p.textMuted),
                textAlign: TextAlign.center,
              ),
            )
          else
            ...filteredHistory.map((item) => _buildHistoryCard(context, item)),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionHeader(
          title: 'ประวัติการลงเวลาส่วนตัว (Attendance History)',
          trailing: OutlinedButton.icon(
            onPressed: () => ref.read(attendanceProvider.notifier).refreshHistory(),
            icon: const Icon(Icons.refresh, size: 15),
            label: const Text('รีเฟรชประวัติ'),
          ),
        ),
        DateRangeToolbar(
          selection: _range,
          markersByDate: markers,
          onChanged: (next) => setState(() => _range = next),
        ),
        const SizedBox(height: 16),
        historyListCard,
      ],
    );
  }

  Widget _buildHistoryCard(BuildContext context, AttendanceRecord item) {
    final p = context.palette;
    String dateStr;
    try {
      dateStr = DateFormat('EEE d MMM yyyy', 'th').format(item.date);
    } catch (_) {
      dateStr = DateFormat('EEE d MMM yyyy').format(item.date);
    }
    final inStr = item.checkInTime != null ? DateFormat('HH:mm').format(item.checkInTime!) : '--:--';
    final outStr = item.hasOpenSession
        ? 'กำลังทำงาน'
        : (item.checkOutTime != null ? DateFormat('HH:mm').format(item.checkOutTime!) : '--:--');
    final sessions = item.normalizedSessions;

    AppStatusTone tone;
    switch (item.status) {
      case AttendanceStatus.normal:
        tone = AppStatusTone.normal;
        break;
      case AttendanceStatus.late:
        tone = AppStatusTone.late;
        break;
      case AttendanceStatus.absent:
        tone = AppStatusTone.absent;
        break;
      case AttendanceStatus.onLeave:
      case AttendanceStatus.halfDay:
        tone = AppStatusTone.leave;
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.bgCanvas,
        borderRadius: BorderRadius.circular(AppColors.radiusMd),
        border: Border.all(color: p.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  dateStr,
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: p.textPrimary),
                ),
              ),
              Row(
                children: [
                  if (sessions.length > 1) ...[
                    AppRoundsChip(roundCount: sessions.length),
                    const SizedBox(width: 6),
                  ],
                  AppStatusBadge(
                    label: item.status == AttendanceStatus.late && item.formattedLateDuration.isNotEmpty
                        ? 'มาสาย ${item.formattedLateDuration}'
                        : item.statusTextTh,
                    tone: tone,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _timeBlock(context, 'เข้างาน', inStr, Icons.login, p.statusNormal),
              const SizedBox(width: 24),
              _timeBlock(context, 'ออกงาน', outStr, Icons.logout, p.statusLate),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('รวมเวลา', style: TextStyle(fontSize: 12, color: p.textMuted)),
                  Text(
                    item.formattedWorkDuration,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (sessions.length > 1) ...[
            const SizedBox(height: 10),
            Divider(color: p.borderSubtle, height: 1),
            const SizedBox(height: 10),
            ...sessions.map((s) {
              final sIn = s.checkIn != null ? DateFormat('HH:mm').format(s.checkIn!) : '--:--';
              final sOut = s.isOpen
                  ? 'กำลังทำงาน'
                  : (s.checkOut != null ? DateFormat('HH:mm').format(s.checkOut!) : '--:--');
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'ครั้งที่ ${s.round}: $sIn – $sOut',
                      style: TextStyle(
                        fontSize: 12,
                        color: p.textSecondary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      s.formattedDuration,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _timeBlock(BuildContext context, String label, String time, IconData icon, Color color) {
    final p = context.palette;
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 11, color: p.textMuted)),
            Text(
              time,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: p.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
