import 'package:dio/dio.dart';
import 'app_config_service.dart';

class AdminApiException implements Exception {
  final String message;
  final int? statusCode;

  const AdminApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class AdminApiService {
  final Dio _dio;
  final String? _overrideBaseUrl;
  final String? Function()? _tokenReader;

  AdminApiService({
    String? customBaseUrl,
    String? Function()? tokenReader,
    Dio? dio,
  })  : _overrideBaseUrl = customBaseUrl,
        _tokenReader = tokenReader,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 10),
              ),
            );

  Future<String> _getBaseUrl() async {
    if (_overrideBaseUrl != null && _overrideBaseUrl!.trim().isNotEmpty) {
      return _overrideBaseUrl!.trim().replaceAll(RegExp(r'/+$'), '');
    }
    return AppConfigService.getServerUrl();
  }

  Future<Options> _authOptions() async {
    final fromProvider = _tokenReader?.call();
    final token = (fromProvider != null && fromProvider.trim().isNotEmpty)
        ? fromProvider.trim()
        : await AppConfigService.getAuthToken();
    if (token == null || token.trim().isEmpty) {
      throw const AdminApiException(
        'ไม่พบโทเค็นยืนยันตัวตน กรุณาเข้าสู่ระบบใหม่อีกครั้ง',
        statusCode: 401,
      );
    }
    return Options(headers: {'Authorization': 'Bearer ${token.trim()}'});
  }

  AdminApiException _mapDioError(DioException e, String fallbackMessage) {
    final statusCode = e.response?.statusCode;
    final data = e.response?.data;
    if (data is Map<String, dynamic>) {
      final msg = data['message']?.toString().trim();
      if (msg != null && msg.isNotEmpty) {
        return AdminApiException(msg, statusCode: statusCode);
      }
    }
    if (statusCode == 401 || statusCode == 403) {
      return AdminApiException(
        'ไม่มีสิทธิ์เข้าถึงหรือเซสชันหมดอายุ (HTTP $statusCode)',
        statusCode: statusCode,
      );
    }
    if (statusCode != null) {
      return AdminApiException(
        '$fallbackMessage (HTTP $statusCode)',
        statusCode: statusCode,
      );
    }
    return AdminApiException(
      '$fallbackMessage (${e.type.name})',
    );
  }

  Future<T> _request<T>(
    Future<Response<dynamic>> Function(String baseUrl, Options options) call,
    T Function(dynamic data) parser,
    String errorMessage,
  ) async {
    try {
      final baseUrl = await _getBaseUrl();
      final options = await _authOptions();
      final response = await call(baseUrl, options);
      final status = response.statusCode ?? 0;
      if (status < 200 || status >= 300) {
        final data = response.data;
        final msg = (data is Map<String, dynamic> && data['message'] != null)
            ? data['message'].toString()
            : '$errorMessage (HTTP $status)';
        throw AdminApiException(msg, statusCode: status);
      }
      if (response.data is Map<String, dynamic>) {
        final map = response.data as Map<String, dynamic>;
        if (map['success'] == false) {
          throw AdminApiException(
            map['message']?.toString() ?? errorMessage,
            statusCode: status,
          );
        }
      }
      return parser(response.data);
    } on AdminApiException {
      rethrow;
    } on DioException catch (e) {
      throw _mapDioError(e, errorMessage);
    } catch (e) {
      throw AdminApiException('$errorMessage: $e');
    }
  }

  List<Map<String, dynamic>> _parseList(dynamic data, String errorMessage) {
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    throw AdminApiException('$errorMessage: รูปแบบข้อมูลไม่ถูกต้อง');
  }

  Map<String, dynamic> _parseMap(dynamic data, String errorMessage) {
    if (data is Map<String, dynamic>) {
      return data;
    }
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    throw AdminApiException('$errorMessage: รูปแบบข้อมูลไม่ถูกต้อง');
  }

  // ---------------------------------------------------------------------------
  // Employees
  // ---------------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> fetchEmployees() {
    return _request(
      (baseUrl, options) => _dio.get('$baseUrl/api/employees', options: options),
      (data) => _parseList(data, 'ไม่สามารถโหลดข้อมูลพนักงานได้'),
      'ไม่สามารถโหลดข้อมูลพนักงานได้',
    );
  }

  Future<Map<String, dynamic>> createEmployee(Map<String, dynamic> payload) {
    return _request(
      (baseUrl, options) =>
          _dio.post('$baseUrl/api/employees', data: payload, options: options),
      (data) => _parseMap(data, 'ไม่สามารถเพิ่มพนักงานได้'),
      'ไม่สามารถเพิ่มพนักงานได้',
    );
  }

  Future<Map<String, dynamic>> updateEmployee(
    int id,
    Map<String, dynamic> payload,
  ) {
    return _request(
      (baseUrl, options) =>
          _dio.put('$baseUrl/api/employees/$id', data: payload, options: options),
      (data) => _parseMap(data, 'ไม่สามารถแก้ไขข้อมูลพนักงานได้'),
      'ไม่สามารถแก้ไขข้อมูลพนักงานได้',
    );
  }

  Future<Map<String, dynamic>> deleteEmployee(int id) {
    return _request(
      (baseUrl, options) =>
          _dio.delete('$baseUrl/api/employees/$id', options: options),
      (data) => _parseMap(data, 'ไม่สามารถลบข้อมูลพนักงานได้'),
      'ไม่สามารถลบข้อมูลพนักงานได้',
    );
  }

  // ---------------------------------------------------------------------------
  // Attendance & Reports
  // ---------------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> fetchAttendance({
    String? date,
    String? month,
    String? empCode,
  }) {
    final query = <String, dynamic>{};
    if (date != null && date.trim().isNotEmpty) query['date'] = date.trim();
    if (month != null && month.trim().isNotEmpty) query['month'] = month.trim();
    if (empCode != null && empCode.trim().isNotEmpty) {
      query['empCode'] = empCode.trim();
    }
    return _request(
      (baseUrl, options) => _dio.get(
        '$baseUrl/api/attendance',
        queryParameters: query.isEmpty ? null : query,
        options: options,
      ),
      (data) => _parseList(data, 'ไม่สามารถโหลดข้อมูลการลงเวลาได้'),
      'ไม่สามารถโหลดข้อมูลการลงเวลาได้',
    );
  }

  Future<Map<String, dynamic>> fetchReportsSummary({String? month}) {
    final query = <String, dynamic>{};
    if (month != null && month.trim().isNotEmpty) query['month'] = month.trim();
    return _request(
      (baseUrl, options) => _dio.get(
        '$baseUrl/api/reports/summary',
        queryParameters: query.isEmpty ? null : query,
        options: options,
      ),
      (data) => _parseMap(data, 'ไม่สามารถโหลดรายงานสรุปได้'),
      'ไม่สามารถโหลดรายงานสรุปได้',
    );
  }

  // ---------------------------------------------------------------------------
  // Wi-Fi Networks
  // ---------------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> fetchWifiNetworks() {
    return _request(
      (baseUrl, options) =>
          _dio.get('$baseUrl/api/wifi/networks', options: options),
      (data) => _parseList(data, 'ไม่สามารถโหลดรายการ Wi-Fi ได้'),
      'ไม่สามารถโหลดรายการ Wi-Fi ได้',
    );
  }

  Future<Map<String, dynamic>> saveWifiNetworks(
    List<Map<String, dynamic>> networks,
  ) {
    return _request(
      (baseUrl, options) => _dio.post(
        '$baseUrl/api/wifi/networks',
        data: networks,
        options: options,
      ),
      (data) => _parseMap(data, 'ไม่สามารถบันทึกรายการ Wi-Fi ได้'),
      'ไม่สามารถบันทึกรายการ Wi-Fi ได้',
    );
  }

  // ---------------------------------------------------------------------------
  // Working Time Settings
  // ---------------------------------------------------------------------------
  Future<Map<String, dynamic>> fetchSettings() {
    return _request(
      (baseUrl, options) => _dio.get('$baseUrl/api/settings', options: options),
      (data) => _parseMap(data, 'ไม่สามารถโหลดการตั้งค่าเวลาทำงานได้'),
      'ไม่สามารถโหลดการตั้งค่าเวลาทำงานได้',
    );
  }

  Future<Map<String, dynamic>> saveSettings(Map<String, dynamic> payload) {
    return _request(
      (baseUrl, options) =>
          _dio.put('$baseUrl/api/settings', data: payload, options: options),
      (data) => _parseMap(data, 'ไม่สามารถบันทึกการตั้งค่าเวลาทำงานได้'),
      'ไม่สามารถบันทึกการตั้งค่าเวลาทำงานได้',
    );
  }

  // ---------------------------------------------------------------------------
  // User Accounts
  // ---------------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> fetchUsers() {
    return _request(
      (baseUrl, options) => _dio.get('$baseUrl/api/users', options: options),
      (data) => _parseList(data, 'ไม่สามารถโหลดบัญชีผู้ใช้ได้'),
      'ไม่สามารถโหลดบัญชีผู้ใช้ได้',
    );
  }

  Future<Map<String, dynamic>> createUser(Map<String, dynamic> payload) {
    return _request(
      (baseUrl, options) =>
          _dio.post('$baseUrl/api/users', data: payload, options: options),
      (data) => _parseMap(data, 'ไม่สามารถสร้างบัญชีผู้ใช้ได้'),
      'ไม่สามารถสร้างบัญชีผู้ใช้ได้',
    );
  }

  Future<Map<String, dynamic>> updateUser(
    int id,
    Map<String, dynamic> payload,
  ) {
    return _request(
      (baseUrl, options) =>
          _dio.put('$baseUrl/api/users/$id', data: payload, options: options),
      (data) => _parseMap(data, 'ไม่สามารถแก้ไขบัญชีผู้ใช้ได้'),
      'ไม่สามารถแก้ไขบัญชีผู้ใช้ได้',
    );
  }

  Future<Map<String, dynamic>> deleteUser(int id) {
    return _request(
      (baseUrl, options) =>
          _dio.delete('$baseUrl/api/users/$id', options: options),
      (data) => _parseMap(data, 'ไม่สามารถลบบัญชีผู้ใช้ได้'),
      'ไม่สามารถลบบัญชีผู้ใช้ได้',
    );
  }
}
