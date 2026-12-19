import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../providers/admin_providers.dart';
import '../../widgets/app_card.dart';
import '../../widgets/date_range_picker_widget.dart';
import '../../widgets/thai_calendar_widget.dart';
import 'admin_csv_export.dart';
import 'admin_ui_helpers.dart';

class ExportExcelScreen extends ConsumerStatefulWidget {
  const ExportExcelScreen({super.key});

  @override
  ConsumerState<ExportExcelScreen> createState() => _ExportExcelScreenState();
}

class _ExportExcelScreenState extends ConsumerState<ExportExcelScreen> {
  String _reportType = 'all';
  late DateRangeSelection _range;
  String? _lastExportPath;

  @override
  void initState() {
    super.initState();
    _range = DateRangeSelection.fromPreset('this_month', nowBangkok());
  }

  List<AdminAttendanceRecord> _filterRecords(
    List<AdminAttendanceRecord> allRecords,
  ) {
    return allRecords.where((r) {
      if (_reportType == 'late' && r.status != 'late') return false;
      return _range.matchesIsoDate(r.date);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final attendanceAsync = ref.watch(adminAttendanceProvider);
    final employeesAsync = ref.watch(adminEmployeesProvider);

    final allRecords =
        attendanceAsync.valueOrNull ?? const <AdminAttendanceRecord>[];
    final employees = employeesAsync.valueOrNull ?? const <AdminEmployee>[];
    final filtered = _filterRecords(allRecords);

    final markers = <String, CalendarDayMarker>{};
    for (final r in allRecords) {
      if (r.date.isEmpty) continue;
      final prev = markers[r.date];
      markers[r.date] = CalendarDayMarker(
        hasNormal: (prev?.hasNormal ?? false) || r.status == 'normal',
        hasLate: (prev?.hasLate ?? false) || r.status == 'late',
        count: (prev?.count ?? 0) + 1,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AdminPageHeader(
          title: 'ส่งออกรายงาน Excel / CSV',
        ),
        const SizedBox(height: 20),
        if (attendanceAsync.hasError) ...[
          AdminErrorBanner(
            message: attendanceAsync.error.toString(),
            onRetry: () =>
                ref.read(adminAttendanceProvider.notifier).refresh(),
          ),
          const SizedBox(height: 16),
        ],
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'กำหนดเงื่อนไขและช่วงวันที่ส่งออกไฟล์',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildTypeDropdown(),
                  const SizedBox(height: 14),
                  if (MediaQuery.sizeOf(context).width >= 760) ...[
                    DateRangeToolbar(
                      selection: _range,
                      markersByDate: markers,
                      showTriggerButton: false,
                      onChanged: (next) => setState(() => _range = next),
                    ),
                    const SizedBox(height: 12),
                  ],
                  ModernDateRangePanel(
                    initial: _range,
                    markersByDate: markers,
                    isInline: true,
                    onConfirm: (next) {
                      setState(() => _range = next);
                      final nextCount = allRecords.where((r) {
                        if (_reportType == 'late' && r.status != 'late') {
                          return false;
                        }
                        return next.matchesIsoDate(r.date);
                      }).length;
                      if (mounted) {
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            SnackBar(
                              content: Text(
                                'ใช้ช่วงเวลา: ${next.displayLabel} (พบ $nextCount รายการ)',
                              ),
                              duration: const Duration(seconds: 2),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.bgCanvas,
                      borderRadius: BorderRadius.circular(AppColors.radiusSm),
                      border: Border.all(color: p.borderSubtle),
                    ),
                    child: Text(
                      'พบรายการที่ตรงตามเงื่อนไข ${filtered.length} รายการ (${_range.displayLabel})',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: p.statusNormalText,
                      ),
                    ),
                  ),
                  if (_lastExportPath != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: p.statusNormalBg,
                        borderRadius: BorderRadius.circular(AppColors.radiusSm),
                        border: Border.all(color: p.statusNormalBorder),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.check_circle_outline,
                            size: 18,
                            color: p.statusNormalText,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'ส่งออกล่าสุด: $_lastExportPath',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: p.statusNormalText,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Align(
                    alignment: Alignment.centerRight,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final path = await exportAdminAttendanceCsv(
                          context: context,
                          reportType: 'custom',
                          records: filtered,
                          employees: employees,
                        );
                        if (path != null && mounted) {
                          setState(() => _lastExportPath = path);
                        }
                      },
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: const Text('ดาวน์โหลดไฟล์ Excel (.csv)'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: MediaQuery.paddingOf(context).bottom + 24),
      ],
    );
  }

  Widget _buildTypeDropdown() {
    return DropdownButtonFormField<String>(
      value: _reportType,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'ประเภทรายงาน',
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      items: const [
        DropdownMenuItem(
          value: 'all',
          child: Text(
            'ข้อมูลการลงเวลาตามช่วงวันที่เลือก (Custom Range)',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DropdownMenuItem(
          value: 'late',
          child: Text(
            'เฉพาะรายการมาสายในช่วงวันที่เลือก (Late Summary)',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
      onChanged: (v) {
        if (v != null) setState(() => _reportType = v);
      },
    );
  }
}
