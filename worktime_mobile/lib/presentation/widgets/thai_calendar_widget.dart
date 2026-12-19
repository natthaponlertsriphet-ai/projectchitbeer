import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import 'app_card.dart';

class CalendarDayMarker {
  final bool hasNormal;
  final bool hasLate;
  final int count;

  const CalendarDayMarker({
    this.hasNormal = false,
    this.hasLate = false,
    this.count = 0,
  });
}

/// Interactive Thai Buddhist-era Monthly Calendar matching `.calendar-card` in `css/worktime.css`.
/// Used by both Employee `#view-attendance-history` and Admin `#view-attendance-records`.
class ThaiCalendarWidget extends StatelessWidget {
  final int year;
  final int month;
  final DateTime? selectedDate;
  final Map<String, CalendarDayMarker> markersByDate;
  final bool showCountPills;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;
  final VoidCallback onToday;
  final ValueChanged<DateTime> onSelectDate;

  const ThaiCalendarWidget({
    super.key,
    required this.year,
    required this.month,
    required this.selectedDate,
    required this.markersByDate,
    this.showCountPills = false,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.onToday,
    required this.onSelectDate,
  });

  static const List<String> _thaiMonthsFull = [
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

  static const List<String> _weekdays = ['อา', 'จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส'];

  static String formatYmd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final firstDay = DateTime(year, month, 1);
    final daysInMonth = DateTime(year, month + 1, 0).day;
    // Dart weekday: Mon=1..Sun=7 -> Sunday=0..Saturday=6
    final leadingEmpty = firstDay.weekday % 7;
    final totalCells = leadingEmpty + daysInMonth;
    final rowCount = (totalCells / 7).ceil();
    final now = DateTime.now();
    final todayKey = formatYmd(now);
    final selectedKey = selectedDate != null ? formatYmd(selectedDate!) : null;
    final beYear = year + 543;
    final monthLabel = '${_thaiMonthsFull[month - 1]} $beYear';

    return AppCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: Month Label + Nav Buttons
          Row(
            children: [
              Expanded(
                child: Text(
                  monthLabel,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: p.textPrimary,
                  ),
                ),
              ),
              _navIconBtn(context, icon: Icons.chevron_left, tooltip: 'เดือนก่อนหน้า', onTap: onPrevMonth),
              const SizedBox(width: 4),
              SizedBox(
                height: 32,
                child: OutlinedButton(
                  onPressed: onToday,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: Size.zero,
                    side: BorderSide(color: p.borderSubtle),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppColors.radiusSm)),
                  ),
                  child: Text('วันนี้', style: TextStyle(fontSize: 12, color: p.textSecondary)),
                ),
              ),
              const SizedBox(width: 4),
              _navIconBtn(context, icon: Icons.chevron_right, tooltip: 'เดือนถัดไป', onTap: onNextMonth),
            ],
          ),
          const SizedBox(height: 14),

          // Weekday Headers (อา จ อ พ พฤ ศ ส)
          Row(
            children: _weekdays
                .map(
                  (w) => Expanded(
                    child: Center(
                      child: Text(
                        w,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: p.textMuted,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 6),

          // Day Grid
          for (var row = 0; row < rowCount; row++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: List.generate(7, (col) {
                  final idx = row * 7 + col;
                  final dayNum = idx - leadingEmpty + 1;
                  if (dayNum < 1 || dayNum > daysInMonth) {
                    return const Expanded(child: SizedBox(height: 42));
                  }

                  final cellDate = DateTime(year, month, dayNum);
                  final key = formatYmd(cellDate);
                  final marker = markersByDate[key];
                  final isToday = key == todayKey;
                  final isSelected = key == selectedKey;

                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: InkWell(
                        onTap: () => onSelectDate(cellDate),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          height: 42,
                          decoration: BoxDecoration(
                            color: isSelected ? p.brandPrimary : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isSelected
                                  ? p.brandPrimary
                                  : (isToday ? p.borderStrong : Colors.transparent),
                            ),
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '$dayNum',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: isSelected || isToday ? FontWeight.w700 : FontWeight.w500,
                                      color: isSelected ? p.textInverse : p.textPrimary,
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  SizedBox(
                                    height: 6,
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        if (marker?.hasNormal == true)
                                          Container(
                                            width: 5,
                                            height: 5,
                                            decoration: BoxDecoration(
                                              color: isSelected ? const Color(0xFF6EE7B7) : p.statusNormal,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        if (marker?.hasNormal == true && marker?.hasLate == true)
                                          const SizedBox(width: 2),
                                        if (marker?.hasLate == true)
                                          Container(
                                            width: 5,
                                            height: 5,
                                            decoration: BoxDecoration(
                                              color: isSelected ? const Color(0xFFFCD34D) : p.statusLate,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (showCountPills && (marker?.count ?? 0) > 0)
                                Positioned(
                                  top: 2,
                                  right: 3,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? Colors.white.withValues(alpha: 0.22)
                                          : p.statusNormalBg,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Text(
                                      '${marker!.count}',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w700,
                                        color: isSelected ? p.textInverse : p.statusNormalText,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),

          // Legend
          const SizedBox(height: 10),
          Divider(color: p.borderSubtle, height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              _legendItem(context, p.statusNormal, 'ตรงเวลา'),
              const SizedBox(width: 16),
              _legendItem(context, p.statusLate, 'มาสาย'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _navIconBtn(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppColors.radiusSm),
      child: Tooltip(
        message: tooltip,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: p.bgSurface,
            borderRadius: BorderRadius.circular(AppColors.radiusSm),
            border: Border.all(color: p.borderSubtle),
          ),
          child: Icon(icon, size: 18, color: p.textSecondary),
        ),
      ),
    );
  }

  Widget _legendItem(BuildContext context, Color dotColor, String label) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 6, height: 6, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 11, color: p.textMuted)),
      ],
    );
  }
}
