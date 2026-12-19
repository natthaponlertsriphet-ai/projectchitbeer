import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_colors.dart';
import '../../models/attendance_model.dart';
import '../../models/work_settings_model.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/network_provider.dart';
import '../../providers/settings_provider.dart';
import '../widgets/app_card.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  late Timer _timer;
  DateTime _currentTime = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(_syncAllOnFocus);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          _currentTime = DateTime.now();
        });
      }
    });
  }

  void _syncAllOnFocus() {
    if (!mounted) return;
    ref.read(attendanceProvider.notifier).refreshHistory();
    ref.read(networkProvider.notifier).refreshNetwork();
    ref.invalidate(workSettingsProvider);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncAllOnFocus();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer.cancel();
    super.dispose();
  }

  int _computeLiveCumulativeMinutes(AttendanceState attState) {
    final completedMins = attState.todaySessions.isNotEmpty
        ? AttendanceNotifier.sumCompletedSessionMinutes(attState.todaySessions)
        : attState.todayWorkMinutes;

    if (attState.hasOpenSession && attState.activeCheckIn != null) {
      final elapsed = _currentTime.difference(attState.activeCheckIn!).inMinutes;
      return completedMins + (elapsed > 0 ? elapsed : 0);
    }
    return attState.todayWorkMinutes > completedMins
        ? attState.todayWorkMinutes
        : completedMins;
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    if (user == null) return const SizedBox.shrink();

    final p = context.palette;
    final netState = ref.watch(networkProvider);
    final attState = ref.watch(attendanceProvider);
    final workSettings = ref.watch(workSettingsProvider).valueOrNull ?? WorkSettings.defaults();
    final isCompactPhone = MediaQuery.sizeOf(context).width <= 480;
    final isMobile = MediaQuery.sizeOf(context).width <= AppColors.mobileBreakpoint;

    // Listen for error/success messages
    ref.listen<AttendanceState>(attendanceProvider, (prev, next) {
      if (next.errorMessage != null && prev?.errorMessage != next.errorMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next.errorMessage!),
            backgroundColor: p.statusAbsent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else if (next.successMessage != null && prev?.successMessage != next.successMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next.successMessage!),
            backgroundColor: p.statusNormal,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    });

    final timeFormat = DateFormat('HH:mm:ss');
    DateFormat dateFormat;
    try {
      dateFormat = DateFormat('EEEEที่ d MMMM yyyy', 'th');
    } catch (_) {
      dateFormat = DateFormat('EEEE, d MMMM yyyy');
    }

    final isAuthWifi = netState.status.isAuthorizedWifi;
    final hasOpen = attState.hasOpenSession;
    final sessionCount = attState.sessionCount;
    final liveTotalMins = _computeLiveCumulativeMinutes(attState);
    final liveTotalStr = formatWorkDuration(workMinutes: liveTotalMins);

    // Circular Button State matching css/worktime.css:1266-1347
    late final Color btnBg;
    late final Color btnFg;
    late final Color btnRing;
    late final String roundBadgeText;
    late final String btnTitle;
    late final String btnSubtitle;
    late final String actionHint;

    if (!isAuthWifi) {
      btnBg = p.statusAbsent;
      btnFg = Colors.white;
      btnRing = p.statusAbsent.withValues(alpha: 0.14);
      roundBadgeText = 'BLOCKED';
      btnTitle = 'ต้องเชื่อมต่อ Wi-Fi';
      btnSubtitle = 'แตะเพื่อดูรายละเอียด';
      actionHint = 'ไม่อนุญาตให้ลงเวลานอกเครือข่ายบริษัท (${netState.status.ssid})';
    } else if (hasOpen) {
      btnBg = const Color(0xFFD97706);
      btnFg = Colors.white;
      btnRing = const Color(0xFFF59E0B).withValues(alpha: 0.16);
      roundBadgeText = 'รอบที่ $sessionCount';
      btnTitle = 'ลงเวลาออกงาน';
      final activeInStr = attState.activeCheckIn != null
          ? DateFormat('HH:mm:ss').format(attState.activeCheckIn!)
          : '--:--:--';
      btnSubtitle = 'เข้างาน $activeInStr';
      actionHint = 'กำลังทำงานรอบที่ $sessionCount · กดเพื่อบันทึกเวลาออกงาน';
    } else if (sessionCount == 0) {
      btnBg = p.brandPrimary;
      btnFg = p.textInverse;
      btnRing = p.isDark
          ? const Color(0xFFF8FAFC).withValues(alpha: 0.08)
          : const Color(0xFF1E232A).withValues(alpha: 0.06);
      roundBadgeText = 'รอบที่ 1';
      btnTitle = 'ลงเวลาเข้างาน';
      btnSubtitle = 'เริ่มบันทึกเวลาเข้างาน';
      actionHint =
          'กะทำงาน ${workSettings.shiftStartTime} – ${workSettings.shiftEndTime} น. (สายหลัง ${workSettings.lateThresholdTime} น.)';
    } else {
      btnBg = const Color(0xFF059669);
      btnFg = Colors.white;
      btnRing = const Color(0xFF10B981).withValues(alpha: 0.16);
      roundBadgeText = 'รอบที่ ${sessionCount + 1}';
      btnTitle = 'ลงเวลาเข้างานรอบที่ ${sessionCount + 1}';
      btnSubtitle = 'รวม $liveTotalStr';
      actionHint = 'รวมวันนี้แล้ว $liveTotalStr · กดเพื่อลงเวลาเข้างานรอบถัดไป';
    }

    final checkInStr = attState.checkInTime != null
        ? DateFormat('HH:mm:ss').format(attState.checkInTime!)
        : '--:--:--';
    final checkOutStr = attState.checkOutTime != null
        ? DateFormat('HH:mm:ss').format(attState.checkOutTime!)
        : '--:--:--';

    String statusLabel = 'ยังไม่ได้ลงเวลา';
    AppStatusTone statusTone = AppStatusTone.neutral;
    if (attState.todaySessions.isNotEmpty) {
      if (attState.todayStatus == AttendanceStatus.late) {
        final lateText = attState.history.isNotEmpty
            ? attState.history.first.formattedLateDuration
            : '';
        statusLabel = lateText.isNotEmpty ? 'มาสาย $lateText' : 'มาสาย';
        statusTone = AppStatusTone.late;
      } else {
        statusLabel = hasOpen ? 'กำลังทำงาน' : 'ปกติ';
        statusTone = AppStatusTone.normal;
      }
    }

    final circleSize = isCompactPhone ? 164.0 : 196.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionHeader(
          title: 'ลงเวลาเข้า–ออกงาน',
          subtitle: 'บันทึกเวลาทำงานผ่านเครือข่าย Wi-Fi บริษัทที่ได้รับอนุญาตเท่านั้น',
          centered: true,
        ),

        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Container(
              padding: EdgeInsets.fromLTRB(
                isCompactPhone ? 18 : 28,
                isCompactPhone ? 26 : 36,
                isCompactPhone ? 18 : 28,
                28,
              ),
              decoration: BoxDecoration(
                color: p.bgSurface,
                borderRadius: BorderRadius.circular(AppColors.radiusXl),
                border: Border.all(color: p.borderSubtle),
                boxShadow: p.shadowElevated,
              ),
              child: Column(
                children: [
                  // Digital Clock (.checkin-clock-display)
                  Text(
                    timeFormat.format(_currentTime),
                    style: TextStyle(
                      fontSize: isCompactPhone ? 40 : 54,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1.5,
                      height: 1.05,
                      color: p.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Date (.checkin-date-display)
                  Text(
                    dateFormat.format(_currentTime),
                    style: TextStyle(fontSize: 14, color: p.textMuted),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),

                  // Network Banner Pill (.checkin-network-banner)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                    decoration: BoxDecoration(
                      color: isAuthWifi ? p.statusNormalBg : p.statusAbsentBg,
                      borderRadius: BorderRadius.circular(AppColors.radiusFull),
                      border: Border.all(
                        color: isAuthWifi ? p.statusNormalBorder : p.statusAbsentBorder,
                      ),
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Icon(
                          isAuthWifi ? Icons.wifi : Icons.wifi_off,
                          size: 15,
                          color: isAuthWifi ? p.statusNormalText : p.statusAbsentText,
                        ),
                        Text(
                          isAuthWifi
                              ? 'เชื่อมต่อ Wi-Fi: ${netState.status.ssid} (IP: ${netState.status.clientIp})'
                              : 'เครือข่ายภายนอก (ไม่ได้รับอนุญาต)',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: isAuthWifi ? p.statusNormalText : p.statusAbsentText,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 26),

                  // Circular Main Action Button (.btn-checkin-main)
                  GestureDetector(
                    onTap: attState.isLoading
                        ? null
                        : () async {
                            var currentNet = ref.read(networkProvider);
                            if (!currentNet.status.isAuthorizedWifi) {
                              await ref.read(networkProvider.notifier).refreshNetwork();
                              if (!context.mounted) return;
                              currentNet = ref.read(networkProvider);
                            }
                            if (!currentNet.status.isAuthorizedWifi) {
                              _showUnauthorizedDialog(context, currentNet);
                              return;
                            }
                            final latestAtt = ref.read(attendanceProvider);
                            if (latestAtt.hasOpenSession) {
                              _showConfirmCheckoutDialog(
                                context,
                                latestAtt,
                                formatWorkDuration(
                                  workMinutes: _computeLiveCumulativeMinutes(latestAtt),
                                ),
                              );
                            } else {
                              ref.read(attendanceProvider.notifier).checkIn();
                            }
                          },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: circleSize,
                      height: circleSize,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                      decoration: BoxDecoration(
                        color: attState.isLoading ? p.bgTertiary : btnBg,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: btnRing,
                            blurRadius: 0,
                            spreadRadius: 10,
                          ),
                          BoxShadow(
                            color: Colors.black.withValues(alpha: p.isDark ? 0.55 : 0.18),
                            blurRadius: 32,
                            offset: const Offset(0, 16),
                          ),
                        ],
                      ),
                      child: attState.isLoading
                          ? Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2.8,
                                color: btnFg,
                              ),
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: (!hasOpen && sessionCount == 0 && isAuthWifi && p.isDark)
                                        ? const Color(0x29090C10)
                                        : Colors.white.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(AppColors.radiusFull),
                                  ),
                                  child: Text(
                                    roundBadgeText,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: btnFg,
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Icon(
                                  !isAuthWifi
                                      ? Icons.wifi_off
                                      : (hasOpen ? Icons.logout : Icons.access_time),
                                  size: isCompactPhone ? 24 : 30,
                                  color: btnFg,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  btnTitle,
                                  style: TextStyle(
                                    fontSize: isCompactPhone ? 15 : 16.5,
                                    fontWeight: FontWeight.w700,
                                    color: btnFg,
                                    height: 1.2,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  btnSubtitle,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: btnFg.withValues(alpha: 0.9),
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Action Hint (.checkin-action-hint)
                  Text(
                    actionHint,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: p.textMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),

                  // 4-Column Summary Bar (.checkin-status-summary-bar)
                  Container(
                    padding: const EdgeInsets.only(top: 20),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: p.borderSubtle)),
                    ),
                    child: isMobile
                        ? Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(child: _summaryCol(context, 'เข้างานครั้งแรก', checkInStr)),
                                  Expanded(child: _summaryCol(context, 'ออกงานล่าสุด', checkOutStr)),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(child: _summaryCol(context, 'รวมเวลาทำงานวันนี้', liveTotalStr)),
                                  Expanded(
                                    child: Column(
                                      children: [
                                        Text('สถานะวันนี้', style: TextStyle(fontSize: 11.5, color: p.textMuted)),
                                        const SizedBox(height: 4),
                                        AppStatusBadge(label: statusLabel, tone: statusTone),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              Expanded(child: _summaryCol(context, 'เข้างานครั้งแรก', checkInStr)),
                              Expanded(child: _summaryCol(context, 'ออกงานล่าสุด', checkOutStr)),
                              Expanded(child: _summaryCol(context, 'รวมเวลาทำงานวันนี้', liveTotalStr)),
                              Expanded(
                                child: Column(
                                  children: [
                                    Text('สถานะวันนี้', style: TextStyle(fontSize: 11.5, color: p.textMuted)),
                                    const SizedBox(height: 4),
                                    AppStatusBadge(label: statusLabel, tone: statusTone),
                                  ],
                                ),
                              ),
                            ],
                          ),
                  ),

                  // Today's Multi-Round Breakdown Panel (.today-sessions-panel)
                  Container(
                    margin: const EdgeInsets.only(top: 20),
                    padding: const EdgeInsets.only(top: 18),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: p.borderSubtle)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            Text(
                              'รอบการลงเวลาวันนี้',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: p.textSecondary,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                              decoration: BoxDecoration(
                                color: liveTotalMins > 0 ? p.statusNormalBg : p.bgSubtle,
                                borderRadius: BorderRadius.circular(AppColors.radiusFull),
                                border: Border.all(
                                  color: liveTotalMins > 0 ? p.statusNormalBorder : p.borderSubtle,
                                ),
                              ),
                              child: Text(
                                'รวมเวลาทำงานวันนี้ ($sessionCount รอบ): $liveTotalStr',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: liveTotalMins > 0 ? p.statusNormalText : p.textPrimary,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (attState.todaySessions.isEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: p.bgCanvas,
                              borderRadius: BorderRadius.circular(AppColors.radiusSm),
                              border: Border.all(color: p.borderSubtle),
                            ),
                            child: Text(
                              'ยังไม่มีรายการลงเวลาสำหรับวันนี้',
                              style: TextStyle(fontSize: 12.5, color: p.textMuted),
                              textAlign: TextAlign.center,
                            ),
                          )
                        else
                          ...attState.todaySessions.map((session) {
                            final inStr = session.checkIn != null
                                ? DateFormat('HH:mm:ss').format(session.checkIn!)
                                : '--:--:--';
                            final outStr = session.isOpen
                                ? 'กำลังทำงาน...'
                                : (session.checkOut != null
                                    ? DateFormat('HH:mm:ss').format(session.checkOut!)
                                    : '--:--:--');

                            String durStr;
                            if (session.isOpen && session.checkIn != null) {
                              final elapsed = _currentTime.difference(session.checkIn!).inMinutes;
                              durStr = formatWorkDuration(workMinutes: elapsed > 0 ? elapsed : 0);
                            } else {
                              durStr = session.formattedDuration;
                            }

                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: session.isOpen ? p.statusLateBg : p.bgCanvas,
                                borderRadius: BorderRadius.circular(AppColors.radiusMd),
                                border: Border.all(
                                  color: session.isOpen ? p.statusLateBorder : p.borderSubtle,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: session.isOpen ? p.statusLate : p.bgSurface,
                                      borderRadius: BorderRadius.circular(AppColors.radiusFull),
                                      border: Border.all(
                                        color: session.isOpen ? p.statusLate : p.borderStrong,
                                      ),
                                    ),
                                    child: Text(
                                      'ครั้งที่ ${session.round}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: session.isOpen ? Colors.white : p.textPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      '$inStr – $outStr',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: session.isOpen ? p.statusLateText : p.textPrimary,
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    durStr,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: session.isOpen ? p.statusLateText : p.textPrimary,
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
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

  Widget _summaryCol(BuildContext context, String label, String value) {
    final p = context.palette;
    return Column(
      children: [
        Text(label, style: TextStyle(fontSize: 11.5, color: p.textMuted)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: p.textPrimary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  void _showUnauthorizedDialog(BuildContext context, NetworkState netState) {
    final p = context.palette;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.wifi_off, color: p.statusAbsent, size: 22),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'ไม่อนุญาตให้ลงเวลานอกเครือข่ายบริษัท',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'นโยบายความปลอดภัย: ต้องเชื่อมต่อ Wi-Fi หลักของบริษัท chitholebrewing จึงจะสามารถบันทึกเวลา Check-in และ Check-out ได้',
              style: TextStyle(fontSize: 13.5, color: p.textSecondary),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.statusAbsentBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: p.statusAbsentBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• เครือข่ายที่ตรวจพบ: ${netState.status.ssid}',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.statusAbsentText),
                  ),
                  Text(
                    '• IP ที่ตรวจพบ: ${netState.status.clientIp}',
                    style: TextStyle(fontSize: 12.5, color: p.statusAbsentText),
                  ),
                  if (netState.status.message.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      netState.status.message,
                      style: TextStyle(fontSize: 12, color: p.statusAbsentText),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ตกลง'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(networkProvider.notifier).refreshNetwork();
            },
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('ตรวจจับ Wi-Fi ใหม่'),
          ),
        ],
      ),
    );
  }

  void _showConfirmCheckoutDialog(
    BuildContext context,
    AttendanceState attState,
    String liveTotalStr,
  ) {
    final p = context.palette;
    final openSession = attState.todaySessions.isNotEmpty
        ? attState.todaySessions.last
        : null;
    final roundNum = openSession?.round ?? 1;
    final inTime = openSession?.checkIn != null
        ? DateFormat('HH:mm:ss').format(openSession!.checkIn!)
        : '-';
    final nowStr = DateFormat('HH:mm:ss').format(DateTime.now());

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.logout_rounded, color: p.statusLate, size: 22),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'ยืนยันการลงเวลาออกงาน',
                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'คุณแน่ใจหรือไม่ที่จะลงเวลาออกงาน?',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: p.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.bgCanvas,
                borderRadius: BorderRadius.circular(AppColors.radiusSm),
                border: Border.all(color: p.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'รอบการทำงาน: รอบที่ $roundNum',
                    style: TextStyle(fontSize: 13, color: p.textSecondary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'เวลาเข้างาน: $inTime น.',
                    style: TextStyle(
                      fontSize: 13,
                      color: p.textSecondary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'เวลาออกงานปัจจุบัน: $nowStr น.',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'รวมเวลาทำงานวันนี้: $liveTotalStr',
                    style: TextStyle(fontSize: 13, color: p.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(attendanceProvider.notifier).checkOut();
            },
            child: const Text('ยืนยันลงเวลาออกงาน'),
          ),
        ],
      ),
    );
  }
}
