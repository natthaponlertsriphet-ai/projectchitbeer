import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import '../core/theme/app_colors.dart';
import 'app_config_service.dart';

class AppUpdateInfo {
  final String version;
  final int buildNumber;
  final String changelog;
  final List<String> highlights;
  final String apkUrl;
  final int apkSizeBytes;
  final bool forceUpdate;
  final bool hasUpdate;

  const AppUpdateInfo({
    required this.version,
    required this.buildNumber,
    required this.changelog,
    this.highlights = const [],
    required this.apkUrl,
    this.apkSizeBytes = 0,
    required this.forceUpdate,
    required this.hasUpdate,
  });
}

class AppUpdateService {
  static const String currentVersion = '1.5.6';
  static const int currentBuildNumber = 36;

  static Future<AppUpdateInfo?> checkForUpdate() async {
    try {
      final serverUrl = await AppConfigService.getServerUrl();
      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 5),
      ));
      final res = await dio.get('$serverUrl/api/app/version');
      if (res.statusCode == 200 && res.data is Map<String, dynamic>) {
        final data = res.data as Map<String, dynamic>;
        final remoteVersion = (data['version'] as String? ?? '').trim();
        final remoteBuild = (data['buildNumber'] as num?)?.toInt() ?? 0;
        final changelog = (data['changelog'] as String? ?? '').trim();
        final rawHighlights = data['highlights'];
        final highlights = rawHighlights is List
            ? rawHighlights.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
            : <String>[];
        final rawApkUrl = (data['androidApkUrl'] as String? ?? '/downloads/CHITHOLE-v1.0.0.apk').trim();
        final apkSizeBytes = (data['androidApkSizeBytes'] as num?)?.toInt() ?? 0;
        final fullApkUrl = rawApkUrl.startsWith('http')
            ? rawApkUrl
            : '$serverUrl${rawApkUrl.startsWith('/') ? rawApkUrl : '/$rawApkUrl'}';
        final forceUpdate = data['forceUpdate'] == true;
        final hasUpdate = remoteBuild > currentBuildNumber ||
            (remoteVersion.isNotEmpty &&
                remoteVersion != currentVersion &&
                remoteBuild >= currentBuildNumber);

        return AppUpdateInfo(
          version: remoteVersion.isNotEmpty ? remoteVersion : currentVersion,
          buildNumber: remoteBuild,
          changelog: changelog.isNotEmpty
              ? changelog
              : 'ปรับปรุงประสิทธิภาพและความเสถียรของระบบ',
          highlights: highlights,
          apkUrl: fullApkUrl,
          apkSizeBytes: apkSizeBytes,
          forceUpdate: forceUpdate,
          hasUpdate: hasUpdate,
        );
      }
    } catch (_) {}
    return null;
  }

  static Future<void> checkAndPrompt(
    BuildContext context, {
    bool showUpToDateMessage = false,
  }) async {
    final info = await checkForUpdate();
    if (!context.mounted) return;

    if (info == null) {
      if (showUpToDateMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ไม่สามารถตรวจสอบอัพเดทเวอร์ชั่นใหม่ล่าสุดได้ในขณะนี้')),
        );
      }
      return;
    }

    if (!info.hasUpdate) {
      if (showUpToDateMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('คุณใช้เวอร์ชันล่าสุดแล้ว (v$currentVersion)'),
          ),
        );
      }
      return;
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: !info.forceUpdate,
      builder: (_) => _AppUpdateDialog(info: info),
    );
  }
}

class _AppUpdateDialog extends StatefulWidget {
  final AppUpdateInfo info;

  const _AppUpdateDialog({required this.info});

  @override
  State<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<_AppUpdateDialog> {
  bool _downloading = false;
  double _progress = 0;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _error;

  Future<void> _startAndroidDownloadAndInstall() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      if (mounted) Navigator.of(context).pop();
      return;
    }

    setState(() {
      _downloading = true;
      _progress = 0;
      _receivedBytes = 0;
      _totalBytes = widget.info.apkSizeBytes;
      _error = null;
    });

    try {
      final dir = await getTemporaryDirectory();
      final savePath = '${dir.path}/CHITHOLE-update-${widget.info.version}.apk';
      final file = File(savePath);
      if (await file.exists()) {
        await file.delete();
      }

      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(minutes: 3),
      ));

      await dio.download(
        widget.info.apkUrl,
        savePath,
        onReceiveProgress: (received, total) {
          final effectiveTotal = total > 0 ? total : widget.info.apkSizeBytes;
          if (!mounted) return;
          setState(() {
            _receivedBytes = received;
            if (effectiveTotal > 0) {
              _totalBytes = effectiveTotal;
              _progress = (received / effectiveTotal).clamp(0.0, 1.0);
            }
          });
        },
      );

      final result = await OpenFilex.open(
        savePath,
        type: 'application/vnd.android.package-archive',
      );

      if (result.type != ResultType.done && mounted) {
        setState(() {
          _downloading = false;
          _error = 'ไม่สามารถเปิดหน้าติดตั้งอัตโนมัติได้: ${result.message}';
        });
        return;
      }

      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _downloading = false;
          _error = 'ดาวน์โหลดอัพเดทเวอร์ชั่นใหม่ล่าสุดไม่สำเร็จ กรุณาลองใหม่อีกครั้ง';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pct = (_progress * 100).clamp(0, 100).toStringAsFixed(0);

    return PopScope(
      canPop: !widget.info.forceUpdate && !_downloading,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.system_update_outlined, color: p.chitGoldDark, size: 22),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'อัพเดทเวอร์ชั่นใหม่ล่าสุด',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: p.statusNormalBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: p.statusNormalBorder),
                  ),
                  child: Text(
                    'v${widget.info.version}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: p.statusNormalText,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'พร้อมติดตั้งในแอป',
                  style: TextStyle(fontSize: 12.5, color: p.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'มีอะไรใหม่ในเวอร์ชันนี้',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: p.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              constraints: const BoxConstraints(maxHeight: 220),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.bgCanvas,
                borderRadius: BorderRadius.circular(AppColors.radiusSm),
                border: Border.all(color: p.borderSubtle),
              ),
              child: SingleChildScrollView(
                child: widget.info.highlights.isNotEmpty
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: widget.info.highlights
                            .map(
                              (item) => Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '• ',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: p.chitGoldDark,
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        item,
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: p.textSecondary,
                                          height: 1.45,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                      )
                    : Text(
                        widget.info.changelog,
                        style: TextStyle(fontSize: 13, color: p.textSecondary, height: 1.5),
                      ),
              ),
            ),
            if (_downloading) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: _progress.clamp(0.0, 1.0),
                  minHeight: 8,
                  backgroundColor: p.bgSubtle,
                  valueColor: AlwaysStoppedAnimation<Color>(p.chitGoldDark),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _totalBytes > 0
                    ? 'กำลังดาวน์โหลด... $pct% (${(_receivedBytes / (1024 * 1024)).toStringAsFixed(1)} / ${(_totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB)'
                    : 'กำลังดาวน์โหลดอัพเดทเวอร์ชั่นใหม่ล่าสุด... $pct%',
                style: TextStyle(fontSize: 12, color: p.textMuted, fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(fontSize: 12, color: p.statusAbsentText),
              ),
            ],
          ],
        ),
        actions: [
          if (!widget.info.forceUpdate && !_downloading)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('ไว้ทีหลัง'),
            ),
          ElevatedButton(
            onPressed: _downloading ? null : _startAndroidDownloadAndInstall,
            child: Text(_downloading ? 'กำลังดาวน์โหลด...' : 'อัพเดทเวอร์ชั่นใหม่ล่าสุด'),
          ),
        ],
      ),
    );
  }
}
