import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../models/attendance_model.dart';
import '../../../providers/admin_providers.dart';
import 'admin_csv_saver_stub.dart'
    if (dart.library.html) 'admin_csv_saver_web.dart'
    if (dart.library.io) 'admin_csv_saver_io.dart';
import 'admin_ui_helpers.dart';

String escapeCsvCell(Object? value) {
  var str = (value ?? '').toString();
  if (RegExp(r'^[=+\-@\t\r]').hasMatch(str)) {
    str = "'$str";
  }
  return '"${str.replaceAll('"', '""')}"';
}

String formatRoundsBreakdownText(AdminAttendanceRecord record) {
  if (record.sessions.isEmpty) {
    if (record.checkIn.isEmpty) return '-';
    final outText = (record.checkOut != null && record.checkOut!.isNotEmpty)
        ? record.checkOut!
        : 'กำลังทำงาน';
    return 'รอบ 1: ${record.checkIn} - $outText';
  }
  return record.sessions.map((s) {
    final outText = (s.checkOut != null && s.checkOut!.isNotEmpty)
        ? s.checkOut!
        : 'กำลังทำงาน';
    return 'รอบ ${s.round}: ${s.checkIn} - $outText';
  }).join(' | ');
}

String buildAttendanceCsvContent({
  required List<AdminAttendanceRecord> records,
  required List<AdminEmployee> employees,
}) {
  final buffer = StringBuffer('\uFEFF');
  buffer.writeln(
    'ลำดับ,วันที่,รหัสพนักงาน,ชื่อ-นามสกุล,เข้างานครั้งแรก,ออกงานล่าสุด,จำนวนรอบ,รายละเอียดรอบการลงเวลา,ระยะเวลาทำงานรวม (ชั่วโมง นาที),ชั่วโมงทศนิยม,ล่วงเวลา OT (ชั่วโมง นาที),OT (ชั่วโมงทศนิยม),สถานะ,IP เครือข่าย,SSID Wi-Fi',
  );

  for (var i = 0; i < records.length; i++) {
    final r = records[i];
    final emp = employees.cast<AdminEmployee?>().firstWhere(
          (e) => e?.code == r.empCode,
          orElse: () => null,
        );
    final nameTh = emp?.nameTh.isNotEmpty == true ? emp!.nameTh : r.empCode;

    final lateText = r.formattedLateDuration;
    String statusTh;
    if (r.status == 'normal') {
      statusTh = 'ปกติ';
    } else if (r.status == 'late') {
      statusTh = lateText.isNotEmpty ? 'มาสาย ($lateText)' : 'มาสาย';
    } else if (r.status == 'leave') {
      statusTh = 'ลางาน';
    } else {
      statusTh = 'ขาดงาน';
    }

    final totalMins = r.workMinutes > 0
        ? r.workMinutes
        : (r.workHours * 60).round();
    final durationTh = totalMins > 0
        ? formatWorkDuration(workMinutes: totalMins)
        : r.formattedWorkDuration;
    final decimalHours = (totalMins / 60.0).toStringAsFixed(2);
    final otText = r.otMinutes > 0 ? r.formattedOtDuration : '-';
    final otDecimalHours = (r.otMinutes / 60.0).toStringAsFixed(2);
    final roundsDetail = formatRoundsBreakdownText(r);

    final row = [
      i + 1,
      escapeCsvCell(r.date),
      escapeCsvCell(r.empCode),
      escapeCsvCell(nameTh),
      escapeCsvCell(r.firstCheckIn.isNotEmpty ? r.firstCheckIn : '-'),
      escapeCsvCell(r.lastCompletedCheckOut ?? '-'),
      r.sessionCount,
      escapeCsvCell(roundsDetail),
      escapeCsvCell(durationTh),
      decimalHours,
      escapeCsvCell(otText),
      otDecimalHours,
      escapeCsvCell(statusTh),
      escapeCsvCell(r.verifiedIp.isNotEmpty ? r.verifiedIp : '-'),
      escapeCsvCell(r.wifiSsid.isNotEmpty ? r.wifiSsid : '-'),
    ];
    buffer.writeln(row.join(','));
  }

  return buffer.toString();
}

Future<String?> exportAdminAttendanceCsv({
  required BuildContext context,
  required String reportType,
  required List<AdminAttendanceRecord> records,
  required List<AdminEmployee> employees,
}) async {
  try {
    final compactDate = todayIsoBangkok().replaceAll('-', '');
    final filename = 'Worktime_${reportType}_$compactDate.csv';
    final csv = buildAttendanceCsvContent(
      records: records,
      employees: employees,
    );
    final bytes = utf8.encode(csv);
    final savedLocation = await saveCsvBytes(filename: filename, bytes: bytes);
    if (context.mounted) {
      final msg = kIsWeb
          ? 'ส่งออกไฟล์ $filename (${records.length} รายการ) เรียบร้อยแล้ว'
          : 'บันทึกไฟล์ที่ $savedLocation (${records.length} รายการ) เรียบร้อยแล้ว';
      showAdminFeedback(context, msg);
    }
    return savedLocation;
  } catch (e) {
    if (context.mounted) {
      showAdminFeedback(context, 'ส่งออกไฟล์ไม่สำเร็จ: $e', isError: true);
    }
    return null;
  }
}
