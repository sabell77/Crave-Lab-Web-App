<?php

declare(strict_types=1);

require_once __DIR__ . '/../../config/cors.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    http_response_code(405);
    echo json_encode(['status' => 'error', 'message' => 'Method not allowed.']);
    exit;
}

if (session_status() === PHP_SESSION_NONE) {
    session_set_cookie_params([
        'lifetime' => 0,
        'path' => '/',
        'secure' => !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off',
        'httponly' => true,
        'samesite' => 'Lax',
    ]);
    session_start();
}

$userId = $_SESSION['user_id'] ?? null;
$role = strtolower((string) ($_SESSION['role'] ?? ''));
session_write_close();

if ($userId === null || !is_numeric($userId) || (int) $userId <= 0) {
    http_response_code(401);
    echo json_encode([
        'status' => 'error',
        'code' => 'not_logged_in',
        'message' => 'Session expired or not logged in. Please sign in as Crew again.',
    ]);
    exit;
}

if (!in_array($role, ['crew', 'admin', 'runner'], true)) {
    http_response_code(403);
    echo json_encode([
        'status' => 'error',
        'code' => 'forbidden',
        'message' => 'Signed in as "' . ($role ?: 'unknown') . '", not Crew. Keep Crew and Customer in separate browser windows.',
    ]);
    exit;
}

$input = json_decode((string) file_get_contents('php://input'), true) ?? [];
$orderRef = trim((string) ($input['order_id'] ?? ''));
$pin = trim((string) ($input['pin'] ?? ''));

if ($orderRef === '' || preg_match('/^\d{4}$/', $pin) !== 1) {
    http_response_code(400);
    echo json_encode(['status' => 'error', 'message' => 'Provide order ID and 4-digit PIN.']);
    exit;
}

try {
    $dbFile = __DIR__ . '/../../config/database.php';
    if (!is_file($dbFile)) {
        throw new RuntimeException('config/database.php not found.');
    }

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
        throw new RuntimeException('No PDO connection helper found in config/database.php.');
    }

    $pdo->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
    $pdo->setAttribute(PDO::ATTR_DEFAULT_FETCH_MODE, PDO::FETCH_ASSOC);

    $stmt = $pdo->prepare("
        SELECT order_id, four_digit_code
        FROM orders
        WHERE order_code = :ref OR CAST(order_id AS CHAR) = :id
        LIMIT 1
    ");
    $stmt->execute([':ref' => $orderRef, ':id' => $orderRef]);
    $order = $stmt->fetch(PDO::FETCH_ASSOC);

    if (!$order) {
        http_response_code(404);
        echo json_encode(['status' => 'error', 'message' => 'Order not found.']);
        exit;
    }

    if (trim((string) ($order['four_digit_code'] ?? '')) !== $pin) {
        http_response_code(422);
        echo json_encode(['status' => 'error', 'message' => 'Incorrect 4-digit handover PIN.']);
        exit;
    }

    $pdo->prepare("UPDATE orders SET order_status = 'Completed' WHERE order_id = :id")
        ->execute([':id' => (int) $order['order_id']]);

    echo json_encode(['status' => 'ok', 'message' => 'Order verified and marked Completed.']);
} catch (Throwable $e) {
    error_log('[CraveLab verify_pin] ' . $e->getMessage());
    http_response_code(500);
    echo json_encode([
        'status' => 'error',
        'message' => 'PIN verification failed.',
        // TEMPORARY for debugging only — uncomment if another 500 appears, then comment back out
        // 'detail' => $e->getMessage(),
    ]);
}