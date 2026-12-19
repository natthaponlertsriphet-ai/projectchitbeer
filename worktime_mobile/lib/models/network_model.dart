class NetworkStatusModel {
  final bool isAuthorizedWifi;
  final String ssid;
  final String clientIp;
  final String subnet;
  final String location;
  final String message;

  const NetworkStatusModel({
    required this.isAuthorizedWifi,
    required this.ssid,
    required this.clientIp,
    required this.subnet,
    required this.location,
    required this.message,
  });

  NetworkStatusModel copyWith({
    bool? isAuthorizedWifi,
    String? ssid,
    String? clientIp,
    String? subnet,
    String? location,
    String? message,
  }) {
    return NetworkStatusModel(
      isAuthorizedWifi: isAuthorizedWifi ?? this.isAuthorizedWifi,
      ssid: ssid ?? this.ssid,
      clientIp: clientIp ?? this.clientIp,
      subnet: subnet ?? this.subnet,
      location: location ?? this.location,
      message: message ?? this.message,
    );
  }
}
