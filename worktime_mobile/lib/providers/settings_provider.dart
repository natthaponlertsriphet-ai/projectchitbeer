import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/work_settings_model.dart';
import 'attendance_provider.dart';
import 'auth_provider.dart';

final workSettingsProvider = FutureProvider<WorkSettings>((ref) async {
  final token = ref.watch(authProvider.select((s) => s.isAuthenticated ? s.token : null));
  if (token == null) {
    return WorkSettings.defaults();
  }
  final api = ref.read(attendanceApiProvider);
  final raw = await api.fetchSettings();
  if (raw == null || raw.isEmpty) {
    return WorkSettings.defaults();
  }
  return WorkSettings.fromJson(raw);
});
