<?php
/**
 * WORKTIME Attendance API Endpoints
 * Actions:
 *  - check_network: Verify whether current device is on authorized Wi-Fi
 *  - get_today_status: Get current user's check-in/check-out status for today
 *  - check_in: Record check-in timestamp with server time & IP validation
 *  - check_out: Record check-out timestamp & calculate hours
 *  - list_records: Admin attendance records with filters
 *  - get_statistics: Admin dashboard metrics
 */

require_once __DIR__ . '/config.php';

session_start();

// RFC 7807 Problem Details Helper
function sendProblemDetails($type, $title, $status, $detail, $code, $extras = []) {
    sendJson(array_merge([
        'type'       => $type,
        'title'      => $title,
        'status'     => $status,
        'detail'     => $detail,
        'code'       => $code,
        'instance'   => $_SERVER['REQUEST_URI'] ?? '/api/attendance.php',
        'request_id' => 'req_' . bin2hex(random_bytes(6)),
        'timestamp'  => date('c'),
        'success'    => false,
        'error_code' => $code,
        'message'    => $detail
    ], $extras), $status);
}

// Parse JSON Body & Form inputs
$rawInput = file_get_contents('php://input');
$jsonInput = json_decode($rawInput, true) ?? [];

$action = $_GET['action'] ?? $jsonInput['action'] ?? $_POST['action'] ?? 'get_today_status';
$pdo = getDbConnection();
$clientIp = getClientIp();
$networkCheck = verifyCorporateNetwork($pdo, $clientIp);

// In a full production flow, retrieve employee_id from authenticated session or payload
$employeeId = $_SESSION['employee_id'] ?? (int)($jsonInput['employee_id'] ?? $_POST['employee_id'] ?? 1);
$idempotencyKey = $_SERVER['HTTP_IDEMPOTENCY_KEY'] ?? $jsonInput['idempotency_key'] ?? null;

switch ($action) {
    case 'check_network':
        sendJson([
            'success' => true,
            'data' => [
                'server_time'    => date('Y-m-d H:i:s'),
                'client_ip'      => $clientIp,
                'is_authorized'  => $networkCheck['authorized'],
                'network'        => $networkCheck['network'],
                'message'        => $networkCheck['authorized'] 
                    ? 'Connected to authorized company network (' . ($networkCheck['network']['ssid'] ?? 'Corp') . ')'
                    : 'External network detected. Attendance can only be logged via company Wi-Fi.'
            ]
        ]);
        break;

    case 'get_today_status':
        $today = date('Y-m-d');
        $stmt = $pdo->prepare("SELECT * FROM attendance WHERE employee_id = ? AND date = ?");
        $stmt->execute([$employeeId, $today]);
        $record = $stmt->fetch();

        sendJson([
            'success' => true,
            'data' => [
                'date'          => $today,
                'server_time'   => date('H:i:s'),
                'has_checked_in'=> $record && !empty($record['check_in_time']),
                'has_checked_out'=> $record && !empty($record['check_out_time']),
                'attendance'    => $record,
                'network_status'=> $networkCheck
            ]
        ]);
        break;

    case 'check_in':
        // 1. Strict Wi-Fi Network Check
        if (!$networkCheck['authorized']) {
            // Log failed verification attempt
            $logStmt = $pdo->prepare("INSERT INTO attendance_logs (employee_id, action_type, client_ip, user_agent, verified_status, remarks) VALUES (?, 'verification_failed', ?, ?, 'rejected', ?)");
            $logStmt->execute([$employeeId, $clientIp, $_SERVER['HTTP_USER_AGENT'] ?? '', 'Non-authorized Wi-Fi subnet']);

            sendProblemDetails(
                'https://worktime.internal/errors/network-unauthorized',
                'Network Unauthorized',
                403,
                'ไม่อนุญาตให้ลงเวลา: อุปกรณ์ไม่ได้เชื่อมต่อกับเครือข่าย Wi-Fi ของบริษัทที่ได้รับอนุญาต (IP: ' . $clientIp . ')',
                'NETWORK_UNAUTHORIZED',
                ['client_ip' => $clientIp]
            );
        }

        $today = date('Y-m-d');
        $serverTime = date('H:i:s');

        // 2. Prevent duplicate check-in
        $checkStmt = $pdo->prepare("SELECT id, check_in_time FROM attendance WHERE employee_id = ? AND date = ?");
        $checkStmt->execute([$employeeId, $today]);
        $existing = $checkStmt->fetch();

        if ($existing && !empty($existing['check_in_time'])) {
            sendProblemDetails(
                'https://worktime.internal/errors/duplicate-checkin',
                'Duplicate Check-in',
                400,
                'คุณได้ลงเวลาเข้างานของวันนี้ไปแล้วเมื่อเวลา ' . substr($existing['check_in_time'], 0, 5) . ' น.',
                'DUPLICATE_CHECKIN',
                ['existing_check_in' => $existing['check_in_time']]
            );
        }

        // 3. Calculate status: normal vs late (Grace period: 09:15)
        $shiftStart = DEFAULT_SHIFT_START;
        $graceLimit = date('H:i:s', strtotime($shiftStart . ' +' . DEFAULT_GRACE_MINUTES . ' minutes'));
        
        $status = 'normal';
        $lateMinutes = 0;
        if ($serverTime > $graceLimit) {
            $status = 'late';
            $diffSeconds = strtotime($serverTime) - strtotime($shiftStart);
            $lateMinutes = max(0, round($diffSeconds / 60));
        }

        $wifiId = $networkCheck['network']['id'] ?? null;

        if ($existing) {
            $update = $pdo->prepare("UPDATE attendance SET check_in_time = ?, status = ?, late_minutes = ?, verified_ip = ?, verified_wifi_id = ? WHERE id = ?");
            $update->execute([$serverTime, $status, $lateMinutes, $clientIp, $wifiId, $existing['id']]);
            $attId = $existing['id'];
        } else {
            $insert = $pdo->prepare("INSERT INTO attendance (employee_id, date, check_in_time, status, late_minutes, verified_ip, verified_wifi_id) VALUES (?, ?, ?, ?, ?, ?, ?)");
            $insert->execute([$employeeId, $today, $serverTime, $status, $lateMinutes, $clientIp, $wifiId]);
            $attId = $pdo->lastInsertId();
        }

        // 4. Record Audit Log
        $logStmt = $pdo->prepare("INSERT INTO attendance_logs (attendance_id, employee_id, action_type, client_ip, user_agent, verified_status, remarks) VALUES (?, ?, 'check_in', ?, ?, 'verified', ?)");
        $logStmt->execute([$attId, $employeeId, $clientIp, $_SERVER['HTTP_USER_AGENT'] ?? '', 'Status: ' . $status . ' (Late: ' . $lateMinutes . ' min)']);

        sendJson([
            'success' => true,
            'message' => 'บันทึกเวลาเข้างานเรียบร้อยแล้ว (' . ($status === 'late' ? 'มาสาย ' . $lateMinutes . ' นาที' : 'ตรงเวลา') . ')',
            'data' => [
                'date'          => $today,
                'check_in_time' => $serverTime,
                'status'        => $status,
                'late_minutes'  => $lateMinutes,
                'verified_wifi' => $networkCheck['network']['ssid'] ?? 'Corporate Wi-Fi'
            ]
        ]);
        break;

    case 'check_out':
        if (!$networkCheck['authorized']) {
            sendProblemDetails(
                'https://worktime.internal/errors/network-unauthorized',
                'Network Unauthorized',
                403,
                'ไม่อนุญาตให้ลงเวลาออกงานนอกเครือข่าย Wi-Fi ของบริษัท',
                'NETWORK_UNAUTHORIZED'
            );
        }

        $today = date('Y-m-d');
        $serverTime = date('H:i:s');

        $checkStmt = $pdo->prepare("SELECT * FROM attendance WHERE employee_id = ? AND date = ?");
        $checkStmt->execute([$employeeId, $today]);
        $record = $checkStmt->fetch();

        if (!$record || empty($record['check_in_time'])) {
            sendProblemDetails(
                'https://worktime.internal/errors/no-checkin',
                'No Check-in Record',
                400,
                'ไม่พบข้อมูลการลงเวลาเข้างานของวันนี้ กรุณาลงเวลาเข้างานก่อน',
                'NO_CHECKIN'
            );
        }

        // Calculate hours worked
        $inTime = strtotime($today . ' ' . $record['check_in_time']);
        $outTime = strtotime($today . ' ' . $serverTime);
        $workHours = round(($outTime - $inTime) / 3600, 2);

        $update = $pdo->prepare("UPDATE attendance SET check_out_time = ?, work_hours = ? WHERE id = ?");
        $update->execute([$serverTime, $workHours, $record['id']]);

        // Audit Log
        $logStmt = $pdo->prepare("INSERT INTO attendance_logs (attendance_id, employee_id, action_type, client_ip, user_agent, verified_status, remarks) VALUES (?, ?, 'check_out', ?, ?, 'verified', ?)");
        $logStmt->execute([$record['id'], $employeeId, $clientIp, $_SERVER['HTTP_USER_AGENT'] ?? '', 'Work Hours: ' . $workHours . ' hrs']);

        sendJson([
            'success' => true,
            'message' => 'บันทึกเวลาออกงานเรียบร้อยแล้ว (รวมเวลาทำงาน ' . $workHours . ' ชั่วโมง)',
            'data' => [
                'check_out_time' => $serverTime,
                'work_hours'     => $workHours
            ]
        ]);
        break;

    default:
        sendProblemDetails(
            'https://worktime.internal/errors/invalid-action',
            'Invalid Action',
            400,
            'Invalid action parameter: ' . htmlspecialchars($action),
            'INVALID_ACTION'
        );
}
