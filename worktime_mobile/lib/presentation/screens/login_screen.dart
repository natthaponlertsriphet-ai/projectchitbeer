import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../providers/network_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/app_config_service.dart';
import '../widgets/app_logo.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  String _serverUrl = AppConfigService.defaultServerUrl;

  @override
  void initState() {
    super.initState();
    _loadServerUrl();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadServerUrl() async {
    final url = await AppConfigService.getServerUrl();
    if (mounted) {
      setState(() => _serverUrl = url);
    }
  }

  Future<void> _handleLogin() async {
    FocusScope.of(context).unfocus();
    await ref.read(authProvider.notifier).login(
          username: _usernameController.text,
          password: _passwordController.text,
          loginType: 'auto',
        );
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
              'ระบุ URL ของเครื่อง Server ที่รันระบบ CHIT HOLDING ในวง Wi-Fi "chitholebrewing"',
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('บันทึก Server URL: $_serverUrl แล้ว')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final authState = ref.watch(authProvider);
    final netState = ref.watch(networkProvider);
    final isAuthWifi = netState.status.isAuthorizedWifi;
    final isCompactPhone = MediaQuery.sizeOf(context).width <= 480;

    return Scaffold(
      backgroundColor: p.bgCanvas,
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(-0.64, -0.64),
            radius: 0.9,
            colors: [
              p.chitGold.withValues(alpha: 0.14),
              p.bgCanvas,
            ],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              // Top-right theme toggle & server config
              Positioned(
                top: 12,
                right: 16,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _headerActionBtn(
                      context,
                      icon: Icons.dns_outlined,
                      tooltip: 'ตั้งค่า Server URL',
                      onTap: _showServerConfigDialog,
                    ),
                    const SizedBox(width: 8),
                    _headerActionBtn(
                      context,
                      icon: p.isDark ? Icons.wb_sunny_outlined : Icons.dark_mode_outlined,
                      tooltip: 'สลับธีม สว่าง / มืด',
                      onTap: () => ref.read(themeProvider.notifier).toggleTheme(),
                    ),
                  ],
                ),
              ),

              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: isCompactPhone ? 18 : 28,
                        vertical: isCompactPhone ? 24 : 32,
                      ),
                      decoration: BoxDecoration(
                        color: p.bgSurface,
                        borderRadius: BorderRadius.circular(AppColors.radiusXl),
                        border: Border.all(color: p.borderSubtle),
                        boxShadow: p.shadowElevated,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Brand Header (.login-header-block)
                          Column(
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 6, bottom: 16),
                                child: ChitHoldingLogo(height: 54, maxWidth: 260),
                              ),
                              Container(
                                width: 44,
                                height: 3,
                                decoration: BoxDecoration(
                                  color: p.chitGold,
                                  borderRadius: BorderRadius.circular(AppColors.radiusFull),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 22),

                          // Error Banner (.login-error-banner)
                          if (authState.errorMessage != null &&
                              authState.errorMessage!.isNotEmpty) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: p.statusAbsentBg,
                                borderRadius: BorderRadius.circular(AppColors.radiusSm),
                                border: Border.all(color: p.statusAbsentBorder),
                              ),
                              child: Text(
                                authState.errorMessage!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: p.statusAbsentText,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],

                          // Username / Employee Code
                          Text(
                            'รหัสพนักงาน หรือ อีเมล',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _usernameController,
                            textInputAction: TextInputAction.next,
                            enabled: !authState.isLoading,
                            onChanged: (_) => ref.read(authProvider.notifier).clearError(),
                            decoration: const InputDecoration(
                              hintText: 'รหัสพนักงาน หรือ อีเมล',
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Password
                          Text(
                            'รหัสผ่าน',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            enabled: !authState.isLoading,
                            textInputAction: TextInputAction.done,
                            onChanged: (_) => ref.read(authProvider.notifier).clearError(),
                            onSubmitted: (_) => _handleLogin(),
                            decoration: InputDecoration(
                              hintText: 'กรอกรหัสผ่าน',
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 18,
                                  color: p.textMuted,
                                ),
                                onPressed: () {
                                  setState(() => _obscurePassword = !_obscurePassword);
                                },
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),

                          // Submit Button
                          SizedBox(
                            height: 42,
                            child: ElevatedButton(
                              onPressed: authState.isLoading ? null : _handleLogin,
                              child: authState.isLoading
                                  ? SizedBox(
                                      height: 18,
                                      width: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: p.textInverse,
                                      ),
                                    )
                                  : const Text(
                                      'เข้าสู่ระบบ',
                                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 20),

                          // Footer Bar (.login-footer-bar)
                          Container(
                            padding: const EdgeInsets.only(top: 16),
                            decoration: BoxDecoration(
                              border: Border(top: BorderSide(color: p.borderSubtle)),
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 10,
                              runSpacing: 8,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isAuthWifi ? Icons.wifi : Icons.wifi_off,
                                      size: 14,
                                      color: isAuthWifi ? p.statusNormal : p.statusAbsent,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        isAuthWifi
                                            ? 'Wi-Fi: ${netState.status.ssid}'
                                            : 'เครือข่ายภายนอก (ไม่ได้รับอนุญาต)',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: isAuthWifi ? p.statusNormalText : p.textMuted,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                InkWell(
                                  onTap: _showServerConfigDialog,
                                  child: Text(
                                    'ตั้งค่า Server →',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: p.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _headerActionBtn(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppColors.radiusSm),
      child: Tooltip(
        message: tooltip,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: p.bgSurface,
            borderRadius: BorderRadius.circular(AppColors.radiusSm),
            border: Border.all(color: p.borderSubtle),
          ),
          child: Icon(icon, size: 16, color: p.textSecondary),
        ),
      ),
    );
  }
}
