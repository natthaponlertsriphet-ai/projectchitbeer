import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../routes/app_router.dart';
import '../../services/app_update_service.dart';
import '../widgets/app_card.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  String _initialsFor(UserModel user) {
    if (user.isAdmin) return 'AD';
    final code = user.empCode.trim();
    if (code.length >= 2) return code.substring(0, 2).toUpperCase();
    if (user.nameTh.trim().isNotEmpty) return user.nameTh.trim().characters.first;
    return 'EM';
  }

  Future<void> _confirmLogout() async {
    final p = context.palette;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.logout, color: p.statusAbsent, size: 22),
            const SizedBox(width: 8),
            const Text('ยืนยันการออกจากระบบ', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          ],
        ),
        content: Text(
          'คุณต้องการออกจากระบบและกลับไปยังหน้าเข้าสู่ระบบหรือไม่?',
          style: TextStyle(fontSize: 14, color: p.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: p.statusAbsent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ออกจากระบบ'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      ref.read(activeViewProvider.notifier).state = null;
      await ref.read(authProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    if (user == null) return const SizedBox.shrink();

    final p = context.palette;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionHeader(
          title: 'โปรไฟล์ (Profile)',
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'ข้อมูลบัญชีผู้ใช้',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.textPrimary),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: p.brandPrimary,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _initialsFor(user),
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: p.textInverse,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.nameTh,
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.textPrimary),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'รหัส: ${user.empCode} • ${user.position}',
                            style: TextStyle(fontSize: 13, color: p.textMuted),
                          ),
                          const SizedBox(height: 6),
                          AppPortalBadge(
                            isAdmin: user.isAdmin,
                            customLabel: user.isAdmin ? 'ADMINISTRATOR' : 'EMPLOYEE',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _readonlyField(context, 'อีเมลองค์กร', user.email.isNotEmpty ? user.email : '-'),
                const SizedBox(height: 12),
                _readonlyField(context, 'เบอร์โทรศัพท์ติดต่อ', user.phone.isNotEmpty ? user.phone : '-'),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => AppUpdateService.checkAndPrompt(
                        context,
                        showUpToDateMessage: true,
                      ),
                      icon: const Icon(Icons.system_update_outlined, size: 15),
                      label: const Text(
                        'อัพเดทเวอร์ชั่นใหม่ล่าสุด (v${AppUpdateService.currentVersion})',
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _confirmLogout,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: p.statusAbsentBg,
                        foregroundColor: p.statusAbsentText,
                        side: BorderSide(color: p.statusAbsentBorder),
                      ),
                      icon: const Icon(Icons.logout, size: 15),
                      label: const Text('ออกจากระบบ (Logout)', style: TextStyle(fontSize: 12.5)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _readonlyField(BuildContext context, String label, String value) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.textPrimary)),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: p.bgCanvas,
            borderRadius: BorderRadius.circular(AppColors.radiusSm),
            border: Border.all(color: p.borderStrong),
          ),
          child: Text(
            value,
            style: TextStyle(fontSize: 13.5, color: p.textPrimary),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
