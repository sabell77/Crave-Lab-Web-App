<?php

declare(strict_types=1);

require_once __DIR__ . '/../../config/cors.php';
require_once __DIR__ . '/../../config/database.php';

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

$role = strtolower((string) ($_SESSION['role'] ?? ''));
if (empty($_SESSION['user_id']) || $role === '' || $role === 'customer') {
    http_response_code(401);
    echo json_encode(['status' => 'error', 'message' => 'Unauthorized crew access.']);
    exit;
}
session_write_close();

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
    $pdo = Database::getConnection();
    $stmt = $pdo->prepare("
        UPDATE orders
        SET order_status = :status
        WHERE order_code = :ref OR CAST(order_id AS CHAR) = :id
    ");
    $stmt->execute([':status' => $status, ':ref' => $orderRef, ':id' => $orderRef]);

    $check = $pdo->prepare("
        SELECT order_id, order_code, order_status
        FROM orders
        WHERE order_code = :ref OR CAST(order_id AS CHAR) = :ref
        LIMIT 1
    ");
    $check->execute([':ref' => $orderRef]);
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

    echo json_encode([
        'status' => 'ok',
        'message' => "Order #{$updated['order_code']} updated to {$updated['order_status']}.",
        'order' => $updated,
    ]);
} catch (Throwable $e) {
    error_log('[CraveLab update_status] ' . $e->getMessage());
    http_response_code(500);
    echo json_encode(['status' => 'error', 'message' => 'Failed to update order status: ' . $e->getMessage()]);
}