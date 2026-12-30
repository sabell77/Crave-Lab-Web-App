<?php

declare(strict_types=1);

require_once __DIR__ . '/../../config/cors.php';
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../lib/order_session.php';
require_once __DIR__ . '/../../lib/order_pricing.php';
require_once __DIR__ . '/../../lib/order_reader.php';
require_once __DIR__ . '/../../lib/order_mailer.php';

$pdo = Database::getConnection();

const PAYMENT_METHODS = [
    'tng' => "Touch 'n Go eWallet",
    'duitnow' => 'DuitNow QR',
    'fpx' => 'FPX Online Banking',
];

function generate_handover_pin(PDO $pdo): string
{
    $inUse = $pdo->prepare(
        "SELECT 1 FROM orders
         WHERE four_digit_code = ? AND order_status NOT IN ('Completed', 'Cancelled')
         LIMIT 1"
    );
    for ($attempt = 0; $attempt < 100; $attempt++) {
        $pin = str_pad((string) random_int(0, 9999), 4, '0', STR_PAD_LEFT);
        $inUse->execute([$pin]);
        if ($inUse->fetchColumn() === false) {
            return $pin;
        }
    }
    throw new RuntimeException('No free handover PIN.');
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    order_error(405, 'Method not allowed. Use POST.');
}

if (stripos($_SERVER['CONTENT_TYPE'] ?? '', 'application/json') !== 0) {
    order_error(415, 'Content type must be application/json.');
}

$userId = require_order_customer(true);
$data = json_decode((string) file_get_contents('php://input'), true);
if (!is_array($data)) {
    order_error(400, 'Invalid request data.');
}

$method = $data['payment_method'] ?? '';
$fulfillment = $data['fulfillment_method'] ?? '';
$location = trim((string) ($data['drop_off_location'] ?? ''));
$requestId = (string) ($data['request_id'] ?? '');
$items = $data['items'] ?? null;

if (!is_string($method) || !isset(PAYMENT_METHODS[$method])) {
    order_error(422, 'Choose TNG, DuitNow or FPX.');
}
if (!in_array($fulfillment, ['pickup', 'delivery'], true)) {
    order_error(422, 'Choose pickup or delivery.');
}
if ($fulfillment === 'delivery' && ($location === '' || strlen($location) > 150)) {
    order_error(422, 'Enter a delivery location (150 characters at most).');
}
if (!is_array($items) || count($items) === 0 || count($items) > 50) {
    order_error(422, 'Your cart must have between 1 and 50 lines.');
}
if (preg_match('/^[A-Za-z0-9-]{8,64}$/', $requestId) !== 1) {
    order_error(400, 'Missing checkout request ID.');
}
if (($data['payment_result'] ?? '') !== 'success') {
    order_error(402, 'Payment was not completed. You have not been charged.');
}

$lockHeld = false;
try {
    $previousId = $_SESSION['checkout_requests'][$requestId] ?? null;
    if ($previousId !== null) {
        $order = fetch_order($pdo, (int) $previousId, $userId);
        if ($order !== null) {
            order_ok(['order' => $order, 'email_sent' => null]);
        }
    }

    $lockHeld = (int) $pdo->query("SELECT GET_LOCK('cravelab_pin', 5)")->fetchColumn() === 1;
    if (!$lockHeld) {
        order_error(503, 'The counter is busy. Please try again.');
    }

    $pdo->beginTransaction();

    $totals = calculate_order_totals($pdo, $userId, $items, $fulfillment);
    $pin = generate_handover_pin($pdo);
    $orderCode = 'CL-' . date('ymd') . '-' . strtoupper(bin2hex(random_bytes(3)));

    $pdo->prepare(
        "INSERT INTO orders (order_code, user_id, order_source, fulfillment_method, scheduled_time,
            drop_off_location, subtotal, discount_amount, delivery_fee, credit_used, total_amount,
            payment_method, payment_status, order_status, four_digit_code)
         VALUES (?, ?, 'online', ?, 'ASAP', ?, ?, ?, ?, 0, ?, ?, 'paid', 'Preparing', ?)"
    )->execute([
        $orderCode,
        $userId,
        $fulfillment,
        $fulfillment === 'delivery' ? $location : null,
        cents_string($totals['subtotal_cents']),
        cents_string($totals['discount_cents']),
        cents_string($totals['delivery_fee_cents']),
        cents_string($totals['total_cents']),
        PAYMENT_METHODS[$method],
        $pin,
    ]);
    $orderId = (int) $pdo->lastInsertId();

    $insertLine = $pdo->prepare(
        'INSERT INTO order_items (order_id, item_id, combo_id, item_name_snapshot, sweetness,
            ice_level, addons_json, quantity, unit_price, line_total)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)'
    );
    foreach ($totals['lines'] as $line) {
        $insertLine->execute([
            $orderId,
            $line['item_id'],
            $line['combo_id'],
            $line['name'],
            $line['sweetness'],
            $line['ice_level'],
            json_encode($line['addons'], JSON_UNESCAPED_UNICODE),
            $line['quantity'],
            cents_string($line['unit_price_cents']),
            cents_string($line['line_total_cents']),
        ]);
    }

    $pdo->commit();
    $pdo->query("SELECT RELEASE_LOCK('cravelab_pin')");
    $lockHeld = false;
    $_SESSION['checkout_requests'][$requestId] = $orderId;
} catch (Throwable $e) {
    if ($pdo->inTransaction()) {
        $pdo->rollBack();
    }
    if ($lockHeld) {
        $pdo->query("SELECT RELEASE_LOCK('cravelab_pin')");
    }
    if ($e instanceof CheckoutException) {
        order_error(409, $e->getMessage());
    }
    error_log('[CraveLab checkout] ' . $e->getMessage());
    order_error(500, 'Checkout failed. No order was created.');
}

session_write_close();

$emailSent = false;
try {
    $order = fetch_order($pdo, $orderId, $userId);
    $st = $pdo->prepare('SELECT full_name, email FROM users WHERE user_id = ?');
    $st->execute([$userId]);
    $customer = $st->fetch();
    $emailSent = send_order_confirmation($customer['email'], $customer['full_name'], $order);
} catch (Throwable $e) {
    error_log('[CraveLab checkout email] ' . $e->getMessage());
}

order_ok(['order' => $order, 'email_sent' => $emailSent], 201);
