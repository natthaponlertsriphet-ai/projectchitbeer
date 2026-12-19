import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/network_model.dart';
import '../services/wifi_service.dart';

final wifiServiceProvider = Provider((ref) => WifiVerificationService());

class NetworkState {
  final NetworkStatusModel status;
  final bool isChecking;

  const NetworkState({
    required this.status,
    this.isChecking = false,
  });

  NetworkState copyWith({
    NetworkStatusModel? status,
    bool? isChecking,
  }) {
    return NetworkState(
      status: status ?? this.status,
      isChecking: isChecking ?? this.isChecking,
    );
  }
}

final networkProvider = StateNotifierProvider<NetworkNotifier, NetworkState>((ref) {
  final wifiService = ref.watch(wifiServiceProvider);
  return NetworkNotifier(wifiService);
});

class NetworkNotifier extends StateNotifier<NetworkState> {
  final WifiVerificationService _service;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Timer? _retryTimer;
  Timer? _pollTimer;

  NetworkNotifier(this._service)
      : super(const NetworkState(
          status: NetworkStatusModel(
            isAuthorizedWifi: false,
            ssid: 'กำลังตรวจสอบเครือข่าย...',
            clientIp: '0.0.0.0',
            subnet: 'N/A',
            location: 'กำลังตรวจจับ...',
            message: 'กำลังตรวจสอบการเชื่อมต่อ Wi-Fi บริษัท...',
          ),
        )) {
    refreshNetwork();
    _startNetworkListeners();
  }

  void _startNetworkListeners() {
    try {
      _connectivitySub = Connectivity().onConnectivityChanged.listen((_) {
        refreshNetwork();
        _retryTimer?.cancel();
        _retryTimer = Timer(const Duration(milliseconds: 1500), () {
          if (mounted) refreshNetwork();
        });
      });
    } catch (_) {}

    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || state.isChecking) return;
      if (!state.status.isAuthorizedWifi) {
        refreshNetwork();
      }
    });
  }

  Future<NetworkStatusModel> refreshNetwork() async {
    if (mounted) state = state.copyWith(isChecking: true);
    final status = await _service.verifyCurrentNetwork();
    if (mounted) {
      state = state.copyWith(status: status, isChecking: false);
    }
    return status;
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    _retryTimer?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }
}
