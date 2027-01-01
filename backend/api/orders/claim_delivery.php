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

$role = strtolower((string) ($_SESSION['role'] ?? ''));
if (empty($_SESSION['user_id']) || $role !== 'runner') {
    http_response_code(401);
    echo json_encode(['status' => 'error', 'message' => 'Runner login required.']);
    exit;
}
$runnerId = (int) ($_SESSION['user_id'] ?? 0);
session_write_close();

$input = json_decode((string) file_get_contents('php://input'), true);
if (!is_array($input)) {
    $input = $_POST;
}
$orderRef = ltrim(trim((string) ($input['order_id'] ?? $input['order_code'] ?? $input['id'] ?? '')), '#');

if ($orderRef === '') {
    http_response_code(400);
    echo json_encode(['status' => 'error', 'message' => 'Order ID is required.']);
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
    } elseif (function_exists('get_pdo')) {
        $pdo = get_pdo();
    } elseif (function_exists('db')) {
        $pdo = db();
    } elseif (isset($pdo) && $pdo instanceof PDO) {
        // already set by database.php
    } elseif (isset($conn) && $conn instanceof PDO) {
        $pdo = $conn;
    } elseif (isset($GLOBALS['pdo']) && $GLOBALS['pdo'] instanceof PDO) {
        $pdo = $GLOBALS['pdo'];
    } else {
        throw new RuntimeException('No PDO connection helper found in config/database.php.');
    }

    $pdo->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
    $pdo->setAttribute(PDO::ATTR_DEFAULT_FETCH_MODE, PDO::FETCH_ASSOC);

    $stmt = $pdo->prepare("
        UPDATE orders
        SET order_status = 'Out for Delivery', runner_id = :runner
        WHERE (order_code = :ref OR CAST(order_id AS CHAR) = :id)
          AND fulfillment_method = 'delivery'
          AND order_status = 'Ready for Delivery'
    ");
    $stmt->execute([':runner' => $runnerId, ':ref' => $orderRef, ':id' => $orderRef]);

    if ($stmt->rowCount() === 0) {
        http_response_code(409);
        echo json_encode(['status' => 'error', 'message' => 'This job is no longer available.']);
        exit;
    }

    echo json_encode(['status' => 'ok']);
} catch (Throwable $e) {
    error_log('[CraveLab claim_delivery] ' . $e->getMessage());
    http_response_code(500);
    echo json_encode([
        'status' => 'error',
        'message' => 'Failed to claim the job.',
        // 'detail' => $e->getMessage(), // uncomment only while debugging
    ]);
}