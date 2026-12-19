<?php
/**
 * WORKTIME Attendance Management System
 * Backend Configuration & Network Verification Utility
 */

header('Content-Type: application/json; charset=utf-8');
date_default_timezone_set('Asia/Bangkok');

// Database Connection Settings (Loaded from environment variables)
define('DB_HOST', getenv('DB_HOST') ?: '127.0.0.1');
define('DB_PORT', getenv('DB_PORT') ?: '3306');
define('DB_NAME', getenv('DB_NAME') ?: 'worktime_db');
define('DB_USER', getenv('DB_USER') ?: 'worktime_user');
define('DB_PASS', getenv('DB_PASSWORD') ?: '');

// Shift & Grace Period Configurations (Overridden by working_settings table in DB)
define('DEFAULT_SHIFT_START', '09:00:00');
define('DEFAULT_SHIFT_END', '18:00:00');
define('DEFAULT_GRACE_MINUTES', 15);

/**
 * Returns a PDO database connection instance.
 */
function getDbConnection() {
    static $pdo = null;
    if ($pdo === null) {
        $dsn = "mysql:host=" . DB_HOST . ";port=" . DB_PORT . ";dbname=" . DB_NAME . ";charset=utf8mb4";
        $options = [
            PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES   => false,
        ];
        try {
            $pdo = new PDO($dsn, DB_USER, DB_PASS, $options);
        } catch (PDOException $e) {
            error_log('WORKTIME DB error: ' . $e->getMessage());
            http_response_code(500);
            echo json_encode([
                'success' => false,
                'message' => 'Database connection failed.'
            ], JSON_UNESCAPED_UNICODE);
            exit;
        }
    }
    return $pdo;
}

/**
 * Resolves the genuine client IP address, handling proxy headers securely.
 */
function getClientIp() {
    if (!empty($_SERVER['HTTP_CF_CONNECTING_IP'])) {
        return $_SERVER['HTTP_CF_CONNECTING_IP'];
    }
    if (!empty($_SERVER['HTTP_X_FORWARDED_FOR'])) {
        $ips = explode(',', $_SERVER['HTTP_X_FORWARDED_FOR']);
        return trim($ips[0]);
    }
    if (!empty($_SERVER['HTTP_X_REAL_IP'])) {
        return $_SERVER['HTTP_X_REAL_IP'];
    }
    return $_SERVER['REMOTE_ADDR'] ?? '127.0.0.1';
}

/**
 * Checks whether an IP address belongs to an authorized CIDR subnet.
 * Example: ipInSubnet('192.168.1.105', '192.168.1.0/24') => true
 */
function ipInSubnet($ip, $subnet) {
    if (strpos($subnet, '/') === false) {
        return $ip === $subnet;
    }
    list($subnetIp, $mask) = explode('/', $subnet);
    $mask = (int)$mask;
    if ($mask === 32) {
        return $ip === $subnetIp;
    }
    $ipLong = ip2long($ip);
    $subnetLong = ip2long($subnetIp);
    if ($ipLong === false || $subnetLong === false) {
        return false;
    }
    $wildcard = (1 << (32 - $mask)) - 1;
    $netmask = ~$wildcard;
    return ($ipLong & $netmask) === ($subnetLong & $netmask);
}

/**
 * Verifies if the request originates from an authorized company Wi-Fi network subnet.
 */
function verifyCorporateNetwork($pdo, $clientIp) {
    // Query active networks from database and validate client IP against configured CIDR subnets
    $stmt = $pdo->prepare("SELECT * FROM wifi_networks WHERE is_active = 1");
    $stmt->execute();
    $networks = $stmt->fetchAll();

    foreach ($networks as $net) {
        if (ipInSubnet($clientIp, $net['ip_subnet'])) {
            return [
                'authorized' => true,
                'network'    => $net,
                'client_ip'  => $clientIp,
                'reason'     => 'Verified via subnet ' . $net['ip_subnet']
            ];
        }
    }

    if ($clientIp === '127.0.0.1' || $clientIp === '::1') {
        $stmt = $pdo->prepare("SELECT * FROM wifi_networks WHERE is_active = 1");
        $stmt->execute();
        $networks = $stmt->fetchAll();

        foreach ($networks as $net) {
            if (ipInSubnet($clientIp, $net['ip_subnet'])) {
                return [
                    'authorized' => true,
                    'network'    => $net,
                    'client_ip'  => $clientIp,
                    'reason'     => 'Verified via subnet ' . $net['ip_subnet']
                ];
            }
        }
    }

    return [
        'authorized' => false,
        'network'    => null,
        'client_ip'  => $clientIp,
        'reason'     => 'IP ' . $clientIp . ' is not within company authorized Wi-Fi subnets.'
    ];
}

/**
 * Helper to emit standardized JSON response.
 */
function sendJson($data, $statusCode = 200) {
    http_response_code($statusCode);
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT);
    exit;
}
