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
$pin = trim((string) ($input['pin'] ?? ''));

if ($orderRef === '' || preg_match('/^\d{4}$/', $pin) !== 1) {
    http_response_code(400);
    echo json_encode(['status' => 'error', 'message' => 'Provide order ID and 4-digit PIN.']);
    exit;
}

try {
    $pdo = Database::getConnection();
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

    if ((string) $order['four_digit_code'] !== $pin) {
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
    echo json_encode(['status' => 'error', 'message' => 'PIN verification failed.']);
}