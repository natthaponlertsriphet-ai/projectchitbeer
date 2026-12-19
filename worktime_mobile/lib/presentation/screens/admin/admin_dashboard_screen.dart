import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/work_settings_model.dart';
import '../../../providers/admin_providers.dart';
import '../../widgets/app_card.dart';
import 'admin_csv_export.dart';
import 'admin_ui_helpers.dart';
import 'attendance_records_screen.dart';

class AdminDashboardScreen extends ConsumerStatefulWidget {
  final VoidCallback? onOpenRecords;

  const AdminDashboardScreen({super.key, this.onOpenRecords});

  @override
  ConsumerState<AdminDashboardScreen> createState() =>
      _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  String _chartType = 'daily';

  void _openRecords() {
    if (widget.onOpenRecords != null) {
      widget.onOpenRecords!();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('ปฏิทินและบันทึกการลงเวลารายวัน')),
          body: const AttendanceRecordsScreen(),
        ),
      ),
    );
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      ref.read(adminEmployeesProvider.notifier).refresh(),
      ref.read(adminAttendanceProvider.notifier).refresh(),
      ref.read(adminSettingsProvider.notifier).refresh(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final employeesAsync = ref.watch(adminEmployeesProvider);
    final attendanceAsync = ref.watch(adminAttendanceProvider);
    final settingsAsync = ref.watch(adminSettingsProvider);

    final employees = employeesAsync.valueOrNull ?? const <AdminEmployee>[];
    final attendance =
        attendanceAsync.valueOrNull ?? const <AdminAttendanceRecord>[];
    final settings = settingsAsync.valueOrNull ?? WorkSettings.defaults();

    final today = todayIsoBangkok();
    final todayRecords = attendance.where((r) => r.date == today).toList();
    final totalEmployees = employees.length;

    int checkedIn = 0;
    int late = 0;
    int absent = 0;
    int onLeave = 0;
    if (totalEmployees > 0) {
      for (final r in todayRecords) {
        if (r.checkIn.isNotEmpty) {
          checkedIn++;
          if (r.status == 'late') late++;
        } else if (r.status == 'leave') {
          onLeave++;
        } else if (r.status == 'absent') {
          absent++;
        }
      }
      final pending = totalEmployees - (checkedIn + onLeave + absent);
      if (pending > 0) absent += pending;
    }
    final rate = totalEmployees > 0
        ? ((checkedIn / totalEmployees) * 100).round().clamp(0, 100)
        : 0;

    final liveStream = attendance
        .where((r) => r.date == today && r.checkIn.isNotEmpty)
        .take(8)
        .toList();

    final errorMessage = employeesAsync.error?.toString() ??
        attendanceAsync.error?.toString() ??
        settingsAsync.error?.toString();

    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= AppColors.mobileBreakpoint;
    final isDesktop = width >= AppColors.tabletBreakpoint;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
          AdminPageHeader(
            title: 'Admin Dashboard',
            actions: [
              OutlinedButton.icon(
                onPressed: _openRecords,
                icon: const Icon(Icons.calendar_today_outlined, size: 16),
                label: const Text('ดูปฏิทินรายวัน'),
              ),
              ElevatedButton.icon(
                onPressed: () {
                  exportAdminAttendanceCsv(
                    context: context,
                    reportType: 'daily',
                    records: todayRecords,
                    employees: employees,
                  );
                },
                icon: const Icon(Icons.download_outlined, size: 16),
                label: const Text('ส่งออก Excel วันนี้'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (errorMessage != null) ...[
            AdminErrorBanner(message: errorMessage, onRetry: _refreshAll),
            const SizedBox(height: 16),
          ],
          // 5 KPI Cards
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 960
                  ? 5
                  : (constraints.maxWidth >= 560 ? 3 : 2);
              const spacing = 12.0;
              final itemWidth =
                  (constraints.maxWidth - spacing * (cols - 1)) / cols;
              final cards = [
                AppStatCard(
                  title: 'พนักงานทั้งหมด',
                  value: '$totalEmployees',
                  trendText: 'พนักงานในระบบทั้งหมด',
                  icon: Icons.people_outline,
                ),
                AppStatCard(
                  title: 'เข้างานแล้ววันนี้',
                  value: '$checkedIn',
                  valueColor: p.statusNormal,
                  icon: Icons.check,
                  iconColor: p.statusNormal,
                  trendText: 'ยืนยันผ่าน Wi-Fi บริษัท',
                  trendTone: AppStatusTone.normal,
                ),
                AppStatCard(
                  title: 'มาสายวันนี้',
                  value: '$late',
                  valueColor: p.statusLate,
                  icon: Icons.error_outline,
                  iconColor: p.statusLate,
                  trendText: 'เกินเกณฑ์อนุโลม ${settings.lateThresholdTime} น.',
                  trendTone: AppStatusTone.late,
                ),
                AppStatCard(
                  title: 'ยังไม่ลงเวลา / ขาด',
                  value: '$absent',
                  valueColor: p.statusAbsent,
                  icon: Icons.cancel_outlined,
                  iconColor: p.statusAbsent,
                  trendText: 'ยังไม่พบรายการเข้างาน',
                ),
                AppStatCard(
                  title: 'พนักงานลา',
                  value: '$onLeave',
                  valueColor: p.statusLeave,
                  icon: Icons.event_note_outlined,
                  iconColor: p.statusLeave,
                  trendText: 'ได้รับอนุมัติการลา',
                ),
              ];
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: cards
                    .map((c) => SizedBox(width: itemWidth, child: c))
                    .toList(),
              );
            },
          ),
          const SizedBox(height: 20),

          // Trends Chart + Attendance Rate Gauge
          if (isDesktop)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 3, child: _buildChartCard(context, settings)),
                  const SizedBox(width: 16),
                  Expanded(
                    flex: 2,
                    child: _buildGaugeCard(context, rate, settings),
                  ),
                ],
              ),
            )
          else ...[
            _buildChartCard(context, settings),
            const SizedBox(height: 16),
            _buildGaugeCard(context, rate, settings),
          ],
          const SizedBox(height: 20),

          // Live Today's Check-in Stream
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'รายการลงเวลาล่าสุดของวันนี้ (Live Attendance Stream)',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _openRecords,
                      child: const Text('ดูปฏิทินทั้งหมด →'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (attendanceAsync.isLoading && liveStream.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(28),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (liveStream.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Text(
                        'ยังไม่มีรายการลงเวลาสำหรับวันนี้',
                        style: TextStyle(fontSize: 13.5, color: p.textMuted),
                      ),
                    ),
                  )
                else if (isWide)
                  _buildLiveStreamTable(context, liveStream, employees)
                else
                  _buildLiveStreamCards(context, liveStream, employees),
              ],
            ),
          ),
        ],
      );
  }

  Widget _buildChartCard(BuildContext context, WorkSettings settings) {
    final p = context.palette;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'แนวโน้มการลงเวลาเข้างาน (Attendance Trends)',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: p.bgSubtle,
                  borderRadius: BorderRadius.circular(AppColors.radiusSm),
                  border: Border.all(color: p.borderSubtle),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _chartTabBtn(context, 'daily', 'รายวัน (ชั่วโมง)'),
                    _chartTabBtn(context, 'monthly', 'รายเดือน'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 190,
            child: CustomPaint(
              painter: _AttendanceTrendPainter(
                isDaily: _chartType == 'daily',
                palette: p,
                shiftStart: settings.shiftStartTime,
                lateLimit: settings.lateThresholdTime,
              ),
              size: Size.infinite,
            ),
          ),
        ],
      ),
    );
  }

  Widget _chartTabBtn(BuildContext context, String value, String label) {
    final p = context.palette;
    final active = _chartType == value;
    return GestureDetector(
      onTap: () => setState(() => _chartType = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? p.bgSurface : Colors.transparent,
          borderRadius: BorderRadius.circular(AppColors.radiusXs),
          boxShadow: active ? p.shadowSubtle : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? p.textPrimary : p.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildGaugeCard(
    BuildContext context,
    int rate,
    WorkSettings settings,
  ) {
    final p = context.palette;
    return AppCard(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'อัตราการเข้างานวันนี้',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const AppStatusBadge(
                label: 'LIVE',
                tone: AppStatusTone.normal,
                showDot: true,
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: 156,
            height: 156,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: const Size(156, 156),
                  painter: _RateGaugePainter(
                    progress: rate / 100.0,
                    trackColor: p.bgSubtle,
                    progressColor: p.statusNormal,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$rate%',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      'Attendance Rate',
                      style: TextStyle(fontSize: 11.5, color: p.textMuted),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: p.bgCanvas,
              borderRadius: BorderRadius.circular(AppColors.radiusSm),
              border: Border.all(color: p.borderSubtle),
            ),
            child: Text(
              'เกณฑ์เริ่มงาน: ${settings.shiftStartTime} น. | เลิกงาน: ${settings.shiftEndTime} น. | อนุโลมสาย: ${settings.gracePeriodMinutes} นาที',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: p.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLiveStreamTable(
    BuildContext context,
    List<AdminAttendanceRecord> records,
    List<AdminEmployee> employees,
  ) {
    final p = context.palette;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 760),
        child: DataTable(
          headingRowColor: WidgetStatePropertyAll(p.bgSubtle),
          columns: const [
            DataColumn(label: Text('พนักงาน')),
            DataColumn(label: Text('เวลาเข้างาน')),
            DataColumn(label: Text('เวลาออกงาน')),
            DataColumn(label: Text('ระยะเวลาทำงาน')),
            DataColumn(label: Text('สถานะ')),
            DataColumn(label: Text('IP ที่บันทึก')),
          ],
          rows: records.map((r) {
            final emp = employees.cast<AdminEmployee?>().firstWhere(
                  (e) => e?.code == r.empCode,
                  orElse: () => null,
                );
            final name = emp?.nameTh.isNotEmpty == true ? emp!.nameTh : r.empCode;
            final pos = emp?.position.isNotEmpty == true ? emp!.position : '-';
            final checkOutText = r.lastCompletedCheckOut ??
                (r.hasOpenSession ? 'กำลังทำงาน' : '-');

            return DataRow(
              cells: [
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AdminAvatarPill(code: r.empCode),
                      const SizedBox(width: 10),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                            ),
                          ),
                          Text(
                            '${r.empCode} • $pos',
                            style: TextStyle(fontSize: 11.5, color: p.textMuted),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                DataCell(
                  Text(
                    r.firstCheckIn.isNotEmpty ? r.firstCheckIn : '-',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                DataCell(Text(checkOutText)),
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(r.formattedWorkDuration),
                      if (r.sessionCount > 1) ...[
                        const SizedBox(width: 6),
                        AppRoundsChip(roundCount: r.sessionCount),
                      ],
                    ],
                  ),
                ),
                DataCell(
                  AdminAttendanceStatusBadge(
                    status: r.status,
                    lateDurationText: r.formattedLateDuration,
                  ),
                ),
                DataCell(
                  Text(
                    r.verifiedIp,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildLiveStreamCards(
    BuildContext context,
    List<AdminAttendanceRecord> records,
    List<AdminEmployee> employees,
  ) {
    final p = context.palette;
    return Column(
      children: records.map((r) {
        final emp = employees.cast<AdminEmployee?>().firstWhere(
              (e) => e?.code == r.empCode,
              orElse: () => null,
            );
        final name = emp?.nameTh.isNotEmpty == true ? emp!.nameTh : r.empCode;
        final checkOutText = r.lastCompletedCheckOut ??
            (r.hasOpenSession ? 'กำลังทำงาน' : '-');

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.bgCanvas,
            borderRadius: BorderRadius.circular(AppColors.radiusMd),
            border: Border.all(color: p.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AdminAvatarPill(code: r.empCode),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: p.textPrimary,
                          ),
                        ),
                        Text(
                          r.empCode,
                          style: TextStyle(fontSize: 12, color: p.textMuted),
                        ),
                      ],
                    ),
                  ),
                  AdminAttendanceStatusBadge(
                    status: r.status,
                    lateDurationText: r.formattedLateDuration,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  Text(
                    'เข้า: ${r.firstCheckIn.isNotEmpty ? r.firstCheckIn : '-'}',
                    style: TextStyle(fontSize: 12.5, color: p.textSecondary),
                  ),
                  Text(
                    'ออก: $checkOutText',
                    style: TextStyle(fontSize: 12.5, color: p.textSecondary),
                  ),
                  Text(
                    'รวม: ${r.formattedWorkDuration}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                  ),
                  Text(
                    'IP: ${r.verifiedIp}',
                    style: TextStyle(
                      fontSize: 12,
                      fontFamily: 'monospace',
                      color: p.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _RateGaugePainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color progressColor;

  const _RateGaugePainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - stroke) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawCircle(center, radius, trackPaint);

    final progPaint = Paint()
      ..color = progressColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweep,
      false,
      progPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RateGaugePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.progressColor != progressColor;
}

class _AttendanceTrendPainter extends CustomPainter {
  final bool isDaily;
  final AppPalette palette;
  final String shiftStart;
  final String lateLimit;

  const _AttendanceTrendPainter({
    required this.isDaily,
    required this.palette,
    required this.shiftStart,
    required this.lateLimit,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final bottom = h - 24;
    const left = 16.0;
    final right = w - 16.0;

    final gridPaint = Paint()
      ..color = palette.borderSubtle
      ..strokeWidth = 1;

    for (final frac in [0.15, 0.42, 0.68]) {
      final y = bottom * frac;
      canvas.drawLine(Offset(left, y), Offset(right, y), gridPaint);
    }

    final axisPaint = Paint()
      ..color = palette.borderStrong
      ..strokeWidth = 1.2;
    canvas.drawLine(Offset(left, bottom), Offset(right, bottom), axisPaint);

    if (isDaily) {
      final pts = [
        Offset(left, bottom * 0.88),
        Offset(left + (right - left) * 0.28, bottom * 0.48),
        Offset(left + (right - left) * 0.58, bottom * 0.22),
        Offset(left + (right - left) * 0.80, bottom * 0.42),
        Offset(right, bottom * 0.92),
      ];

      final areaPath = Path()..moveTo(pts.first.dx, bottom);
      for (final pt in pts) {
        areaPath.lineTo(pt.dx, pt.dy);
      }
      areaPath.lineTo(pts.last.dx, bottom);
      areaPath.close();

      final areaPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            palette.textPrimary.withValues(alpha: 0.16),
            palette.textPrimary.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTRB(left, 0, right, bottom));
      canvas.drawPath(areaPath, areaPaint);

      final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length; i++) {
        linePath.lineTo(pts[i].dx, pts[i].dy);
      }
      canvas.drawPath(
        linePath,
        Paint()
          ..color = palette.textPrimary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );

      final dotColors = [
        palette.textPrimary,
        palette.textPrimary,
        palette.statusNormal,
        palette.statusLate,
        palette.textPrimary,
      ];
      for (var i = 0; i < pts.length; i++) {
        canvas.drawCircle(pts[i], 4, Paint()..color = dotColors[i]);
      }

      final labels = [
        '08:00',
        '08:30',
        '$shiftStart (เริ่มงาน)',
        '$lateLimit (เกณฑ์สาย)',
        '10:00+',
      ];
      for (var i = 0; i < labels.length; i++) {
        _drawLabel(canvas, labels[i], pts[i].dx, bottom + 6);
      }
    } else {
      const heights = [0.72, 0.65, 0.78, 0.62, 0.84, 0.70, 0.75, 0.67];
      final barCount = heights.length;
      final slot = (right - left) / barCount;
      final barW = math.min(28.0, slot * 0.62);

      for (var i = 0; i < barCount; i++) {
        final barH = (bottom - 14) * heights[i];
        final x = left + i * slot + (slot - barW) / 2;
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(x, bottom - barH, barW, barH),
          const Radius.circular(4),
        );
        final color = i == 4
            ? palette.statusNormal
            : (i == 7
                ? palette.statusLate
                : palette.textPrimary.withValues(alpha: 0.78));
        canvas.drawRRect(rect, Paint()..color = color);
      }

      _drawLabel(canvas, 'พ.ค.', left + slot * 0.5, bottom + 6);
      _drawLabel(canvas, 'ก.ค.', left + slot * 2.5, bottom + 6);
      _drawLabel(canvas, 'ก.ย.', left + slot * 4.5, bottom + 6);
      _drawLabel(canvas, 'เดือนปัจจุบัน', left + slot * 7.2, bottom + 6);
    }
  }

  void _drawLabel(Canvas canvas, String text, double x, double y) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: 10, color: palette.textMuted),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((x - tp.width / 2).clamp(0.0, 1000.0), y));
  }

  @override
  bool shouldRepaint(covariant _AttendanceTrendPainter oldDelegate) =>
      oldDelegate.isDaily != isDaily ||
      oldDelegate.palette != palette ||
      oldDelegate.shiftStart != shiftStart ||
      oldDelegate.lateLimit != lateLimit;
}
