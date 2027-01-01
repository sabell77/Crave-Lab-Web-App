<?php

require_once __DIR__ . '/../../config/cors.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

function respond(int $code, array $data): void
{
    http_response_code($code);
    echo json_encode($data);
    exit;
}

if ($_SERVER['REQUEST_METHOD'] !== 'GET') {
    respond(405, [
        'status' => 'error',
        'message' => 'Method not allowed.',
    ]);
}

$dbFile = __DIR__ . '/../../config/database.php';
if (!is_file($dbFile)) {
    respond(500, [
        'status' => 'error',
        'message' => 'database.php not found at expected path.',
    ]);
}

try {
    $dbReturn = require_once $dbFile;

    if (class_exists('Database') && method_exists('Database', 'getConnection')) {
        $pdo = Database::getConnection();
    } elseif ($dbReturn instanceof PDO) {
        $pdo = $dbReturn;
    } elseif (function_exists('db')) {
        $pdo = db();
    } elseif (isset($pdo) && $pdo instanceof PDO) {
        // already provided by database.php
    } else {
        respond(500, [
            'status' => 'error',
            'message' => 'No PDO connection helper found in database.php.',
        ]);
    }
} catch (Throwable $e) {
    error_log('[profile.php] DB error: ' . $e->getMessage());
    respond(500, [
        'status' => 'error',
        'message' => 'Database error while restoring session.',
        // TEMPORARY for debugging — remove this line once confirmed working
        'detail' => $e->getMessage(),
    ]);
}

if (session_status() === PHP_SESSION_NONE) {
    ini_set('session.use_strict_mode', '1');
    ini_set('session.use_only_cookies', '1');

    session_set_cookie_params([
        'lifetime' => 0,
        'path' => '/',
        'secure' => !empty($_SERVER['HTTPS'])
            && $_SERVER['HTTPS'] !== 'off',
        'httponly' => true,
        'samesite' => 'Lax',
    ]);

    session_start();
}

// Return 200 with user: null for guests so DevTools stays free of 401 noise on boot
if (!isset($_SESSION['user_id'], $_SESSION['role'], $_SESSION['last_activity'])) {
    respond(200, [
        'status' => 'ok',
        'user' => null,
    ]);
}

// Match FR-AUTH-11 timeout in middleware/auth.php (30 min customer, 15 min staff)
$role = strtolower((string) $_SESSION['role']);
$timeout = ($role === 'customer') ? 1800 : 900;
if ((time() - (int) $_SESSION['last_activity']) > $timeout) {
    session_unset();
    session_destroy();
    respond(200, [
        'status' => 'ok',
        'user' => null,
    ]);
}

$_SESSION['last_activity'] = time();

try {
    $stmt = $pdo->prepare(
        'SELECT user_id, full_name, email, phone_number, role,
                referral_code, default_delivery_location
         FROM users
         WHERE user_id = ?
         LIMIT 1'
    );
    $stmt->execute([(int) $_SESSION['user_id']]);
    $user = $stmt->fetch(PDO::FETCH_ASSOC);

    if (!$user) {
        session_unset();
        session_destroy();
        respond(200, [
            'status' => 'ok',
            'user' => null,
        ]);
    }

    respond(200, [
        'status' => 'ok',
        'user' => [
            'user_id' => (int) $user['user_id'],
            'full_name' => $user['full_name'],
            'email' => $user['email'],
            'phone_number' => $user['phone_number'],
            'role' => $user['role'],
            'referral_code' => $user['referral_code'],
            'default_delivery_location' => $user['default_delivery_location'],
        ],
    ]);
} catch (Throwable $e) {
    error_log('[profile.php] Query error: ' . $e->getMessage());
    respond(500, [
        'status' => 'error',
        'message' => 'Could not restore session.',
        // TEMPORARY for debugging — remove this line once confirmed working
        'detail' => $e->getMessage(),
    ]);
}