import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../models/work_settings_model.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';

final dashboardStatsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final auth = ref.watch(authProvider);
  if (!auth.isAuthenticated || !(auth.user?.isAdmin ?? false)) {
    return {
      'total': 0,
      'checkedIn': 0,
      'late': 0,
      'onLeave': 0,
      'absent': 0,
      'rate': 0.0,
    };
  }

  final api = ref.read(attendanceApiProvider);
  final employees = await api.fetchEmployees();
  final attendance = await api.fetchAttendance();

  final now = DateTime.now();
  final todayStr =
      '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  final todayRecords = attendance.where((r) => r['date'] == todayStr).toList();

  final total = employees.length;
  int checkedIn = 0;
  int late = 0;
  int onLeave = 0;

  for (final r in todayRecords) {
    if (r['checkIn'] != null) {
      checkedIn++;
      if (r['status'] == 'late') late++;
    } else if (r['status'] == 'leave' || r['status'] == 'on_leave') {
      onLeave++;
    }
  }

  final absent = total > (checkedIn + onLeave) ? (total - checkedIn - onLeave) : 0;
  final rate = total > 0 ? (checkedIn / total) : 0.0;

  return {
    'total': total,
    'checkedIn': checkedIn,
    'late': late,
    'onLeave': onLeave,
    'absent': absent,
    'rate': rate,
  };
});

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(dashboardStatsProvider);
    final workSettings = ref.watch(workSettingsProvider).valueOrNull ?? WorkSettings.defaults();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(dashboardStatsProvider),
            tooltip: 'รีเฟรชข้อมูล',
          ),
        ],
      ),
      body: statsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('ไม่สามารถโหลดข้อมูลจากเซิร์ฟเวอร์ได้')),
        data: (stats) {
          final total = stats['total'] as int;
          final checkedIn = stats['checkedIn'] as int;
          final late = stats['late'] as int;
          final onLeave = stats['onLeave'] as int;
          final absent = stats['absent'] as int;
          final rate = stats['rate'] as double;
          final ratePercent = (rate * 100).round();

          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // KPI Summary Grid
                Row(
                  children: [
                    Expanded(
                      child: _kpiCard(
                        'เข้างานแล้ว',
                        '$checkedIn',
                        'จาก $total คน',
                        AppColors.statusNormal,
                        Icons.how_to_reg,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _kpiCard(
                        'มาสาย',
                        '$late',
                        'หลัง ${workSettings.lateThresholdTime} น.',
                        AppColors.statusLate,
                        Icons.schedule,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _kpiCard(
                        'ลางาน',
                        '$onLeave',
                        'อนุมัติแล้ว',
                        AppColors.statusLeave,
                        Icons.event_available,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _kpiCard(
                        'ยังไม่ลงเวลา',
                        '$absent',
                        'รอลงเวลา / ขาดงาน',
                        AppColors.statusAbsent,
                        Icons.person_off,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Attendance Rate Gauge Card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.bgSurface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'อัตราการเข้างานวันนี้ (Attendance Rate)',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: rate,
                          minHeight: 12,
                          backgroundColor: AppColors.bgSubtle,
                          valueColor: const AlwaysStoppedAnimation<Color>(AppColors.statusNormal),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$ratePercent% ลงเวลาเข้างานแล้ว',
                            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                          ),
                          const Text(
                            'เป้าหมาย 95%',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (total == 0) ...[
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.bgSurface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.borderSubtle),
                    ),
                    child: const Text(
                      'ยังไม่มีรายชื่อพนักงานในฐานข้อมูล กรุณาเพิ่มพนักงานผ่านหน้าเว็บผู้ดูแลระบบก่อนเริ่มใช้งานจริง',
                      style: TextStyle(fontSize: 13, color: AppColors.textMuted),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _kpiCard(String title, String value, String subtitle, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.bgSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
              Icon(icon, size: 18, color: color),
            ],
          ),
          const SizedBox(height: 10),
          Text(value, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: color)),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}
