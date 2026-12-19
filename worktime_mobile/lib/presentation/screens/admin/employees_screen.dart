import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../providers/admin_providers.dart';
import '../../widgets/app_card.dart';
import 'admin_ui_helpers.dart';

class EmployeesScreen extends ConsumerStatefulWidget {
  const EmployeesScreen({super.key});

  @override
  ConsumerState<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends ConsumerState<EmployeesScreen> {
  final _searchCtrl = TextEditingController();
  String _searchTerm = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openEmployeeModal({AdminEmployee? existing}) async {
    final isEdit = existing != null;
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final nameThCtrl = TextEditingController(text: existing?.nameTh ?? '');
    final nameEnCtrl = TextEditingController(text: existing?.nameEn ?? '');
    final posCtrl = TextEditingController(text: existing?.position ?? '');
    final emailCtrl = TextEditingController(
      text: (existing == null || existing.email == '-' || existing.email.isEmpty)
          ? ''
          : existing.email,
    );
    final phoneCtrl = TextEditingController(
      text: (existing == null || existing.phone == '-' || existing.phone.isEmpty)
          ? ''
          : existing.phone,
    );
    final passCtrl = TextEditingController();
    bool obscurePass = true;
    bool submitting = false;
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final p = ctx.palette;
            return AlertDialog(
              title: Text(isEdit ? 'แก้ไขข้อมูลพนักงาน' : 'เพิ่มพนักงานใหม่'),
              content: SizedBox(
                width: 520,
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: codeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'รหัสพนักงาน (ใช้เป็น Login ID)',
                            hintText: 'เช่น WT-001',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'กรุณาระบุรหัสพนักงาน'
                              : null,
                        ),
                        TextFormField(
                          controller: nameThCtrl,
                          decoration: const InputDecoration(
                            labelText: 'ชื่อ - สกุล (ภาษาไทย)',
                            hintText: 'ชื่อจริง นามสกุล',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'กรุณาระบุชื่อภาษาไทย'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: nameEnCtrl,
                          decoration: const InputDecoration(
                            labelText: 'ชื่อ - สกุล (English)',
                            hintText: 'Firstname Lastname',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'กรุณาระบุชื่อภาษาอังกฤษ'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: posCtrl,
                          decoration: const InputDecoration(
                            labelText: 'ตำแหน่ง',
                            hintText: 'เช่น Software Engineer',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'กรุณาระบุตำแหน่ง'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'อีเมล (ไม่บังคับ)',
                            hintText: 'เช่น name@worktime.corp (เว้นว่างได้)',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: phoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'เบอร์โทรติดต่อ (ไม่บังคับ)',
                            hintText: 'เช่น 081-234-5678 (เว้นว่างได้)',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: passCtrl,
                          obscureText: obscurePass,
                          decoration: InputDecoration(
                            labelText: 'รหัสผ่านเข้าสู่ระบบพนักงาน',
                            hintText: isEdit
                                ? 'เว้นว่างเมื่อแก้ไขเพื่อคงรหัสเดิม'
                                : 'เว้นว่างเมื่อเพิ่มใหม่เพื่อใช้รหัสพนักงาน',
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
                        const SizedBox(height: 6),
                        Text(
                          'พนักงานสามารถใช้รหัสพนักงาน (ID) และรหัสผ่านนี้เพื่อเข้าสู่ระบบได้ทันที',
                          style: TextStyle(fontSize: 11.5, color: p.textMuted),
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
                            'code': codeCtrl.text.trim(),
                            'nameTh': nameThCtrl.text.trim(),
                            'nameEn': nameEnCtrl.text.trim(),
                            'position': posCtrl.text.trim(),
                            'email': emailCtrl.text.trim(),
                            'phone': phoneCtrl.text.trim(),
                          };
                          final pass = passCtrl.text.trim();
                          if (pass.isNotEmpty) {
                            payload['password'] = pass;
                          }
                          try {
                            final notifier =
                                ref.read(adminEmployeesProvider.notifier);
                            if (isEdit) {
                              await notifier.updateEmployee(
                                existing.id,
                                payload,
                              );
                            } else {
                              await notifier.addEmployee(payload);
                            }
                            if (dialogCtx.mounted) {
                              Navigator.of(dialogCtx).pop();
                            }
                            if (mounted) {
                              showAdminFeedback(
                                context,
                                isEdit
                                    ? 'แก้ไขข้อมูลพนักงานเรียบร้อยแล้ว'
                                    : 'เพิ่มพนักงานใหม่เรียบร้อยแล้ว',
                              );
                            }
                          } catch (e) {
                            setModalState(() => submitting = false);
                            if (mounted) {
                              showAdminFeedback(
                                context,
                                'บันทึกข้อมูลไม่สำเร็จ: $e',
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
                      : const Text('บันทึกข้อมูลพนักงาน'),
                ),
              ],
            );
          },
        );
      },
    );

    codeCtrl.dispose();
    nameThCtrl.dispose();
    nameEnCtrl.dispose();
    posCtrl.dispose();
    emailCtrl.dispose();
    phoneCtrl.dispose();
    passCtrl.dispose();
  }

  Future<void> _confirmDelete(AdminEmployee emp) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันการลบข้อมูลพนักงาน'),
        content: Text(
          'ต้องการลบข้อมูลพนักงาน "${emp.nameTh}" (${emp.code}) ออกจากระบบหรือไม่?',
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
      await ref.read(adminEmployeesProvider.notifier).deleteEmployee(emp.id);
      if (mounted) {
        showAdminFeedback(context, 'ลบพนักงาน "${emp.nameTh}" เรียบร้อยแล้ว');
      }
    } catch (e) {
      if (mounted) {
        showAdminFeedback(context, 'ลบพนักงานไม่สำเร็จ: $e', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final employeesAsync = ref.watch(adminEmployeesProvider);
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= AppColors.mobileBreakpoint;

    final allEmployees = employeesAsync.valueOrNull ?? const <AdminEmployee>[];
    final q = _searchTerm.trim().toLowerCase();
    final filtered = allEmployees.where((e) {
      final matchSearch = q.isEmpty ||
          e.nameTh.toLowerCase().contains(q) ||
          e.nameEn.toLowerCase().contains(q) ||
          e.code.toLowerCase().contains(q) ||
          e.phone.toLowerCase().contains(q);
      return matchSearch;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
          AdminPageHeader(
            title: 'จัดการข้อมูลพนักงาน (Employee Management)',
            actions: [
              ElevatedButton.icon(
                onPressed: () => _openEmployeeModal(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('เพิ่มพนักงานใหม่'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (employeesAsync.hasError) ...[
            AdminErrorBanner(
              message: employeesAsync.error.toString(),
              onRetry: () =>
                  ref.read(adminEmployeesProvider.notifier).refresh(),
            ),
            const SizedBox(height: 16),
          ],
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Filter Toolbar
                AdminSearchField(
                  controller: _searchCtrl,
                  hintText: 'ค้นหาด้วยชื่อ สกุล รหัสพนักงาน หรือเบอร์โทร...',
                  onChanged: (v) => setState(() => _searchTerm = v),
                ),
                const SizedBox(height: 16),

                if (employeesAsync.isLoading && allEmployees.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(36),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (filtered.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: Column(
                      children: [
                        Text(
                          'ยังไม่มีข้อมูลพนักงานในระบบ',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: p.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'เริ่มต้นใช้งานจริงโดยกดปุ่ม "เพิ่มพนักงานใหม่" เพื่อสร้างรหัสพนักงานและรหัสผ่านเข้าสู่ระบบ',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: p.textMuted),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: () => _openEmployeeModal(),
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('เพิ่มพนักงานคนแรก'),
                        ),
                      ],
                    ),
                  )
                else if (isWide)
                  _buildEmployeesTable(context, filtered)
                else
                  _buildEmployeesCards(context, filtered),
              ],
            ),
          ),
        ],
      );
  }

  Widget _buildEmployeesTable(
    BuildContext context,
    List<AdminEmployee> list,
  ) {
    final p = context.palette;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 820),
        child: DataTable(
          headingRowColor: WidgetStatePropertyAll(p.bgSubtle),
          columns: const [
            DataColumn(label: Text('รหัส (Login ID)')),
            DataColumn(label: Text('ชื่อ - สกุล')),
            DataColumn(label: Text('ตำแหน่ง')),
            DataColumn(label: Text('อีเมล')),
            DataColumn(label: Text('เบอร์โทรติดต่อ')),
            DataColumn(label: Text('สถานะ')),
            DataColumn(label: Text('การจัดการ')),
          ],
          rows: list.map((e) {
            return DataRow(
              cells: [
                DataCell(
                  Text(
                    e.code,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AdminAvatarPill(code: e.code),
                      const SizedBox(width: 10),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.nameTh,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                            ),
                          ),
                          if (e.nameEn.isNotEmpty)
                            Text(
                              e.nameEn,
                              style: TextStyle(fontSize: 11.5, color: p.textMuted),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                DataCell(Text(e.position.isNotEmpty ? e.position : '-')),
                DataCell(Text(e.email.isNotEmpty ? e.email : '-')),
                DataCell(Text(
                  e.phone.isNotEmpty && e.phone != '-' ? e.phone : '-',
                )),
                DataCell(
                  AppStatusBadge(
                    label: e.isSuspended ? 'ระงับ' : 'ใช้งานอยู่',
                    tone: e.isSuspended
                        ? AppStatusTone.absent
                        : AppStatusTone.normal,
                    showDot: true,
                  ),
                ),
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton(
                        onPressed: () => _openEmployeeModal(existing: e),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                        ),
                        child: const Text('แก้ไข / รหัสผ่าน',
                            style: TextStyle(fontSize: 12)),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        onPressed: () => _confirmDelete(e),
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
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildEmployeesCards(
    BuildContext context,
    List<AdminEmployee> list,
  ) {
    final p = context.palette;
    return Column(
      children: list.map((e) {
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
                  AdminAvatarPill(code: e.code),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.nameTh,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: p.textPrimary,
                          ),
                        ),
                        Text(
                          e.code,
                          style: TextStyle(fontSize: 12, color: p.textMuted),
                        ),
                      ],
                    ),
                  ),
                  AppStatusBadge(
                    label: e.isSuspended ? 'ระงับ' : 'ใช้งานอยู่',
                    tone: e.isSuspended
                        ? AppStatusTone.absent
                        : AppStatusTone.normal,
                    showDot: true,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${e.position} • ${e.email.isNotEmpty ? e.email : '-'}',
                style: TextStyle(fontSize: 12.5, color: p.textSecondary),
              ),
              if (e.phone.isNotEmpty && e.phone != '-') ...[
                const SizedBox(height: 4),
                Text(
                  'โทร: ${e.phone}',
                  style: TextStyle(fontSize: 12.5, color: p.textSecondary),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => _openEmployeeModal(existing: e),
                    child: const Text('แก้ไข / รหัสผ่าน'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => _confirmDelete(e),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.statusAbsentText,
                      side: BorderSide(color: p.statusAbsentBorder),
                    ),
                    child: const Text('ลบ'),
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
