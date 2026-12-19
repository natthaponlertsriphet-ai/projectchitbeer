import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../providers/admin_providers.dart';
import '../../widgets/app_card.dart';
import '../../widgets/date_range_picker_widget.dart';
import '../../widgets/thai_calendar_widget.dart';
import 'admin_csv_export.dart';
import 'admin_ui_helpers.dart';

class AttendanceRecordsScreen extends ConsumerStatefulWidget {
  const AttendanceRecordsScreen({super.key});

  @override
  ConsumerState<AttendanceRecordsScreen> createState() =>
      _AttendanceRecordsScreenState();
}

class _AttendanceRecordsScreenState
    extends ConsumerState<AttendanceRecordsScreen> {
  late DateRangeSelection _range;
  final _searchCtrl = TextEditingController();
  String _searchTerm = '';
  String _statusFilter = 'all';

  @override
  void initState() {
    super.initState();
    _range = DateRangeSelection.fromPreset('all', nowBangkok());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    await Future.wait([
      ref.read(adminAttendanceProvider.notifier).refresh(),
      ref.read(adminEmployeesProvider.notifier).refresh(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final attendanceAsync = ref.watch(adminAttendanceProvider);
    final employeesAsync = ref.watch(adminEmployeesProvider);

    final allRecords =
        attendanceAsync.valueOrNull ?? const <AdminAttendanceRecord>[];
    final employees = employeesAsync.valueOrNull ?? const <AdminEmployee>[];

    final markers = <String, CalendarDayMarker>{};
    final grouped = <String, List<AdminAttendanceRecord>>{};
    for (final r in allRecords) {
      if (r.date.isEmpty) continue;
      grouped.putIfAbsent(r.date, () => []).add(r);
    }
    grouped.forEach((date, list) {
      markers[date] = CalendarDayMarker(
        hasNormal: list.any((r) => r.status == 'normal'),
        hasLate: list.any((r) => r.status == 'late'),
        count: list.length,
      );
    });

    final q = _searchTerm.trim().toLowerCase();

    final filtered = allRecords.where((r) {
      final emp = employees.cast<AdminEmployee?>().firstWhere(
            (e) => e?.code == r.empCode,
            orElse: () => null,
          );
      final matchDate = _range.matchesIsoDate(r.date);
      final matchSearch = q.isEmpty ||
          r.empCode.toLowerCase().contains(q) ||
          (emp?.nameTh.toLowerCase().contains(q) ?? false);
      final matchStatus = _statusFilter == 'all' || r.status == _statusFilter;
      return matchDate && matchSearch && matchStatus;
    }).toList();

    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= AppColors.mobileBreakpoint;

    final tableCard = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Selected date range banner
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
                        ? 'กำลังแสดงข้อมูลช่วงวันที่ ${_range.displayLabel} (${filtered.length} รายการ)'
                        : 'กำลังแสดงบันทึกการลงเวลา ทั้งหมด (${allRecords.length} รายการ)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: p.textPrimary,
                    ),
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
          const SizedBox(height: 14),

          // Filter toolbar
          if (isWide)
            Row(
              children: [
                Expanded(
                  child: AdminSearchField(
                    controller: _searchCtrl,
                    hintText: 'ค้นหาด้วยรหัสหรือชื่อพนักงาน...',
                    onChanged: (v) => setState(() => _searchTerm = v),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(width: 200, child: _buildStatusDropdown()),
              ],
            )
          else ...[
            AdminSearchField(
              controller: _searchCtrl,
              hintText: 'ค้นหาด้วยรหัสหรือชื่อพนักงาน...',
              onChanged: (v) => setState(() => _searchTerm = v),
            ),
            const SizedBox(height: 10),
            _buildStatusDropdown(),
          ],
          const SizedBox(height: 16),

          if (attendanceAsync.isLoading && allRecords.isEmpty)
            const Padding(
              padding: EdgeInsets.all(36),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Center(
                child: Text(
                  !_range.isAll
                      ? 'ไม่พบรายการลงเวลาในช่วงวันที่เลือก'
                      : 'ยังไม่มีประวัติการลงเวลาในระบบ',
                  style: TextStyle(fontSize: 13.5, color: p.textMuted),
                ),
              ),
            )
          else if (isWide)
            _buildRecordsTable(context, filtered, employees)
          else
            _buildRecordsCards(context, filtered, employees),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminPageHeader(
          title: 'ปฏิทินและบันทึกการลงเวลารายวัน (Attendance Records)',
          actions: [
            ElevatedButton.icon(
              onPressed: () {
                final recordsForExport = allRecords
                    .where((r) => _range.matchesIsoDate(r.date))
                    .toList();
                exportAdminAttendanceCsv(
                  context: context,
                  reportType: 'records',
                  records: recordsForExport,
                  employees: employees,
                );
              },
              icon: const Icon(Icons.download_outlined, size: 16),
              label: const Text('ส่งออก Excel'),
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
            onRetry: _refresh,
          ),
          const SizedBox(height: 16),
        ],
        tableCard,
      ],
    );
  }

  Widget _buildStatusDropdown() {
    return DropdownButtonFormField<String>(
      value: _statusFilter,
      isDense: true,
      decoration: const InputDecoration(
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      items: const [
        DropdownMenuItem(value: 'all', child: Text('ทุกสถานะ (All)')),
        DropdownMenuItem(value: 'normal', child: Text('เข้างานปกติ')),
        DropdownMenuItem(value: 'late', child: Text('มาสาย')),
        DropdownMenuItem(value: 'absent', child: Text('ขาดงาน')),
        DropdownMenuItem(value: 'leave', child: Text('ลางาน')),
      ],
      onChanged: (v) {
        if (v != null) setState(() => _statusFilter = v);
      },
    );
  }

  Widget _buildRecordsTable(
    BuildContext context,
    List<AdminAttendanceRecord> records,
    List<AdminEmployee> employees,
  ) {
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: DataTable(
              columnSpacing: 18,
              horizontalMargin: 12,
              headingRowColor: WidgetStatePropertyAll(p.bgSubtle),
              columns: const [
                DataColumn(label: Text('วันที่')),
                DataColumn(label: Text('รหัส')),
                DataColumn(label: Text('ชื่อ - สกุล')),
                DataColumn(label: Text('เวลาเข้า')),
                DataColumn(label: Text('เวลาออก')),
                DataColumn(label: Text('ระยะเวลาทำงาน')),
                DataColumn(label: Text('สถานะ')),
                DataColumn(label: Text('Wi-Fi / IP')),
              ],
              rows: records.map((r) {
                final emp = employees.cast<AdminEmployee?>().firstWhere(
                      (e) => e?.code == r.empCode,
                      orElse: () => null,
                    );
                final name =
                    emp?.nameTh.isNotEmpty == true ? emp!.nameTh : r.empCode;
                final checkOutText = r.lastCompletedCheckOut ??
                    (r.hasOpenSession ? 'กำลังทำงาน' : '-');

                return DataRow(
                  cells: [
                    DataCell(
                      Text(
                        r.date,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    DataCell(
                      Text(
                        r.empCode,
                        style: const TextStyle(fontFamily: 'monospace'),
                      ),
                    ),
                    DataCell(Text(name)),
                    DataCell(
                      Text(
                        r.firstCheckIn.isNotEmpty ? r.firstCheckIn : '-',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    DataCell(Text(checkOutText)),
                    DataCell(
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                r.formattedWorkDuration,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (r.sessionCount > 1) ...[
                                const SizedBox(width: 6),
                                AppRoundsChip(roundCount: r.sessionCount),
                              ],
                              if (r.otMinutes > 0) ...[
                                const SizedBox(width: 6),
                                AppStatusBadge(
                                  label: 'OT ${r.formattedOtDuration}',
                                  tone: AppStatusTone.gold,
                                ),
                              ],
                            ],
                          ),
                          if (r.sessions.length > 1)
                            Text(
                              r.sessions
                                  .map((s) =>
                                      'R${s.round}: ${s.checkIn}-${s.checkOut ?? '...'}')
                                  .join(' · '),
                              style:
                                  TextStyle(fontSize: 10.5, color: p.textMuted),
                            ),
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
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.wifiSsid,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            r.verifiedIp,
                            style: TextStyle(
                              fontSize: 11,
                              fontFamily: 'monospace',
                              color: p.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        );
      },
    );
  }

  Widget _buildRecordsCards(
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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$name (${r.empCode})',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: p.textPrimary,
                          ),
                        ),
                        Text(
                          r.date,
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
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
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
                  if (r.sessionCount > 1) AppRoundsChip(roundCount: r.sessionCount),
                ],
              ),
              if (r.sessions.length > 1) ...[
                const SizedBox(height: 6),
                Text(
                  r.sessions
                      .map((s) =>
                          'รอบ ${s.round}: ${s.checkIn} - ${s.checkOut ?? 'กำลังทำงาน'}')
                      .join(' | '),
                  style: TextStyle(fontSize: 11.5, color: p.textMuted),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                'Wi-Fi: ${r.wifiSsid} (${r.verifiedIp})',
                style: TextStyle(fontSize: 11.5, color: p.textMuted),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
