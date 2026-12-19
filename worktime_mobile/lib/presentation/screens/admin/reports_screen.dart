import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/attendance_model.dart';
import '../../../providers/admin_providers.dart';
import '../../widgets/app_card.dart';
import '../../widgets/date_range_picker_widget.dart';
import '../../widgets/thai_calendar_widget.dart';
import 'admin_csv_export.dart';
import 'admin_ui_helpers.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  late DateRangeSelection _range;

  @override
  void initState() {
    super.initState();
    _range = DateRangeSelection.fromPreset('this_month', nowBangkok());
  }

  List<AdminReportRow> _buildRangeSummary(
    List<AdminAttendanceRecord> records,
    List<AdminEmployee> employees,
  ) {
    final map = <String, _MutableSummary>{};
    for (final e in employees) {
      map[e.code] = _MutableSummary(
        empCode: e.code,
        nameTh: e.nameTh,
        deptId: e.deptId,
      );
    }
    for (final r in records) {
      if (!_range.matchesIsoDate(r.date)) continue;
      final item = map.putIfAbsent(
        r.empCode,
        () => _MutableSummary(empCode: r.empCode, nameTh: r.empCode, deptId: 1),
      );
      item.totalDays += 1;
      item.totalSessions += r.sessionCount;
      if (r.status == 'late') {
        item.lateDays += 1;
        item.totalLateMinutes += r.lateMinutes;
      } else if (r.status == 'normal') {
        item.normalDays += 1;
      }
      item.totalWorkMinutes += r.workMinutes;
      item.totalOtMinutes += r.otMinutes;
    }

    return map.values
        .map(
          (m) => AdminReportRow(
            empCode: m.empCode,
            nameTh: m.nameTh,
            deptId: m.deptId,
            totalDays: m.totalDays,
            normalDays: m.normalDays,
            lateDays: m.lateDays,
            totalSessions: m.totalSessions,
            totalLateMinutes: m.totalLateMinutes,
            totalLateText: m.totalLateMinutes > 0
                ? formatWorkDuration(workMinutes: m.totalLateMinutes)
                : '-',
            totalWorkMinutes: m.totalWorkMinutes,
            totalWorkText: formatWorkDuration(workMinutes: m.totalWorkMinutes),
            totalOtMinutes: m.totalOtMinutes,
            totalOtText: formatOtDuration(m.totalOtMinutes),
          ),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final attendanceAsync = ref.watch(adminAttendanceProvider);
    final employeesAsync = ref.watch(adminEmployeesProvider);

    final allRecs =
        attendanceAsync.valueOrNull ?? const <AdminAttendanceRecord>[];
    final emps = employeesAsync.valueOrNull ?? const <AdminEmployee>[];

    final markers = <String, CalendarDayMarker>{};
    for (final r in allRecs) {
      if (r.date.isEmpty) continue;
      final prev = markers[r.date];
      markers[r.date] = CalendarDayMarker(
        hasNormal: (prev?.hasNormal ?? false) || r.status == 'normal',
        hasLate: (prev?.hasLate ?? false) || r.status == 'late',
        count: (prev?.count ?? 0) + 1,
      );
    }

    final summary = _buildRangeSummary(allRecs, emps);
    final totalDays = summary.fold<int>(0, (s, x) => s + x.totalDays);
    final totalNormal = summary.fold<int>(0, (s, x) => s + x.normalDays);
    final totalLate = summary.fold<int>(0, (s, x) => s + x.lateDays);
    final totalWorkMins =
        summary.fold<int>(0, (s, x) => s + x.totalWorkMinutes);
    final totalOtMins =
        summary.fold<int>(0, (s, x) => s + x.totalOtMinutes);

    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= AppColors.mobileBreakpoint;
    final rangeLabel = _range.displayLabel;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminPageHeader(
          title: 'รายงานสรุปการเข้างาน (Attendance Reports)',
          actions: [
            ElevatedButton.icon(
              onPressed: () {
                final rangeRecs = allRecs
                    .where((r) => _range.matchesIsoDate(r.date))
                    .toList();
                exportAdminAttendanceCsv(
                  context: context,
                  reportType: 'monthly',
                  records: rangeRecs,
                  employees: emps,
                );
              },
              icon: const Icon(Icons.download_outlined, size: 16),
              label: const Text('ส่งออกรายงาน Excel'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        DateRangeToolbar(
          selection: _range,
          markersByDate: markers,
          onChanged: (next) => setState(() => _range = next),
        ),
        const SizedBox(height: 16),
        if (attendanceAsync.hasError) ...[
          AdminErrorBanner(
            message: attendanceAsync.error.toString(),
            onRetry: () => ref.read(adminAttendanceProvider.notifier).refresh(),
          ),
          const SizedBox(height: 16),
        ],

          // 4 KPI Cards
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 900
                  ? 4
                  : (constraints.maxWidth >= 520 ? 2 : 1);
              const spacing = 12.0;
              final itemW = (constraints.maxWidth - spacing * (cols - 1)) / cols;
              final cards = [
                AppStatCard(
                  title: 'จำนวนวันลงเวลารวม',
                  value: '$totalDays วัน',
                  trendText: 'รวมทุกคนในช่วงเวลาที่เลือก',
                ),
                AppStatCard(
                  title: 'เข้างานตรงเวลา',
                  value: '$totalNormal ครั้ง',
                  valueColor: p.statusNormal,
                  trendText: 'ภายในเกณฑ์เวลาทำงาน',
                  trendTone: AppStatusTone.normal,
                ),
                AppStatCard(
                  title: 'จำนวนครั้งที่มาสาย',
                  value: '$totalLate ครั้ง',
                  valueColor: p.statusLate,
                  trendText: 'เกินระยะเวลาอนุโลม',
                  trendTone: AppStatusTone.late,
                ),
                AppStatCard(
                  title: 'เวลาทำงานรวมทั้งหมด',
                  value: formatWorkDuration(workMinutes: totalWorkMins),
                  valueFontSize: 20,
                  trendText: totalOtMins > 0
                      ? 'รวมทำงานล่วงเวลา (OT): ${formatOtDuration(totalOtMins)}'
                      : 'คำนวณจากเวลาเข้า–ออกจริง',
                ),
              ];
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children:
                    cards.map((c) => SizedBox(width: itemW, child: c)).toList(),
              );
            },
          ),
          const SizedBox(height: 20),

          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'ตารางสรุปเวลาทำงานรายบุคคล (Employee Summary)',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                        ),
                      ),
                    ),
                    AppStatusBadge(
                      label: rangeLabel,
                      tone: AppStatusTone.normal,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (attendanceAsync.isLoading && summary.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(36),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (summary.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: Center(
                      child: Text(
                        'ยังไม่มีข้อมูลสรุปการเข้างานในช่วงเวลาที่เลือก',
                        style: TextStyle(fontSize: 13.5, color: p.textMuted),
                      ),
                    ),
                  )
                else if (isWide)
                  _buildSummaryTable(context, summary)
                else
                  _buildSummaryCards(context, summary),
              ],
            ),
          ),
        ],
      );
  }

  Widget _buildSummaryTable(
    BuildContext context,
    List<AdminReportRow> rows,
  ) {
    final p = context.palette;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 820),
        child: DataTable(
          headingRowColor: WidgetStatePropertyAll(p.bgSubtle),
          columns: const [
            DataColumn(label: Text('รหัส')),
            DataColumn(label: Text('ชื่อ - สกุล')),
            DataColumn(label: Text('วันทำงาน')),
            DataColumn(label: Text('ตรงเวลา')),
            DataColumn(label: Text('มาสาย')),
            DataColumn(label: Text('สายรวม')),
            DataColumn(label: Text('เวลารวม (ชม. นาที)')),
            DataColumn(label: Text('ล่วงเวลา (OT)')),
          ],
          rows: rows.map((row) {
            return DataRow(
              cells: [
                DataCell(
                  Text(
                    row.empCode,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ),
                DataCell(
                  Text(
                    row.nameTh,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                DataCell(
                  Text(
                    '${row.totalDays} วัน',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                DataCell(
                  AppStatusBadge(
                    label: '${row.normalDays} ครั้ง',
                    tone: AppStatusTone.normal,
                  ),
                ),
                DataCell(
                  AppStatusBadge(
                    label: '${row.lateDays} ครั้ง',
                    tone: row.lateDays > 0
                        ? AppStatusTone.late
                        : AppStatusTone.normal,
                  ),
                ),
                DataCell(Text(row.totalLateText)),
                DataCell(
                  Text(
                    row.totalWorkText,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                DataCell(
                  row.totalOtMinutes > 0
                      ? AppStatusBadge(
                          label: row.totalOtText,
                          tone: AppStatusTone.gold,
                        )
                      : Text('-', style: TextStyle(color: p.textMuted)),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildSummaryCards(
    BuildContext context,
    List<AdminReportRow> rows,
  ) {
    final p = context.palette;
    return Column(
      children: rows.map((row) {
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.nameTh,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: p.textPrimary,
                          ),
                        ),
                        Text(
                          row.empCode,
                          style: TextStyle(fontSize: 12, color: p.textMuted),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    row.totalWorkText,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppStatusBadge(
                    label: 'ทำงาน ${row.totalDays} วัน',
                    tone: AppStatusTone.neutral,
                  ),
                  AppStatusBadge(
                    label: 'ตรงเวลา ${row.normalDays}',
                    tone: AppStatusTone.normal,
                  ),
                  AppStatusBadge(
                    label: 'มาสาย ${row.lateDays}',
                    tone: row.lateDays > 0
                        ? AppStatusTone.late
                        : AppStatusTone.normal,
                  ),
                  if (row.totalLateMinutes > 0)
                    Text(
                      'สายรวม: ${row.totalLateText}',
                      style: TextStyle(fontSize: 12, color: p.statusLateText),
                    ),
                  if (row.totalOtMinutes > 0)
                    AppStatusBadge(
                      label: 'OT ${row.totalOtText}',
                      tone: AppStatusTone.gold,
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

class _MutableSummary {
  final String empCode;
  final String nameTh;
  final int deptId;
  int totalDays = 0;
  int normalDays = 0;
  int lateDays = 0;
  int totalSessions = 0;
  int totalLateMinutes = 0;
  int totalWorkMinutes = 0;
  int totalOtMinutes = 0;

  _MutableSummary({
    required this.empCode,
    required this.nameTh,
    required this.deptId,
  });
}
