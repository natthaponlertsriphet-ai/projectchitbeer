import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../providers/attendance_provider.dart';
import '../../../providers/network_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../services/app_config_service.dart';
import '../../widgets/app_card.dart';

class NetworkDiagnosticsScreen extends ConsumerStatefulWidget {
  final bool embedded;

  const NetworkDiagnosticsScreen({super.key, this.embedded = false});

  @override
  ConsumerState<NetworkDiagnosticsScreen> createState() =>
      _NetworkDiagnosticsScreenState();
}

class _NetworkDiagnosticsScreenState
    extends ConsumerState<NetworkDiagnosticsScreen> {
  String _serverUrl = AppConfigService.defaultServerUrl;

  @override
  void initState() {
    super.initState();
    _loadServerUrl();
  }

  Future<void> _loadServerUrl() async {
    final url = await AppConfigService.getServerUrl();
    if (mounted) {
      setState(() => _serverUrl = url);
    }
  }

  Future<void> _showServerConfigDialog() async {
    final p = context.palette;
    final controller = TextEditingController(text: _serverUrl);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('ตั้งค่า Server URL'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ระบุ IP ของเครื่อง Server ที่รันระบบ CHIT HOLDING ในวง Wi-Fi "chitholebrewing"',
              style: TextStyle(fontSize: 12, color: p.textMuted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                labelText: 'Server URL',
                hintText: 'http://192.168.1.100:3000',
              ),
              keyboardType: TextInputType.url,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('บันทึก'),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty) {
      await AppConfigService.setServerUrl(result);
      final cleaned = result.replaceAll(RegExp(r'/+$'), '');
      if (mounted) {
        setState(() => _serverUrl = cleaned);
      }
      await ref.read(networkProvider.notifier).refreshNetwork();
      ref.invalidate(workSettingsProvider);
      await ref.read(attendanceProvider.notifier).refreshHistory();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('บันทึก Server URL: $cleaned แล้ว')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final netState = ref.watch(networkProvider);
    final isAuthWifi = netState.status.isAuthorizedWifi;

    final card = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'การตรวจจับเครือข่ายปัจจุบัน',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const AppStatusBadge(
                    label: 'LIVE CHECK',
                    tone: AppStatusTone.normal,
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    ref.read(networkProvider.notifier).refreshNetwork(),
                style: OutlinedButton.styleFrom(
                  backgroundColor: p.bgSurface,
                  foregroundColor: p.textPrimary,
                  side: BorderSide(color: p.borderStrong),
                ),
                icon: const Icon(Icons.refresh, size: 15),
                label: const Text(
                  'ตรวจจับสถานะเครือข่ายสด',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _diagRow(
            context,
            'สถานะ Wi-Fi',
            isAuthWifi ? 'ได้รับอนุญาต (VERIFIED)' : 'ไม่อนุญาต (BLOCKED)',
            valueColor:
                isAuthWifi ? p.statusNormalText : p.statusAbsentText,
          ),
          _diagRow(context, 'SSID ปัจจุบัน', netState.status.ssid),
          _diagRow(
            context,
            'IP อุปกรณ์',
            netState.status.clientIp,
            mono: true,
          ),
          _diagRow(
            context,
            'Subnet',
            netState.status.subnet,
            mono: true,
          ),
          _diagRow(
            context,
            'ตำแหน่ง',
            netState.status.location.isNotEmpty
                ? netState.status.location
                : '-',
          ),
          InkWell(
            onTap: _showServerConfigDialog,
            borderRadius: BorderRadius.circular(AppColors.radiusSm),
            child: _diagRow(
              context,
              'Server URL (แตะเพื่อแก้ไข)',
              _serverUrl,
              mono: true,
            ),
          ),
          if (netState.status.message.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: p.bgCanvas,
                borderRadius: BorderRadius.circular(AppColors.radiusSm),
                border: Border.all(color: p.borderSubtle),
              ),
              child: Text(
                netState.status.message,
                style: TextStyle(fontSize: 12, color: p.textSecondary),
              ),
            ),
          ],
        ],
      ),
    );

    if (widget.embedded) return card;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionHeader(
          title: 'ตรวจสอบเครือข่าย (Network Diagnostics)',
          subtitle:
              'สถานะการเชื่อมต่อ Wi-Fi ปัจจุบันและการตรวจสอบเครือข่ายของอุปกรณ์ (เฉพาะผู้ดูแลระบบ)',
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: card,
        ),
      ],
    );
  }

  Widget _diagRow(
    BuildContext context,
    String label,
    String value, {
    bool mono = false,
    Color? valueColor,
  }) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: TextStyle(fontSize: 12.5, color: p.textMuted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                fontFamily: mono ? 'monospace' : null,
                color: valueColor ?? p.textPrimary,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}
