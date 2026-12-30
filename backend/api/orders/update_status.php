<?php

declare(strict_types=1);

require_once __DIR__ . '/../../config/cors.php';
require_once __DIR__ . '/../../config/database.php';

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
if (empty($_SESSION['user_id']) || $role === '' || $role === 'customer') {
    http_response_code(401);
    echo json_encode(['status' => 'error', 'message' => 'Unauthorized crew access.']);
    exit;
}
session_write_close();

$input = json_decode((string) file_get_contents('php://input'), true) ?? [];
$orderRef = trim((string) ($input['order_id'] ?? ''));
$status = trim((string) ($input['status'] ?? ''));

$allowed = ['Preparing', 'Ready for Pickup', 'Ready for Delivery', 'Out for Delivery', 'Completed', 'Cancelled'];
if ($orderRef === '' || !in_array($status, $allowed, true)) {
    http_response_code(400);
    echo json_encode(['status' => 'error', 'message' => 'Invalid order ID or status.']);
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

    echo json_encode(['status' => 'ok', 'message' => "Order #$orderRef updated to $status."]);
} catch (Throwable $e) {
    error_log('[CraveLab update_status] ' . $e->getMessage());
    http_response_code(500);
    echo json_encode(['status' => 'error', 'message' => 'Failed to update order status.']);
}