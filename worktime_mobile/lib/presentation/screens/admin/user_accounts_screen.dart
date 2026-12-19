import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../providers/admin_providers.dart';
import '../../widgets/app_card.dart';
import 'admin_ui_helpers.dart';

class UserAccountsScreen extends ConsumerStatefulWidget {
  const UserAccountsScreen({super.key});

  @override
  ConsumerState<UserAccountsScreen> createState() => _UserAccountsScreenState();
}

class _UserAccountsScreenState extends ConsumerState<UserAccountsScreen> {
  Future<void> _openUserModal({AdminUserAccount? existing}) async {
    final isEdit = existing != null;
    final usernameCtrl = TextEditingController(text: existing?.username ?? '');
    final empCodeCtrl = TextEditingController(text: existing?.empCode ?? '');
    final nameThCtrl = TextEditingController(text: existing?.nameTh ?? '');
    final passCtrl = TextEditingController();
    String role = existing?.role ?? 'employee';
    String status = existing?.status ?? 'active';
    bool obscurePass = true;
    bool submitting = false;
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              title: Text(
                isEdit ? 'แก้ไขบัญชีผู้ใช้และสิทธิ์' : 'สร้างบัญชีผู้ใช้ใหม่',
              ),
              content: SizedBox(
                width: 500,
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextFormField(
                          controller: usernameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'ชื่อผู้ใช้ (Username)',
                            hintText: 'เช่น hr_admin',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'กรุณาระบุชื่อผู้ใช้'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: empCodeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'รหัสพนักงาน (Emp Code)',
                            hintText: 'เช่น ADMIN-02 หรือ WT-001',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: nameThCtrl,
                          decoration: const InputDecoration(
                            labelText: 'ชื่อแสดงผล (Display Name)',
                            hintText: 'เช่น ผู้จัดการฝ่ายบุคคล',
                          ),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          value: role == 'admin' ? 'admin' : 'employee',
                          decoration: const InputDecoration(
                            labelText: 'บทบาท / สิทธิ์',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'admin',
                              child: Text('Admin (ผู้ดูแลระบบ)'),
                            ),
                            DropdownMenuItem(
                              value: 'employee',
                              child: Text('Employee (พนักงาน)'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) setModalState(() => role = v);
                          },
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          value: status == 'suspended' ? 'suspended' : 'active',
                          decoration: const InputDecoration(
                            labelText: 'สถานะบัญชี',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'active',
                              child: Text('Active (ใช้งานปกติ)'),
                            ),
                            DropdownMenuItem(
                              value: 'suspended',
                              child: Text('Suspended (ระงับการใช้งาน)'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) setModalState(() => status = v);
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: passCtrl,
                          obscureText: obscurePass,
                          decoration: InputDecoration(
                            labelText: 'รหัสผ่าน',
                            hintText: isEdit
                                ? 'กรอกรหัสผ่าน (เว้นว่างเมื่อแก้ไขเพื่อใช้รหัสเดิม)'
                                : 'กรอกรหัสผ่าน (เว้นว่างเพื่อใช้ชื่อผู้ใช้)',
                            suffixIcon: IconButton(
                              icon: Icon(
                                obscurePass
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 18,
                              ),
                              onPressed: () => setModalState(
                                () => obscurePass = !obscurePass,
                              ),
                            ),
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
                          final payload = <String, dynamic>{
                            'username': usernameCtrl.text.trim(),
                            'empCode': empCodeCtrl.text.trim(),
                            'nameTh': nameThCtrl.text.trim(),
                            'role': role,
                            'status': status,
                          };
                          final pass = passCtrl.text.trim();
                          if (pass.isNotEmpty) {
                            payload['password'] = pass;
                          }
                          try {
                            final notifier =
                                ref.read(adminUsersProvider.notifier);
                            if (isEdit) {
                              await notifier.updateUser(existing.id, payload);
                            } else {
                              await notifier.createUser(payload);
                            }
                            if (dialogCtx.mounted) {
                              Navigator.of(dialogCtx).pop();
                            }
                            if (mounted) {
                              showAdminFeedback(
                                context,
                                isEdit
                                    ? 'อัปเดตบัญชีผู้ใช้เรียบร้อยแล้ว'
                                    : 'สร้างบัญชีผู้ใช้ใหม่เรียบร้อยแล้ว',
                              );
                            }
                          } catch (e) {
                            setModalState(() => submitting = false);
                            if (mounted) {
                              showAdminFeedback(
                                context,
                                'บันทึกบัญชีผู้ใช้ไม่สำเร็จ: $e',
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
                      : const Text('บันทึกบัญชีผู้ใช้'),
                ),
              ],
            );
          },
        );
      },
    );

    usernameCtrl.dispose();
    empCodeCtrl.dispose();
    nameThCtrl.dispose();
    passCtrl.dispose();
  }

  Future<void> _confirmDelete(AdminUserAccount user) async {
    if (user.isPrimaryAdmin) {
      showAdminFeedback(
        context,
        'ไม่สามารถลบบัญชีผู้ดูแลระบบหลักได้',
        isError: true,
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันการลบบัญชีผู้ใช้'),
        content: Text(
          'ต้องการลบบัญชีผู้ใช้ "${user.username}" ออกจากระบบหรือไม่?',
        ),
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
      await ref.read(adminUsersProvider.notifier).deleteUser(user.id);
      if (mounted) {
        showAdminFeedback(
          context,
          'ลบบัญชีผู้ใช้ "${user.username}" เรียบร้อยแล้ว',
        );
      }
    } catch (e) {
      if (mounted) {
        showAdminFeedback(
          context,
          'ลบบัญชีผู้ใช้ไม่สำเร็จ: $e',
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final usersAsync = ref.watch(adminUsersProvider);
    final users = usersAsync.valueOrNull ?? const <AdminUserAccount>[];
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= AppColors.mobileBreakpoint;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
          AdminPageHeader(
            title: 'จัดการบัญชีผู้ใช้และสิทธิ์ (User Accounts & Permissions)',
            actions: [
              ElevatedButton.icon(
                onPressed: () => _openUserModal(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('สร้างบัญชีผู้ใช้ใหม่'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (usersAsync.hasError) ...[
            AdminErrorBanner(
              message: usersAsync.error.toString(),
              onRetry: () => ref.read(adminUsersProvider.notifier).refresh(),
            ),
            const SizedBox(height: 16),
          ],
          AppCard(
            child: usersAsync.isLoading && users.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(36),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : users.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Center(
                          child: Text(
                            'ยังไม่มีบัญชีผู้ใช้งาน',
                            style: TextStyle(fontSize: 13.5, color: p.textMuted),
                          ),
                        ),
                      )
                    : isWide
                        ? _buildUsersTable(context, users)
                        : _buildUsersCards(context, users),
          ),
        ],
      );
  }

  Widget _buildUsersTable(
    BuildContext context,
    List<AdminUserAccount> users,
  ) {
    final p = context.palette;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 820),
        child: DataTable(
          headingRowColor: WidgetStatePropertyAll(p.bgSubtle),
          columns: const [
            DataColumn(label: Text('ชื่อผู้ใช้ (Username)')),
            DataColumn(label: Text('รหัสพนักงาน / ชื่อ')),
            DataColumn(label: Text('บทบาท / สิทธิ์')),
            DataColumn(label: Text('สถานะ')),
            DataColumn(label: Text('เข้าสู่ระบบล่าสุด')),
            DataColumn(label: Text('การจัดการ')),
          ],
          rows: users.map((u) {
            return DataRow(
              cells: [
                DataCell(
                  Text(
                    u.username,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                DataCell(
                  Text(
                    '${u.nameTh.isNotEmpty ? u.nameTh : '-'} (${u.empCode.isNotEmpty ? u.empCode : '-'})',
                  ),
                ),
                DataCell(
                  AppPortalBadge(
                    isAdmin: u.role == 'admin',
                    customLabel: u.role.toUpperCase(),
                  ),
                ),
                DataCell(
                  AppStatusBadge(
                    label: u.isSuspended ? 'ระงับการใช้งาน' : 'ใช้งานอยู่',
                    tone: u.isSuspended
                        ? AppStatusTone.absent
                        : AppStatusTone.normal,
                    showDot: true,
                  ),
                ),
                DataCell(
                  Text(
                    u.lastLogin,
                    style: TextStyle(fontSize: 12, color: p.textMuted),
                  ),
                ),
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton(
                        onPressed: () => _openUserModal(existing: u),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                        ),
                        child: const Text('แก้ไขสิทธิ์ / รหัส',
                            style: TextStyle(fontSize: 12)),
                      ),
                      if (!u.isPrimaryAdmin) ...[
                        const SizedBox(width: 6),
                        OutlinedButton(
                          onPressed: () => _confirmDelete(u),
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

  Widget _buildUsersCards(
    BuildContext context,
    List<AdminUserAccount> users,
  ) {
    final p = context.palette;
    return Column(
      children: users.map((u) {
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
                          u.username,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: p.textPrimary,
                          ),
                        ),
                        Text(
                          '${u.nameTh.isNotEmpty ? u.nameTh : '-'} (${u.empCode.isNotEmpty ? u.empCode : '-'})',
                          style: TextStyle(fontSize: 12, color: p.textMuted),
                        ),
                      ],
                    ),
                  ),
                  AppPortalBadge(
                    isAdmin: u.role == 'admin',
                    customLabel: u.role.toUpperCase(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppStatusBadge(
                    label: u.isSuspended ? 'ระงับการใช้งาน' : 'ใช้งานอยู่',
                    tone: u.isSuspended
                        ? AppStatusTone.absent
                        : AppStatusTone.normal,
                    showDot: true,
                  ),
                  Text(
                    'เข้าสู่ระบบล่าสุด: ${u.lastLogin}',
                    style: TextStyle(fontSize: 12, color: p.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => _openUserModal(existing: u),
                    child: const Text('แก้ไขสิทธิ์ / รหัส'),
                  ),
                  if (!u.isPrimaryAdmin) ...[
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () => _confirmDelete(u),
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
