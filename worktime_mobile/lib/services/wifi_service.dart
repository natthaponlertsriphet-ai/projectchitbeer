import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/network_model.dart';
import 'app_config_service.dart';

class WifiVerificationService {
  final NetworkInfo _networkInfo = NetworkInfo();
  static const String _cachedSsidsKey = 'cached_allowed_wifi_ssids';

  // Primary Corporate Wi-Fi Network fallback (when server cannot be reached)
  static const String primarySsid = String.fromEnvironment(
    'WORKTIME_WIFI_SSID',
    defaultValue: 'chitholebrewing',
  );
  static const String lockedAttendanceIp = String.fromEnvironment(
    'WORKTIME_LOCKED_IP',
    defaultValue: '',
  );
  static const String allowedSubnetPrefix = String.fromEnvironment(
    'WORKTIME_ALLOWED_SUBNET_PREFIX',
    defaultValue: '',
  );

  /// Fetch active allowed Wi-Fi SSIDs + server-side Public IP check from /api/network/detect
  /// and cache allowed SSIDs locally so multi-Wi-Fi / backup Wi-Fi works seamlessly.
  Future<({List<String> allowedSsids, bool? serverAuthorized, String? serverSsid, String? serverLocation, String? serverIp})>
      _fetchServerWifiPolicy() async {
    List<String> cached = [primarySsid];
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_cachedSsidsKey);
      if (saved != null && saved.isNotEmpty) {
        cached = saved;
      }
    } catch (_) {}

    try {
      final serverUrl = await AppConfigService.getServerUrl();
      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(milliseconds: 2500),
        receiveTimeout: const Duration(milliseconds: 2500),
      ));
      final res = await dio.get('$serverUrl/api/network/detect');
      if (res.statusCode == 200 && res.data is Map<String, dynamic>) {
        final data = res.data as Map<String, dynamic>;
        final rawAllowed = data['allowedSsids'];
        if (rawAllowed is List) {
          final parsed = rawAllowed
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList();
          if (parsed.isNotEmpty) {
            cached = parsed;
            try {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setStringList(_cachedSsidsKey, parsed);
            } catch (_) {}
          }
        }
        return (
          allowedSsids: cached,
          serverAuthorized: data['isAuthorizedWifi'] == true,
          serverSsid: data['currentSsid'] as String?,
          serverLocation: data['location'] as String?,
          serverIp: data['clientIp'] as String?,
        );
      }
    } catch (_) {}

    return (
      allowedSsids: cached,
      serverAuthorized: null,
      serverSsid: null,
      serverLocation: null,
      serverIp: null,
    );
  }

  /// Request runtime location permission required for Wi-Fi SSID access on iOS and Android
  Future<bool> requestWifiPermissions() async {
    if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) {
      try {
        final status = await Permission.locationWhenInUse.request();
        return status.isGranted;
      } catch (_) {
        return false;
      }
    }
    return true;
  }

  /// Inspect current device network connection (Real-time hardware & multi-Wi-Fi server policy)
  Future<NetworkStatusModel> verifyCurrentNetwork() async {
    final isMobileNative = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

    // 1. On Android & iOS phones, probe device's real Wi-Fi SSID & IP + sync allowed backup SSIDs from server
    if (isMobileNative) {
      try {
        final hasPerm = await requestWifiPermissions();
        if (!hasPerm) {
          return const NetworkStatusModel(
            isAuthorizedWifi: false,
            ssid: 'ไม่ได้รับสิทธิ์ Location',
            clientIp: '0.0.0.0',
            subnet: 'N/A',
            location: 'กรุณาอนุญาตสิทธิ์ตำแหน่ง (Location)',
            message: 'กรุณาอนุญาตการเข้าถึงตำแหน่งและเปิด GPS เพื่อตรวจสอบชื่อ Wi-Fi ของบริษัท',
          );
        }

        final policyFuture = _fetchServerWifiPolicy();
        final wifiName = await _networkInfo.getWifiName();
        final wifiIp = await _networkInfo.getWifiIP();
        final policy = await policyFuture;

        final allowedList = policy.allowedSsids.isNotEmpty ? policy.allowedSsids : [primarySsid];
        final allowedLabel = allowedList.join(', ');
        final cleanSsid = wifiName?.replaceAll('"', '').trim() ?? '';
        final ip = wifiIp ?? '0.0.0.0';

        if (cleanSsid.isEmpty || cleanSsid == '<unknown ssid>') {
          return NetworkStatusModel(
            isAuthorizedWifi: false,
            ssid: 'ไม่พบชื่อ Wi-Fi (โปรดเปิด GPS/ต่อ Wi-Fi)',
            clientIp: ip,
            subnet: ip != '0.0.0.0' ? '$ip/24' : 'N/A',
            location: 'ไม่สามารถอ่านชื่อ Wi-Fi ของอุปกรณ์ได้',
            message: 'กรุณาเชื่อมต่อ Wi-Fi ที่อนุญาต ($allowedLabel) และเปิดบริการตำแหน่ง (GPS) บนมือถือ',
          );
        }

        final isSsidAllowed = allowedList.any(
          (allowed) => allowed.toLowerCase() == cleanSsid.toLowerCase(),
        );
        final isIpAllowed = (lockedAttendanceIp.isEmpty && allowedSubnetPrefix.isEmpty)
            ? true
            : (lockedAttendanceIp.isNotEmpty && ip == lockedAttendanceIp) ||
                (allowedSubnetPrefix.isNotEmpty && ip.startsWith(allowedSubnetPrefix));
        // Authorize if EITHER:
        // 1) Server explicitly verified this connection via configured backup Public IP / LAN Subnet, OR
        // 2) Device Wi-Fi SSID matches an active allowed SSID and server did not reject it.
        final isAuthorized = (policy.serverAuthorized == true) ||
            (isSsidAllowed && isIpAllowed && policy.serverAuthorized != false);
        final effectiveSsid = (policy.serverAuthorized == true &&
                !isSsidAllowed &&
                policy.serverSsid != null &&
                policy.serverSsid!.trim().isNotEmpty)
            ? policy.serverSsid!.trim()
            : cleanSsid;

        return NetworkStatusModel(
          isAuthorizedWifi: isAuthorized,
          ssid: effectiveSsid,
          clientIp: ip,
          subnet: ip != '0.0.0.0' ? '$ip/24' : 'N/A',
          location: isAuthorized
              ? (policy.serverLocation?.isNotEmpty == true
                  ? policy.serverLocation!
                  : 'Chit Hole Brewing - Wi-Fi ที่อนุญาต')
              : 'เครือข่ายภายนอก (ไม่อนุญาต)',
          message: isAuthorized
              ? 'เชื่อมต่อ Wi-Fi "$effectiveSsid" สำเร็จ (IP: $ip)'
              : (!isSsidAllowed
                  ? 'ไม่อนุญาตให้ลงเวลา: ต้องเชื่อมต่อ Wi-Fi ที่อนุญาต ($allowedLabel) เท่านั้น (ตรวจพบ: $cleanSsid)'
                  : 'ไม่อนุญาตให้ลงเวลา: Public IP (${policy.serverIp ?? ip}) ของ Wi-Fi "$cleanSsid" ยังไม่ตรงกับ IP ที่อนุญาตในระบบ'),
        );
      } catch (e) {
        return NetworkStatusModel(
          isAuthorizedWifi: false,
          ssid: 'Unavailable',
          clientIp: '0.0.0.0',
          subnet: 'N/A',
          location: 'ไม่สามารถตรวจจับเครือข่ายได้',
          message: 'เกิดข้อผิดพลาดในการตรวจสอบ Wi-Fi: $e',
        );
      }
    }

    // 2. On Web & Desktop, query live Node.js detect endpoint
    try {
      final serverUrl = await AppConfigService.getServerUrl();
      final targets = kIsWeb
          ? ['/api/network/detect', '$serverUrl/api/network/detect']
          : ['http://127.0.0.1:3000/api/network/detect', '$serverUrl/api/network/detect'];

      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(milliseconds: 2500),
        receiveTimeout: const Duration(milliseconds: 2500),
      ));

      for (final url in targets) {
        try {
          final response = await dio.get(url);
          if (response.statusCode == 200 && response.data is Map<String, dynamic>) {
            final data = response.data as Map<String, dynamic>;
            final isAuthorized = data['isAuthorizedWifi'] == true;
            final rawSsid = (data['currentSsid'] as String? ?? '').trim();
            final lowerSsid = rawSsid.toLowerCase();
            final isRedacted = data['ssidRedacted'] == true ||
                lowerSsid.contains('redacted') ||
                lowerSsid.contains('macos privacy');
            final displaySsid = isAuthorized
                ? (rawSsid.isNotEmpty ? rawSsid : primarySsid)
                : (rawSsid.isEmpty || isRedacted
                    ? 'เครือข่ายภายนอก (ไม่ได้รับอนุญาต)'
                    : rawSsid);
            return NetworkStatusModel(
              isAuthorizedWifi: isAuthorized,
              ssid: displaySsid,
              clientIp: data['clientIp'] as String? ?? '127.0.0.1',
              subnet: data['subnet'] as String? ?? '-',
              location: data['location'] as String? ?? '',
              message: data['message'] as String? ?? '',
            );
          }
        } catch (_) {}
      }
    } catch (_) {}

    return const NetworkStatusModel(
      isAuthorizedWifi: false,
      ssid: 'ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ตรวจสอบ',
      clientIp: '0.0.0.0',
      subnet: 'N/A',
      location: 'ไม่พบการเชื่อมต่อเซิร์ฟเวอร์',
      message: 'ไม่สามารถตรวจสอบเครือข่ายได้ กรุณาเชื่อมต่อ Wi-Fi "chitholebrewing"',
    );
  }
}
