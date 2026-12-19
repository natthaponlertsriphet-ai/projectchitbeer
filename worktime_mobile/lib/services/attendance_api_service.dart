import 'package:dio/dio.dart';
import 'app_config_service.dart';

class AttendanceApiService {
  final Dio _dio;
  final String? _overrideBaseUrl;

  AttendanceApiService({String? customBaseUrl})
      : _overrideBaseUrl = customBaseUrl,
        _dio = Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 15),
        ));

  Future<String> _getBaseUrl() async {
    if (_overrideBaseUrl != null && _overrideBaseUrl!.isNotEmpty) {
      return _overrideBaseUrl!;
    }
    return AppConfigService.getServerUrl();
  }

  Future<Options> _authOptions([String? overrideToken]) async {
    final token = overrideToken ?? await AppConfigService.getAuthToken();
    if (token != null && token.isNotEmpty) {
      return Options(headers: {'Authorization': 'Bearer $token'});
    }
    return Options();
  }

  /// Authenticate user via POST /api/auth/login
  Future<Map<String, dynamic>> login({
    required String username,
    required String password,
    required String loginType,
  }) async {
    try {
      final baseUrl = await _getBaseUrl();
      final response = await _dio.post(
        '$baseUrl/api/auth/login',
        data: {
          'username': username.trim(),
          'password': password,
          'loginType': loginType,
        },
      );
      if (response.data is Map<String, dynamic>) {
        return response.data as Map<String, dynamic>;
      }
      return {'success': false, 'message': 'รูปแบบข้อมูลตอบกลับไม่ถูกต้อง'};
    } on DioException catch (e) {
      if (e.response?.data is Map<String, dynamic>) {
        return {
          ...(e.response!.data as Map<String, dynamic>),
          'statusCode': e.response?.statusCode,
        };
      }
      return {
        'success': false,
        'statusCode': e.response?.statusCode,
        'message':
            'ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ (${e.type.name}) กรุณาตรวจสอบ Server URL และการเชื่อมต่อ Wi-Fi',
      };
    } catch (_) {
      return {
        'success': false,
        'message': 'เกิดข้อผิดพลาดในการเข้าสู่ระบบ',
      };
    }
  }

  /// Validate stored session token via GET /api/auth/me
  Future<Map<String, dynamic>> fetchMe(String token) async {
    try {
      final baseUrl = await _getBaseUrl();
      final response = await _dio.get(
        '$baseUrl/api/auth/me',
        options: await _authOptions(token),
      );
      if (response.data is Map<String, dynamic>) {
        return response.data as Map<String, dynamic>;
      }
      return {'success': false, 'message': 'รูปแบบข้อมูลตอบกลับไม่ถูกต้อง'};
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      if (e.response?.data is Map<String, dynamic>) {
        return {
          ...(e.response!.data as Map<String, dynamic>),
          'statusCode': statusCode,
        };
      }
      return {
        'success': false,
        'statusCode': statusCode,
        'message': 'ไม่สามารถตรวจสอบเซสชันได้ (${e.type.name})',
      };
    } catch (_) {
      return {'success': false, 'message': 'ไม่สามารถตรวจสอบเซสชันได้'};
    }
  }

  /// Fetch real employees from backend (admin-only)
  Future<List<Map<String, dynamic>>> fetchEmployees() async {
    try {
      final baseUrl = await _getBaseUrl();
      final response = await _dio.get(
        '$baseUrl/api/employees',
        options: await _authOptions(),
      );
      if (response.data is List) {
        return (response.data as List).cast<Map<String, dynamic>>();
      }
    } catch (_) {}
    return [];
  }

  /// Fetch real attendance records from backend (optionally scoped by empCode).
  /// Returns null on network/server failure so callers do not wipe local state with empty [].
  Future<List<Map<String, dynamic>>?> fetchAttendance({String? empCode}) async {
    try {
      final baseUrl = await _getBaseUrl();
      final response = await _dio.get(
        '$baseUrl/api/attendance',
        queryParameters: (empCode != null && empCode.isNotEmpty)
            ? {'empCode': empCode}
            : null,
        options: await _authOptions(),
      );
      if (response.data is List) {
        return (response.data as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return null;
  }

  /// Fetch work schedule settings from backend (/api/settings)
  Future<Map<String, dynamic>?> fetchSettings() async {
    try {
      final baseUrl = await _getBaseUrl();
      final response = await _dio.get(
        '$baseUrl/api/settings',
        options: await _authOptions(),
      );
      if (response.data is Map<String, dynamic>) {
        return response.data as Map<String, dynamic>;
      }
    } catch (_) {}
    return null;
  }

  /// Real Check-in request against backend server (with server-side Wi-Fi lock & Bearer auth)
  Future<Map<String, dynamic>> checkIn({
    required String empCode,
    required int employeeId,
    required String clientIp,
    required String ssid,
  }) async {
    try {
      final baseUrl = await _getBaseUrl();
      final response = await _dio.post(
        '$baseUrl/api/attendance/checkin',
        data: {
          'empCode': empCode,
          'employee_id': employeeId,
          'client_ip': clientIp,
          'wifi_ssid': ssid,
        },
        options: await _authOptions(),
      );
      if (response.data is Map<String, dynamic>) {
        return response.data as Map<String, dynamic>;
      }
      return {'success': false, 'message': 'รูปแบบข้อมูลตอบกลับไม่ถูกต้อง'};
    } on DioException catch (e) {
      final isUnauthorized = e.response?.statusCode == 401;
      if (e.response?.data is Map<String, dynamic>) {
        return {
          ...(e.response!.data as Map<String, dynamic>),
          if (isUnauthorized) 'unauthorized': true,
        };
      }
      return {
        'success': false,
        if (isUnauthorized) 'unauthorized': true,
        'message': isUnauthorized
            ? 'เซสชันหมดอายุ กรุณาเข้าสู่ระบบใหม่อีกครั้ง'
            : 'ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ (${e.type.name}) กรุณาตรวจสอบว่าเปิด Server และตั้ง IP ถูกต้อง',
      };
    } catch (_) {
      return {
        'success': false,
        'message': 'เกิดข้อผิดพลาดในการลงเวลาเข้างาน',
      };
    }
  }

  /// Real Check-out request against backend server (with server-side Wi-Fi lock & Bearer auth)
  Future<Map<String, dynamic>> checkOut({
    required String empCode,
    required int employeeId,
    required String clientIp,
    required String ssid,
  }) async {
    try {
      final baseUrl = await _getBaseUrl();
      final response = await _dio.post(
        '$baseUrl/api/attendance/checkout',
        data: {
          'empCode': empCode,
          'employee_id': employeeId,
          'client_ip': clientIp,
          'wifi_ssid': ssid,
        },
        options: await _authOptions(),
      );
      if (response.data is Map<String, dynamic>) {
        return response.data as Map<String, dynamic>;
      }
      return {'success': false, 'message': 'รูปแบบข้อมูลตอบกลับไม่ถูกต้อง'};
    } on DioException catch (e) {
      final isUnauthorized = e.response?.statusCode == 401;
      if (e.response?.data is Map<String, dynamic>) {
        return {
          ...(e.response!.data as Map<String, dynamic>),
          if (isUnauthorized) 'unauthorized': true,
        };
      }
      return {
        'success': false,
        if (isUnauthorized) 'unauthorized': true,
        'message': isUnauthorized
            ? 'เซสชันหมดอายุ กรุณาเข้าสู่ระบบใหม่อีกครั้ง'
            : 'ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ (${e.type.name}) กรุณาตรวจสอบว่าเปิด Server และตั้ง IP ถูกต้อง',
      };
    } catch (_) {
      return {
        'success': false,
        'message': 'เกิดข้อผิดพลาดในการลงเวลาออกงาน',
      };
    }
  }
}
