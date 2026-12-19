import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/work_settings_model.dart';
import '../../../providers/admin_providers.dart';
import '../../widgets/app_card.dart';
import 'admin_ui_helpers.dart';

class WorkingSettingsScreen extends ConsumerStatefulWidget {
  const WorkingSettingsScreen({super.key});

  @override
  ConsumerState<WorkingSettingsScreen> createState() =>
      _WorkingSettingsScreenState();
}

class _WorkingSettingsScreenState extends ConsumerState<WorkingSettingsScreen> {
  static const List<String> _allDays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  String _shiftStart = '16:30';
  String _shiftEnd = '00:30';
  String _otStart = '00:30';
  int _otStepMinutes = 30;
  final _graceCtrl = TextEditingController(text: '15');
  bool _strictWifi = true;
  bool _hydrated = false;
  bool _saving = false;

  @override
  void dispose() {
    _graceCtrl.dispose();
    super.dispose();
  }

  void _hydrateFrom(WorkSettings s) {
    if (_hydrated) return;
    _hydrated = true;
    _shiftStart = s.shiftStartTime;
    _shiftEnd = s.shiftEndTime;
    _otStart = s.otStartTime;
    _otStepMinutes = s.otStepMinutes;
    _graceCtrl.text = s.gracePeriodMinutes.toString();
    _strictWifi = s.requireWifiStrict;
  }

  int _toMinutes(String hhmm) {
    final parts = hhmm.split(':');
    final h = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 0) : 0;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    return h * 60 + m;
  }

  Future<void> _pickTime({required String field}) async {
    final current = field == 'start'
        ? _shiftStart
        : (field == 'end' ? _shiftEnd : _otStart);
    final parts = current.split(':');
    final initial = TimeOfDay(
      hour: parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 9) : 9,
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) {
      final formatted =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      setState(() {
        if (field == 'start') {
          _shiftStart = formatted;
        } else if (field == 'end') {
          _shiftEnd = formatted;
        } else {
          _otStart = formatted;
        }
      });
    }
  }

  Future<void> _save() async {
    final grace = int.tryParse(_graceCtrl.text.trim()) ?? 15;
    if (grace < 0 || grace > 120) {
      showAdminFeedback(
        context,
        'ระยะเวลาอนุโลมสายต้องอยู่ระหว่าง 0 ถึง 120 นาที',
        isError: true,
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final msg = await ref.read(adminSettingsProvider.notifier).saveSettings(
            shiftStartTime: _shiftStart,
            shiftEndTime: _shiftEnd,
            otStartTime: _otStart,
            otStepMinutes: _otStepMinutes,
            gracePeriodMinutes: grace,
            workDays: _allDays,
            requireWifiStrict: _strictWifi,
          );
      if (mounted) {
        showAdminFeedback(context, msg);
      }
    } catch (e) {
      if (mounted) {
        showAdminFeedback(context, 'บันทึกการตั้งค่าไม่สำเร็จ: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final settingsAsync = ref.watch(adminSettingsProvider);

    settingsAsync.whenData(_hydrateFrom);

    final isOvernight = _toMinutes(_shiftEnd) < _toMinutes(_shiftStart);
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= AppColors.mobileBreakpoint;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
          const AdminPageHeader(
            title: 'กำหนดเวลาทำงานและเกณฑ์มาสาย (Working Time Settings)',
          ),
          const SizedBox(height: 20),
          if (settingsAsync.hasError) ...[
            AdminErrorBanner(
              message: settingsAsync.error.toString(),
              onRetry: () {
                _hydrated = false;
                ref.read(adminSettingsProvider.notifier).refresh();
              },
            ),
            const SizedBox(height: 16),
          ],
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 740),
              child: AppCard(
                child: settingsAsync.isLoading && !_hydrated
                    ? const Padding(
                        padding: EdgeInsets.all(36),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (isWide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: _buildTimeField(field: 'start')),
                                const SizedBox(width: 14),
                                Expanded(child: _buildTimeField(field: 'end')),
                              ],
                            )
                          else ...[
                            _buildTimeField(field: 'start'),
                            const SizedBox(height: 12),
                            _buildTimeField(field: 'end'),
                          ],
                          const SizedBox(height: 14),
                          if (isWide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: _buildTimeField(field: 'ot')),
                                const SizedBox(width: 14),
                                Expanded(child: _buildOtStepDropdown()),
                              ],
                            )
                          else ...[
                            _buildTimeField(field: 'ot'),
                            const SizedBox(height: 12),
                            _buildOtStepDropdown(),
                          ],
                          if (isOvernight) ...[
                            const SizedBox(height: 10),
                            const Align(
                              alignment: Alignment.centerLeft,
                              child: AppStatusBadge(
                                label:
                                    'กะข้ามคืน (Overnight Shift): เลิกงานวันถัดไป',
                                tone: AppStatusTone.gold,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          Text(
                            'ระยะเวลาอนุโลมก่อนนับว่าสาย (Grace Period)',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: p.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              SizedBox(
                                width: 140,
                                child: TextField(
                                  controller: _graceCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'นาที',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: p.textMuted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'หาก Check-in เกินเวลาเริ่มงาน + ระยะอนุโลม ระบบจะนับว่า "มาสาย"',
                            style: TextStyle(fontSize: 12, color: p.textMuted),
                          ),
                          const SizedBox(height: 18),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            value: _strictWifi,
                            onChanged: (v) => setState(() => _strictWifi = v),
                            title: Text(
                              'บังคับตรวจสอบเครือข่าย Wi-Fi บริษัทเท่านั้น (Strict Wi-Fi Enforcement)',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: p.textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              'ป้องกันการลงเวลานอกพื้นที่สำนักงาน',
                              style: TextStyle(fontSize: 12, color: p.textMuted),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Align(
                            alignment: Alignment.centerRight,
                            child: ElevatedButton(
                              onPressed: _saving ? null : _save,
                              child: _saving
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Text('บันทึกการตั้งค่าลงเซิร์ฟเวอร์'),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ],
      );
  }

  Widget _buildOtStepDropdown() {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'เกณฑ์การนับชั่วโมง OT',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: p.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<int>(
          value: _otStepMinutes == 60 ? 60 : 30,
          isExpanded: true,
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          ),
          items: const [
            DropdownMenuItem(
              value: 30,
              child: Text(
                'ทุก 30 นาที (0.5 ชม., 1 ชม. ...)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            DropdownMenuItem(
              value: 60,
              child: Text(
                'ทุก 60 นาที (1 ชม., 2 ชม. ...)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _otStepMinutes = v);
          },
        ),
        const SizedBox(height: 4),
        Text(
          'เช่น 00:30–01:00 = 30 นาที, 00:30–01:30 = 1 ชม.',
          style: TextStyle(fontSize: 12, color: p.textMuted),
        ),
      ],
    );
  }

  Widget _buildTimeField({required String field}) {
    final p = context.palette;
    final value = field == 'start'
        ? _shiftStart
        : (field == 'end' ? _shiftEnd : _otStart);
    final label = field == 'start'
        ? 'เวลาเริ่มงานปกติ (Shift Start)'
        : (field == 'end'
            ? 'เวลาเลิกงานปกติ (Shift End)'
            : 'เวลาเริ่มคิดทำงานล่วงเวลา (OT Start)');
    final helper = field == 'start'
        ? 'เวลาเริ่มกะงานมาตรฐาน'
        : (field == 'end'
            ? 'เวลาสิ้นสุดกะงานมาตรฐาน'
            : 'เริ่มนับ OT ตั้งแต่เวลานี้เป็นต้นไป');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: p.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        InkWell(
          onTap: () => _pickTime(field: field),
          borderRadius: BorderRadius.circular(AppColors.radiusSm),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: p.bgSurface,
              borderRadius: BorderRadius.circular(AppColors.radiusSm),
              border: Border.all(color: p.borderStrong),
            ),
            child: Row(
              children: [
                Icon(Icons.access_time, size: 18, color: p.textMuted),
                const SizedBox(width: 8),
                Text(
                  '$value น.',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          helper,
          style: TextStyle(fontSize: 12, color: p.textMuted),
        ),
      ],
    );
  }
}
