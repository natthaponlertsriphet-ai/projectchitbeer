import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../providers/admin_providers.dart';
import '../../widgets/app_card.dart';
import 'admin_ui_helpers.dart';
import 'network_diagnostics_screen.dart';

class WifiNetworksScreen extends ConsumerStatefulWidget {
  const WifiNetworksScreen({super.key});

  @override
  ConsumerState<WifiNetworksScreen> createState() => _WifiNetworksScreenState();
}

class _WifiNetworksScreenState extends ConsumerState<WifiNetworksScreen> {
  Future<void> _openAddWifiModal() async {
    final ssidCtrl = TextEditingController();
    final publicIpCtrl = TextEditingController();
    final subnetCtrl = TextEditingController();
    final gatewayCtrl = TextEditingController();
    final locationCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool submitting = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              title: const Text('เพิ่มเครือข่าย Wi-Fi ที่อนุญาต'),
              content: SizedBox(
                width: 480,
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextFormField(
                          controller: ssidCtrl,
                          decoration: const InputDecoration(
                            labelText: 'ชื่อ Wi-Fi (SSID)',
                            hintText: 'เช่น CHITHOLE-BACKUP หรือ AIS-5G',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'กรุณากรอกชื่อ Wi-Fi (SSID)'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: publicIpCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Public IP ของ Wi-Fi สำรอง / สาขา (ไม่บังคับ)',
                            hintText: 'เช่น 49.228.xx.xx (เว้นว่างได้หากใช้เน็ตเส้นเดียวกับร้าน)',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: subnetCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Subnet IP Range (CIDR — ไม่บังคับ)',
                            hintText: 'เช่น 192.168.1.0/24',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: gatewayCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Gateway IP (ไม่บังคับ)',
                            hintText: 'เช่น 192.168.1.1',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: locationCtrl,
                          decoration: const InputDecoration(
                            labelText: 'ตำแหน่งที่ตั้ง / หมายเหตุ',
                            hintText: 'เช่น Wi-Fi สำรองร้าน หรือ สาขา 2',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.of(dialogCtx).pop(),
                  child: const Text('ยกเลิก'),
                ),
                ElevatedButton(
                  onPressed: submitting
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          setModalState(() => submitting = true);
                          try {
                            await ref
                                .read(adminWifiNetworksProvider.notifier)
                                .addNetwork(
                                  ssid: ssidCtrl.text.trim(),
                                  publicIp: publicIpCtrl.text.trim(),
                                  subnet: subnetCtrl.text.trim(),
                                  gateway: gatewayCtrl.text.trim(),
                                  location: locationCtrl.text.trim(),
                                );
                            if (dialogCtx.mounted) {
                              Navigator.of(dialogCtx).pop();
                            }
                            if (mounted) {
                              showAdminFeedback(
                                context,
                                'เพิ่มเครือข่าย Wi-Fi "${ssidCtrl.text.trim()}" เรียบร้อยแล้ว',
                              );
                            }
                          } catch (e) {
                            setModalState(() => submitting = false);
                            if (mounted) {
                              showAdminFeedback(
                                context,
                                'เพิ่มเครือข่ายไม่สำเร็จ: $e',
                                isError: true,
                              );
                            }
                          }
                        },
                  child: submitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('บันทึกเครือข่าย Wi-Fi'),
                ),
              ],
            );
          },
        );
      },
    );

    ssidCtrl.dispose();
    publicIpCtrl.dispose();
    subnetCtrl.dispose();
    gatewayCtrl.dispose();
    locationCtrl.dispose();
  }

  Future<void> _toggleActive(AdminWifiNetwork net) async {
    try {
      await ref.read(adminWifiNetworksProvider.notifier).toggleActive(net.id);
      if (mounted) {
        showAdminFeedback(
          context,
          net.isActive
              ? 'ระงับเครือข่าย "${net.ssid}" แล้ว'
              : 'เปิดใช้งานเครือข่าย "${net.ssid}" แล้ว',
        );
      }
    } catch (e) {
      if (mounted) {
        showAdminFeedback(context, 'อัปเดตสถานะไม่สำเร็จ: $e', isError: true);
      }
    }
  }

  Future<void> _confirmDelete(AdminWifiNetwork net) async {
    if (net.isProtected) {
      showAdminFeedback(
        context,
        'ไม่สามารถลบเครือข่ายหลัก chitholebrewing ได้',
        isError: true,
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันการลบเครือข่าย Wi-Fi'),
        content: Text('ยืนยันการลบเครือข่าย Wi-Fi "${net.ssid}" หรือไม่?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: context.palette.statusAbsent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('ลบ'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(adminWifiNetworksProvider.notifier).deleteNetwork(net.id);
      if (mounted) {
        showAdminFeedback(
          context,
          'ลบเครือข่าย Wi-Fi "${net.ssid}" เรียบร้อยแล้ว',
        );
      }
    } catch (e) {
      if (mounted) {
        showAdminFeedback(context, 'ลบเครือข่ายไม่สำเร็จ: $e', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final wifiAsync = ref.watch(adminWifiNetworksProvider);
    final networks = wifiAsync.valueOrNull ?? const <AdminWifiNetwork>[];
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= AppColors.mobileBreakpoint;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
          AdminPageHeader(
            title: 'จัดการเครือข่าย Wi-Fi ที่อนุญาต (Wi-Fi Networks)',
            actions: [
              ElevatedButton.icon(
                onPressed: _openAddWifiModal,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('เพิ่มเครือข่าย Wi-Fi'),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Protected Primary Network Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: p.statusNormalBg,
              borderRadius: BorderRadius.circular(AppColors.radiusMd),
              border: Border.all(color: p.statusNormalBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lock_outline, size: 18, color: p.statusNormalText),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'เครือข่ายหลักที่ได้รับการปกป้อง: chitholebrewing เป็นจุดลงเวลาหลักของสำนักงาน ไม่สามารถลบได้ (Admin สามารถเพิ่มหรือเปิด/ปิดเครือข่ายสำรองเพิ่มเติมได้)',
                    style: TextStyle(
                      fontSize: 13,
                      color: p.statusNormalText,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (wifiAsync.hasError) ...[
            AdminErrorBanner(
              message: wifiAsync.error.toString(),
              onRetry: () =>
                  ref.read(adminWifiNetworksProvider.notifier).refresh(),
            ),
            const SizedBox(height: 16),
          ],

          AppCard(
            child: wifiAsync.isLoading && networks.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(36),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : networks.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Center(
                          child: Text(
                            'ยังไม่มีรายการเครือข่าย Wi-Fi',
                            style: TextStyle(fontSize: 13.5, color: p.textMuted),
                          ),
                        ),
                      )
                    : isWide
                        ? _buildWifiTable(context, networks)
                        : _buildWifiCards(context, networks),
          ),
          const SizedBox(height: 16),

          // Live Network Diagnostics (Below Wi-Fi Networks List)
          const NetworkDiagnosticsScreen(embedded: true),
        ],
      );
  }

  Widget _buildWifiTable(
    BuildContext context,
    List<AdminWifiNetwork> networks,
  ) {
    final p = context.palette;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 820),
        child: DataTable(
          headingRowColor: WidgetStatePropertyAll(p.bgSubtle),
          columns: const [
            DataColumn(label: Text('ชื่อ Wi-Fi (SSID)')),
            DataColumn(label: Text('BSSID / MAC')),
            DataColumn(label: Text('Subnet IP (CIDR)')),
            DataColumn(label: Text('Gateway IP')),
            DataColumn(label: Text('ตำแหน่งที่ตั้ง')),
            DataColumn(label: Text('สถานะ')),
            DataColumn(label: Text('การจัดการ')),
          ],
          rows: networks.map((n) {
            return DataRow(
              cells: [
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        n.ssid,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if (n.isProtected) ...[
                        const SizedBox(width: 8),
                        const AppStatusBadge(
                          label: 'เครือข่ายหลัก',
                          tone: AppStatusTone.late,
                          fontSize: 10.5,
                        ),
                      ],
                    ],
                  ),
                ),
                DataCell(
                  Text(
                    n.bssid,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
                DataCell(
                  Text(
                    n.subnet,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
                DataCell(
                  Text(
                    n.gateway,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
                DataCell(Text(n.location)),
                DataCell(
                  AppStatusBadge(
                    label: n.isActive ? 'อนุญาต' : 'ระงับ',
                    tone: n.isActive
                        ? AppStatusTone.normal
                        : AppStatusTone.absent,
                    showDot: true,
                  ),
                ),
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton(
                        onPressed: () => _toggleActive(n),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                        ),
                        child: Text(
                          n.isActive ? 'ระงับ' : 'เปิดใช้',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      if (!n.isProtected) ...[
                        const SizedBox(width: 6),
                        OutlinedButton(
                          onPressed: () => _confirmDelete(n),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: p.statusAbsentText,
                            side: BorderSide(color: p.statusAbsentBorder),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            minimumSize: Size.zero,
                          ),
                          child: const Text('ลบ', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildWifiCards(
    BuildContext context,
    List<AdminWifiNetwork> networks,
  ) {
    final p = context.palette;
    return Column(
      children: networks.map((n) {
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
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          n.ssid,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: p.textPrimary,
                          ),
                        ),
                        if (n.isProtected)
                          const AppStatusBadge(
                            label: 'เครือข่ายหลัก',
                            tone: AppStatusTone.late,
                            fontSize: 10.5,
                          ),
                      ],
                    ),
                  ),
                  AppStatusBadge(
                    label: n.isActive ? 'อนุญาต' : 'ระงับ',
                    tone: n.isActive
                        ? AppStatusTone.normal
                        : AppStatusTone.absent,
                    showDot: true,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Subnet: ${n.subnet} • Gateway: ${n.gateway}',
                style: TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  color: p.textSecondary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${n.location} • BSSID: ${n.bssid}',
                style: TextStyle(fontSize: 12, color: p.textMuted),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => _toggleActive(n),
                    child: Text(n.isActive ? 'ระงับ' : 'เปิดใช้'),
                  ),
                  if (!n.isProtected) ...[
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () => _confirmDelete(n),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: p.statusAbsentText,
                        side: BorderSide(color: p.statusAbsentBorder),
                      ),
                      child: const Text('ลบ'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
