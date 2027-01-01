<?php

declare(strict_types=1);

require_once __DIR__ . '/../../config/cors.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');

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

$rawBody = (string) file_get_contents('php://input');
$input = json_decode($rawBody, true);
if (!is_array($input)) {
    $input = $_POST;
}

$orderRef = ltrim(trim((string) ($input['order_id'] ?? $input['order_code'] ?? $input['id'] ?? '')), '#');
$rawStatus = strtolower(trim((string) ($input['status'] ?? '')));

$statusMap = [
    'preparing' => 'Preparing',
    'ready for pickup' => 'Ready for Pickup',
    'ready_for_pickup' => 'Ready for Pickup',
    'ready for runner' => 'Ready for Delivery',
    'ready_for_runner' => 'Ready for Delivery',
    'ready for delivery' => 'Ready for Delivery',
    'ready_for_delivery' => 'Ready for Delivery',
    'out for delivery' => 'Out for Delivery',
    'out_for_delivery' => 'Out for Delivery',
    'completed' => 'Completed',
    'cancelled' => 'Cancelled',
];

$status = $statusMap[$rawStatus] ?? null;
if ($orderRef === '' || $status === null) {
    http_response_code(400);
    echo json_encode([
        'status' => 'error',
        'message' => "Invalid order ID ('$orderRef') or status ('" . ($input['status'] ?? '') . "').",
    ]);
    exit;
}

try {
    $dbFile = __DIR__ . '/../../config/database.php';
    if (!is_file($dbFile)) {
        throw new RuntimeException('config/database.php not found.');
    }

    $dbReturn = require_once $dbFile;

    if (function_exists('get_pdo')) {
        $pdo = get_pdo();
    } elseif (class_exists('Database') && method_exists('Database', 'getConnection')) {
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

    $existingStmt = $pdo->prepare("
        SELECT order_id, order_code, order_status
        FROM orders
        WHERE order_code = :ref OR CAST(order_id AS CHAR) = :id
        LIMIT 1
    ");
    $existingStmt->execute([':ref' => $orderRef, ':id' => $orderRef]);
    $existing = $existingStmt->fetch(PDO::FETCH_ASSOC);

    if (!$existing) {
        http_response_code(404);
        echo json_encode(['status' => 'error', 'message' => "Order #$orderRef not found."]);
        exit;
    }

    $previousStatus = (string) ($existing['order_status'] ?? '');

    $stmt = $pdo->prepare("
        UPDATE orders
        SET order_status = :status
        WHERE order_id = :order_id
    ");
    $stmt->execute([
        ':status' => $status,
        ':order_id' => (int) $existing['order_id'],
    ]);

    $check = $pdo->prepare("
        SELECT order_id, order_code, order_status
        FROM orders
        WHERE order_id = :order_id
        LIMIT 1
    ");
    $check->execute([':order_id' => (int) $existing['order_id']]);
    $updated = $check->fetch(PDO::FETCH_ASSOC);

    if (!$updated) {
        http_response_code(404);
        echo json_encode(['status' => 'error', 'message' => "Order #$orderRef not found."]);
        exit;
    }

    if ($updated['order_status'] !== $status) {
        http_response_code(500);
        echo json_encode([
            'status' => 'error',
            'message' => "Database rejected status '$status' (stored '{$updated['order_status']}'). Run ALTER TABLE on orders.order_status.",
        ]);
        exit;
    }

    $receiptSent = false;
    $receiptReason = 'not_triggered';

    if (
        strcasecmp($status, 'Completed') === 0
        && strcasecmp($previousStatus, 'Completed') !== 0
    ) {
        try {
            $mailerPath = __DIR__ . '/../../lib/receipt_mailer.php';
            if (is_file($mailerPath)) {
                require_once $mailerPath;
                if (function_exists('cravelab_send_order_receipt')) {
                    $mailResult = cravelab_send_order_receipt($pdo, (int) $updated['order_id']);
                    $receiptSent = !empty($mailResult['sent']);
                    $receiptReason = (string) ($mailResult['reason'] ?? 'unknown');
                }
            }
        } catch (Throwable $mailErr) {
            error_log('[CraveLab update_status receipt] ' . $mailErr->getMessage());
            $receiptReason = 'exception';
        }
    }

    echo json_encode([
        'status' => 'ok',
        'message' => "Order #{$updated['order_code']} updated to {$updated['order_status']}.",
        'order' => $updated,
        'receipt_sent' => $receiptSent,
        'receipt_reason' => $receiptReason,
    ]);
} catch (Throwable $e) {
    error_log('[CraveLab update_status] ' . $e->getMessage());
    http_response_code(500);
    echo json_encode([
        'status' => 'error',
        'message' => 'Failed to update order status.',
        // TEMPORARY for debugging only — uncomment if another 500 appears, then comment back out
        // 'detail' => $e->getMessage(),
    ]);
}