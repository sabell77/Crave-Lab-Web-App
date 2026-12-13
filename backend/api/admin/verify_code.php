<?php

declare(strict_types=1);

require_once __DIR__ . '/../../lib/member_guard.php';

$method = require_method(['POST']);
$adminId = require_admin();
$body = read_json_body();

$code = trim((string) ($body['code'] ?? ''));
if (!preg_match('/^\d{4}$/', $code)) {
    fail(422, 'invalid_code', 'Please enter a valid 4-digit PIN code.', ['code' => 'Must be 4 digits.']);
}

try {
    $pdo = get_pdo();

    $stmt = $pdo->prepare(
        'SELECT order_id, order_code, user_id, order_source, fulfillment_method,
                total_amount, payment_status, order_status, four_digit_code, created_at
         FROM orders
         WHERE four_digit_code = :code
         ORDER BY order_id DESC
         LIMIT 1'
    );
    $stmt->execute(['code' => $code]);
    $order = $stmt->fetch(PDO::FETCH_ASSOC);

    if (!$order) {
        fail(404, 'code_not_found', 'No order matches that 4-digit PIN.');
    }

    ok([
        'verified' => true,
        'verified_by_admin_id' => $adminId,
        'order' => [
            'order_id' => (int) $order['order_id'],
            'order_code' => $order['order_code'],
            'user_id' => $order['user_id'] !== null ? (int) $order['user_id'] : null,
            'order_source' => $order['order_source'],
            'fulfillment_method' => $order['fulfillment_method'],
            'total_amount' => (float) $order['total_amount'],
            'payment_status' => $order['payment_status'],
            'order_status' => $order['order_status'],
            'four_digit_code' => $order['four_digit_code'],
            'created_at' => $order['created_at'],
        ],
    ]);
} catch (Throwable $e) {
    fail_server_error($e);
}